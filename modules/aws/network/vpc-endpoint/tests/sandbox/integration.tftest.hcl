variable "sandbox_zone" {
  type = string
}

variable "sandbox_other_region" {
  type = string
}

provider "aws" {}

variables {
  application = "endpoint-sbx"
  environment = "dev"
  name        = "test"
}

run "setup_vpc" {
  state_key = "vpc"

  module {
    source = "../vpc"
  }

  variables {
    name              = "main"
    cidr_block        = "10.92.0.0/16"
    encryption        = "aws_key"
    subnets           = { private = { type = "isolated", cidr_blocks = { (var.sandbox_zone) = "10.92.0.0/24" } } }
    gateway_endpoints = { s3 = { enabled = true } }
  }
}

run "setup_kms" {
  state_key = "kms"

  module {
    source = "../../security/kms"
  }

  variables {
    name                    = "events"
    deletion_window_in_days = 7

    service_principals = {
      vpce = {
        service         = "vpce.amazonaws.com"
        actions         = ["kms:GenerateDataKey", "kms:Decrypt"]
        source_accounts = [split(":", run.setup_vpc.arn)[4]]
      }
    }
  }
}

run "setup_topic" {
  state_key = "topic"

  module {
    source = "../../integration/sns"
  }

  variables {
    name        = "events"
    kms_key_arn = run.setup_kms.arn

    policy_statements = {
      AllowPrivateLink = {
        actions            = ["SNS:Publish"]
        service_principals = ["vpce.amazonaws.com"]
        conditions = [
          { test = "StringEquals", variable = "aws:SourceAccount", values = [split(":", run.setup_kms.arn)[4]] },
        ]
      }
    }
  }
}

run "defaults" {
  variables {
    vpc_id         = run.setup_vpc.id
    subnet_ids     = run.setup_vpc.subnet_ids["private"]
    security_group = { allowed_cidr_blocks = { vpc = run.setup_vpc.cidr_block } }
    endpoints      = { ssm = { service = "ssm" } }
  }

  assert {
    condition     = startswith(output.ids["ssm"], "vpce-") && length(output.dns_entries["ssm"]) > 0 && startswith(output.security_group_id, "sg-")
    error_message = "AWS must accept an interface endpoint with the default policy, private DNS and the group of the module."
  }
}

run "every_feature" {
  variables {
    vpc_id         = run.setup_vpc.id
    subnet_ids     = run.setup_vpc.subnet_ids["private"]
    security_group = { allowed_cidr_blocks = { vpc = run.setup_vpc.cidr_block } }

    endpoints = {
      ssm = { service = "ssm" }
      sts = { service = "sts" }
      s3  = { service = "s3" }
      api = { service = "execute-api" }

      kms = {
        service        = "kms"
        service_region = var.sandbox_other_region
      }

      secrets = {
        service   = "secretsmanager"
        policy    = "{\"Version\":\"2012-10-17\",\"Statement\":[{\"Effect\":\"Allow\",\"Principal\":\"*\",\"Action\":\"secretsmanager:GetSecretValue\",\"Resource\":\"*\"}]}"
        fixed_ips = { a = { subnet_id = run.setup_vpc.subnet_ids["private"][0], ipv4 = "10.92.0.200" } }
      }
    }

    instance_connect = {
      subnet_id          = run.setup_vpc.subnet_ids["private"][0]
      target_cidr_blocks = { vpc = run.setup_vpc.cidr_block }
    }

    notifications = {
      sns_topic_arn = run.setup_topic.arn
    }

    alarms = {
      create        = true
      sns_topic_arn = run.setup_topic.arn
      thresholds    = { ssm_rst_packets_received = 100 }
    }
  }

  assert {
    condition     = length(output.ids) == 6 && alltrue([for id in values(output.ids) : startswith(id, "vpce-")])
    error_message = "AWS must accept the default, federated, own and missing policies, S3 private DNS, another Region and a fixed address."
  }

  assert {
    condition     = can(regex(":instance-connect-endpoint/eice-", output.instance_connect_endpoint_arn)) && startswith(output.instance_connect_security_group_id, "sg-")
    error_message = "EC2 must accept the Instance Connect endpoint and its group."
  }

  assert {
    condition     = contains(keys(output.alarm_arns), "ssm_rst_packets_received")
    error_message = "CloudWatch must accept the alarms."
  }
}
