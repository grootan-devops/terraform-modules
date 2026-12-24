provider "aws" {
  region = "us-east-1"
}

provider "aws" {
  alias  = "second"
  region = "us-east-2"
}

variables {
  application         = "dsql-sbx"
  environment         = "dev"
  name                = "it"
  deletion_protection = false
}

run "setup_account" {
  state_key = "account"

  module {
    source = "../../security/iam/role"
  }

  variables {
    name             = "account"
    trusted_services = ["lambda.amazonaws.com"]
  }
}

run "setup_kms" {
  state_key = "kms"

  module {
    source = "../../security/kms"
  }

  variables {
    deletion_window_in_days = 7
    service_principals = {
      dsql = {
        service     = "dsql.amazonaws.com"
        actions     = ["kms:Decrypt", "kms:DescribeKey", "kms:Encrypt", "kms:GenerateDataKey", "kms:ReEncryptFrom", "kms:ReEncryptTo"]
        source_arns = ["arn:aws:dsql:us-east-1:${split(":", run.setup_account.arn)[4]}:cluster/*"]
      }
    }
  }
}

run "setup_kinesis" {
  state_key = "kinesis"

  module {
    source = "../../analytics/kinesis"
  }

  variables {
    kms_key_arn = run.setup_kms.arn
  }
}

run "customer_key" {
  variables {
    kms_key_arn = run.setup_kms.arn
  }

  assert {
    condition     = can(regex("^arn:aws:dsql:us-east-1:[0-9]{12}:cluster/[a-z0-9]{26}$", output.arn)) && one(aws_dsql_cluster.this.encryption_details).encryption_type == "CUSTOMER_MANAGED_KMS_KEY"
    error_message = "AWS must encrypt the cluster with your key and accept the policy that keeps the internet out. Got ${output.arn}."
  }

  assert {
    condition     = can(regex("^[a-z0-9]{26}\\.dsql-[a-z0-9]+\\.us-east-1\\.on\\.aws$", output.private_endpoint))
    error_message = "The private host name must have the form of the AWS docs. Got ${output.private_endpoint}."
  }
}

run "no_change" {
  command = plan

  variables {
    kms_key_arn = run.setup_kms.arn
  }

  assert {
    condition     = output.arn == run.customer_key.arn && output.private_endpoint == run.customer_key.private_endpoint
    error_message = "A second plan must not change the cluster."
  }
}

run "options_on" {
  variables {
    kms_key_arn = run.setup_kms.arn
    vpc_ids     = ["vpc-0123456789abcdef0"]
    streams     = { changes = { kinesis_stream_arn = run.setup_kinesis.arn, kms_key_arn = run.setup_kms.arn } }
    alarms      = { create = true, thresholds = { conflicts = 5, dpu = 1000 } }

    policy_statements = {
      OnlyOneAdmin = {
        effect     = "Deny"
        actions    = ["dsql:DbConnectAdmin"]
        principals = ["*"]
        conditions = [{ test = "StringNotEquals", variable = "aws:PrincipalArn", values = [run.setup_account.arn] }]
      }
    }
  }

  assert {
    condition     = output.arn == run.customer_key.arn && aws_dsql_stream.this["changes"].status == "ACTIVE" && length(output.alarm_arns) == 7
    error_message = "AWS must accept the policy, the role, the stream and every alarm."
  }
}

run "back_to_the_key_of_aws" {
  variables {
    encryption = "aws_key"
  }

  assert {
    condition     = output.arn == run.customer_key.arn && one(aws_dsql_cluster.this.encryption_details).encryption_type == "AWS_OWNED_KMS_KEY" && length(output.stream_arns) == 0
    error_message = "AWS must change the key in place and remove the stream."
  }
}

run "two_regions" {
  state_key = "two-regions"

  module {
    source = "./tests/sandbox/two-regions"
  }

  variables {
    witness_region      = "us-west-2"
    deletion_protection = true
  }

  assert {
    condition     = strcontains(output.arns[0], ":us-east-1:") && strcontains(output.arns[1], ":us-east-2:")
    error_message = "AWS must connect both clusters in one run."
  }
}

run "two_regions_no_change" {
  command   = plan
  state_key = "two-regions"

  module {
    source = "./tests/sandbox/two-regions"
  }

  variables {
    witness_region      = "us-west-2"
    deletion_protection = true
  }

  assert {
    condition     = output.arns == run.two_regions.arns
    error_message = "A second plan must not change the clusters."
  }
}

run "two_regions_may_be_deleted" {
  state_key = "two-regions"

  module {
    source = "./tests/sandbox/two-regions"
  }

  variables {
    witness_region      = "us-west-2"
    deletion_protection = false
  }

  assert {
    condition     = output.arns == run.two_regions.arns
    error_message = "Terraform must be able to turn off its protection of two connected clusters, and then delete them."
  }
}
