provider "aws" {}

variables {
  application = "ga-sbx"
  environment = "dev"
  name        = "edge"
}

run "setup_vpc" {
  state_key = "vpc"

  module {
    source = "../vpc"
  }

  variables {
    cidr_block = "10.220.0.0/16"
    encryption = "aws_key"
    subnets = {
      public = {
        type        = "public"
        cidr_blocks = { "${var.sandbox_region}a" = "10.220.0.0/24", "${var.sandbox_region}b" = "10.220.1.0/24" }
      }
    }
    flow_logs = { cloudwatch = { enabled = false } }
  }
}

run "setup_nlb" {
  state_key = "nlb"

  module {
    source = "../nlb"
  }

  variables {
    network = {
      vpc_id          = run.setup_vpc.id
      subnet_ids      = run.setup_vpc.subnet_ids["public"]
      internet_facing = true
    }
    load_balancer = { deletion_protection = false }
    access_logs   = { enabled = false }
    target_groups = { app = { protocol = "TCP", port = 80 } }
    listeners     = { tcp = { port = 80, protocol = "TCP", default_action = { target_groups = { app = {} } } } }
  }
}

run "statements" {
  command = plan

  variables {
    flow_logs = { s3_bucket = "ga-sbx-placeholder" }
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
      flow_logs = {
        service         = "delivery.logs.amazonaws.com"
        actions         = ["kms:GenerateDataKey"]
        source_accounts = run.statements.flow_logs_bucket_policy_statements["AcceleratorFlowLogsAclCheck"].conditions[0].values
      }
    }
  }
}

run "setup_bucket" {
  state_key = "bucket"

  module {
    source = "../../storage/s3"
  }

  variables {
    kms_key_arn       = run.setup_kms.arn
    bucket            = { force_destroy = true }
    policy_statements = run.statements.flow_logs_bucket_policy_statements
  }
}

run "accelerator" {
  variables {
    listeners = {
      web = {
        port_ranges     = [{ from_port = 80 }]
        client_affinity = "SOURCE_IP"
        endpoint_groups = {
          home = {
            region         = var.sandbox_region
            port_overrides = [{ listener_port = 80, endpoint_port = 8080 }]
            endpoints      = { nlb = { id = run.setup_nlb.arn } }
          }
        }
      }
    }
    flow_logs = { s3_bucket = run.setup_bucket.name }
    alarms    = { create = true }
  }

  assert {
    condition     = can(regex(":accelerator/", output.arn)) && length(output.ip_addresses) == 2
    error_message = "AWS must create the accelerator with two addresses."
  }

  assert {
    condition     = length(output.alarm_arns) == 2
    error_message = "AWS must accept both alarms in us-west-2."
  }
}

run "extras_off" {
  variables {
    listeners = {
      web = {
        port_ranges = [{ from_port = 80 }]
        endpoint_groups = {
          home = {
            region    = var.sandbox_region
            endpoints = { nlb = { id = run.setup_nlb.arn } }
          }
        }
      }
    }
  }

  assert {
    condition     = can(regex(":accelerator/", output.arn)) && length(output.alarm_arns) == 0
    error_message = "Flow logs, alarms and the port override must go without a new accelerator."
  }
}
