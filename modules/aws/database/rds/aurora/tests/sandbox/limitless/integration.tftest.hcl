provider "aws" {
  region = "us-east-2"
}

variables {
  application         = "aurora-sbx"
  environment         = "dev"
  name                = "limitless"
  engine              = "aurora-postgresql"
  engine_version      = "16.11-limitless"
  deletion_protection = false
  final_snapshot      = false
}

run "setup_vpc" {
  state_key = "vpc"

  module {
    source = "../../../network/vpc"
  }

  variables {
    cidr_block = "10.91.0.0/16"
    encryption = "aws_key"
    flow_logs  = { cloudwatch = { enabled = false } }
    subnets    = { database = { type = "isolated", cidr_blocks = { us-east-2a = "10.91.0.0/24", us-east-2b = "10.91.1.0/24" } } }
  }
}

run "setup_security_group" {
  state_key = "security-group"

  module {
    source = "../../../network/security-group"
  }

  variables {
    description = "Aurora sandbox test"
    vpc_id      = run.setup_vpc.id
  }
}

run "setup_kms" {
  state_key = "kms"

  module {
    source = "../../../security/kms"
  }

  variables {
    deletion_window_in_days = 7

    key_policy_statements = {
      logs = {
        principals = { Service = ["logs.us-east-2.amazonaws.com"] }
        actions    = ["kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey", "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey"]
        conditions = [{ test = "ArnLike", variable = "kms:EncryptionContext:aws:logs:arn", values = ["arn:aws:logs:us-east-2:*:log-group:/aws/rds/*/aurora-sbx-*"] }]
      }
    }
  }
}

run "setup_secret" {
  state_key = "secret"

  module {
    source = "../../../security/secrets-manager"
  }

  variables {
    kms_key_arn             = run.setup_kms.arn
    recovery_window_in_days = 0
  }
}

run "setup_password" {
  state_key = "password"

  module {
    source = "./tests/sandbox/first-password"
  }

  variables {
    secret_arn = run.setup_secret.arn
  }
}

run "limitless" {
  variables {
    kms_key_arn        = run.setup_kms.arn
    subnet_ids         = run.setup_vpc.subnet_ids["database"]
    security_group_ids = [run.setup_security_group.id]
    master_user        = { name = "root1", secret_arn = run.setup_password.arn }
    limitless          = { max_capacity = 16 }
    alarms             = { create = true }
  }

  assert {
    condition     = aws_rds_cluster.this.cluster_scalability_type == "limitless" && startswith(output.endpoint, "aurora-sbx-dev-limitless.cluster-") && startswith(aws_rds_cluster_parameter_group.this.family, "aurora-postgresql16")
    error_message = "AWS must make the smallest Limitless Database."
  }
}

run "limitless_no_change" {
  command = plan

  variables {
    kms_key_arn        = run.setup_kms.arn
    subnet_ids         = run.setup_vpc.subnet_ids["database"]
    security_group_ids = [run.setup_security_group.id]
    master_user        = { name = "root1", secret_arn = run.setup_password.arn }
    limitless          = { max_capacity = 16 }
    alarms             = { create = true }
  }

  assert {
    condition     = output.resource_id == run.limitless.resource_id
    error_message = "A second plan must keep the cluster."
  }
}

run "limitless_grows" {
  variables {
    kms_key_arn        = run.setup_kms.arn
    subnet_ids         = run.setup_vpc.subnet_ids["database"]
    security_group_ids = [run.setup_security_group.id]
    master_user        = { name = "root1", secret_arn = run.setup_password.arn }
    limitless          = { max_capacity = 32 }
    alarms             = { create = true }
  }

  assert {
    condition     = output.resource_id == run.limitless.resource_id && aws_rds_shard_group.this[0].max_acu == 32
    error_message = "The capacity must change in place."
  }
}
