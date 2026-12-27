variable "sandbox_zone" {
  type = string
}

variable "sandbox_other_region" {
  type = string
}

provider "aws" {}

variables {
  application = "vpces-sbx"
  environment = "dev"
  name        = "test"
}

run "setup_vpc" {
  state_key = "vpc"

  module {
    source = "../vpc"
  }

  variables {
    name       = "main"
    cidr_block = "10.93.0.0/16"
    encryption = "aws_key"
    subnets    = { private = { type = "isolated", cidr_blocks = { (var.sandbox_zone) = "10.93.0.0/24" } } }
  }
}

run "setup_nlb" {
  state_key = "nlb"

  module {
    source = "../load-balancer"
  }

  variables {
    name                = "api"
    type                = "network"
    vpc_id              = run.setup_vpc.id
    subnet_ids          = run.setup_vpc.subnet_ids["private"]
    deletion_protection = false
    target_groups       = { app = { port = 8443 } }
    listeners           = { api = { port = 443, forward_to = "app" } }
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
        source_accounts = [split(":", run.setup_nlb.arn)[4]]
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
    network_load_balancer_arns = { main = run.setup_nlb.arn }
    allowed_principals         = { own = "arn:aws:iam::${split(":", run.setup_nlb.arn)[4]}:root" }
  }

  assert {
    condition     = startswith(output.id, "vpce-svc-") && strcontains(output.service_name, output.id)
    error_message = "AWS must accept the service and its principal."
  }
}

run "setup_consumer" {
  state_key = "consumer"

  module {
    source = "../vpc-endpoint"
  }

  variables {
    name           = "consumer"
    vpc_id         = run.setup_vpc.id
    subnet_ids     = run.setup_vpc.subnet_ids["private"]
    security_group = { allowed_cidr_blocks = { vpc = run.setup_vpc.cidr_block } }
    endpoints      = { api = { service_name = run.defaults.service_name } }
  }

  assert {
    condition     = startswith(output.ids["api"], "vpce-")
    error_message = "A consumer must be able to ask for a connection."
  }
}

run "every_feature" {
  variables {
    network_load_balancer_arns = { main = run.setup_nlb.arn }
    allowed_principals         = { own = "arn:aws:iam::${split(":", run.setup_nlb.arn)[4]}:root" }
    accept_connections         = { consumer = run.setup_consumer.ids["api"] }
    private_dns                = { name = "orders.example.com" }
    supported_regions          = [var.sandbox_other_region]
    notifications              = { sns_topic_arn = run.setup_topic.arn }

    alarms = {
      create        = true
      sns_topic_arn = run.setup_topic.arn
      thresholds    = { rst_packets_sent = 100, endpoints_count = 1 }
    }
  }

  assert {
    condition     = output.private_dns_name_configuration.type == "TXT" && output.private_dns_name_configuration.value != ""
    error_message = "AWS must return the record that proves the domain."
  }

  assert {
    condition     = length(output.alarm_arns) == 2
    error_message = "CloudWatch must accept both alarms."
  }
}
