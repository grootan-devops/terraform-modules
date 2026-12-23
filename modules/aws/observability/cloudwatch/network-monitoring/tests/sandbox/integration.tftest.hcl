provider "aws" {}

variable "sandbox_role_arn" {
  type = string
}

variable "sandbox_zone" {
  type = string
}

variables {
  application = "nmo-sbx"
  environment = "dev"
  name        = "test"
}

run "setup_region" {
  state_key = "region"

  module {
    source = "../log-group"
  }

  variables {
    log_group_name = "/nmo-sbx/region"
    encryption     = "aws_key"
  }
}

run "setup_kms" {
  state_key = "kms"

  module {
    source = "../../../security/kms"
  }

  variables {
    deletion_window_in_days = 7
    key_user_arns           = { terraform = var.sandbox_role_arn }

    key_policy_statements = {
      logs = {
        principals = { Service = ["logs.${split(":", run.setup_region.arn)[3]}.amazonaws.com"] }
        actions = [
          "kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey",
          "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey",
        ]
        conditions = [
          { test = "ArnLike", variable = "kms:EncryptionContext:aws:logs:arn", values = ["arn:aws:logs:${split(":", run.setup_region.arn)[3]}:${split(":", run.setup_region.arn)[4]}:log-group:/aws/internet-monitor/nmo-sbx-dev-test-*"] },
        ]
      }
    }
  }
}

run "setup_vpc" {
  state_key = "vpc"

  module {
    source = "../../../network/vpc"
  }

  variables {
    cidr_block = "10.61.0.0/16"
    encryption = "aws_key"
    flow_logs  = { cloudwatch = { enabled = false } }

    subnets = {
      public = { type = "public", cidr_blocks = { (var.sandbox_zone) = "10.61.0.0/24" } }
      app    = { type = "isolated", cidr_blocks = { (var.sandbox_zone) = "10.61.1.0/24" } }
    }
  }
}

run "internet_monitor" {
  state_key = "internet"

  variables {
    kms_key_arn = run.setup_kms.arn

    internet_monitors = {
      web = {
        resource_arns           = [run.setup_vpc.arn]
        enabled                 = true
        traffic_percentage      = 50
        max_city_networks       = 10
        health_event_thresholds = { availability = 90 }
      }
    }

    alarms = { create = true }
  }

  assert {
    condition     = length(output.alarm_arns) == 2
    error_message = "AWS must accept the queries of the internet alarms."
  }

  assert {
    condition     = can(regex(":internetmonitor:.*:monitor/nmo-sbx-dev-test-web$", output.internet_monitor_arns["web"])) && aws_internetmonitor_monitor.this["web"].status == "ACTIVE"
    error_message = "AWS must create an active monitor."
  }

  assert {
    condition     = length(output.internet_monitor_log_group_names) == 4 && module.internet_monitor_log_group["web/byCity"].kms_key_arn == run.setup_kms.arn
    error_message = "AWS must use the four log groups of the module."
  }
}

run "internet_monitor_off" {
  state_key = "internet"

  variables {
    kms_key_arn = run.setup_kms.arn

    internet_monitors = {
      web = {
        resource_arns           = [run.setup_vpc.arn]
        enabled                 = false
        traffic_percentage      = 50
        max_city_networks       = 10
        health_event_thresholds = { availability = 90 }
      }
    }
  }

  assert {
    condition     = can(regex(":internetmonitor:.*:monitor/nmo-sbx-dev-test-web$", output.internet_monitor_arns["web"])) && aws_internetmonitor_monitor.this["web"].status == "INACTIVE"
    error_message = "AWS must accept turning the monitor off."
  }
}

run "probe_monitor" {
  state_key = "probes"

  variables {
    probe_monitors = {
      dc = {
        aggregation_period = 30
        probes = {
          ping = {
            source_subnet_arn = replace(run.setup_vpc.arn, "vpc/${run.setup_vpc.id}", "subnet/${run.setup_vpc.subnet_ids["app"][0]}")
            destination       = "192.0.2.10"
          }
          tcp = {
            source_subnet_arn = replace(run.setup_vpc.arn, "vpc/${run.setup_vpc.id}", "subnet/${run.setup_vpc.subnet_ids["app"][0]}")
            destination       = "192.0.2.10"
            tcp_port          = 443
            packet_size       = 100
          }
        }
      }
    }

    alarms = { create = true, thresholds = { dc_round_trip = 100000 } }
  }

  assert {
    condition     = length(output.alarm_arns) == 3
    error_message = "AWS must accept the queries of the probe alarms."
  }

  assert {
    condition     = can(regex(":networkmonitor:.*:monitor/nmo-sbx-dev-test-dc$", output.probe_monitor_arns["dc"])) && length(compact(values(output.probe_ids))) == 2
    error_message = "AWS must create the monitor and both probes."
  }
}

run "flow_scope" {
  state_key = "flow"

  variables {
    flow_scope = {}
  }

  assert {
    condition     = can(regex(":networkflowmonitor:.*:scope/", output.flow_scope_arn))
    error_message = "AWS must create the scope."
  }
}

run "flow_monitors" {
  state_key = "flow"

  variables {
    flow_scope = {}
    flow_monitors = {
      region = {
        local = [split(":", run.flow_scope.flow_scope_arn)[3]]
      }
      services = {
        local  = [split(":", run.flow_scope.flow_scope_arn)[3]]
        remote = ["S3", "DynamoDB"]
      }
    }

    alarms = { create = true, thresholds = { region_timeouts = 1000, region_retransmissions = 1000 } }
  }

  assert {
    condition     = length(output.alarm_arns) == 4
    error_message = "AWS must accept the queries of the flow alarms."
  }

  assert {
    condition     = output.flow_scope_arn == run.flow_scope.flow_scope_arn && can(regex(":monitor/nmo-sbx-dev-test-region$", output.flow_monitor_arns["region"]))
    error_message = "AWS must create the monitors in the same scope."
  }
}
