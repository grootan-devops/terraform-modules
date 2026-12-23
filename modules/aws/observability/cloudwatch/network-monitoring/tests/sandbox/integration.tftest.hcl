provider "aws" {}

variable "sandbox_role_arn" {
  type = string
}

variables {
  application = "nmo-sbx"
  environment = "dev"
  name        = "test"
}

run "setup_kms" {
  state_key = "kms"

  module {
    source = "../../../security/kms"
  }

  variables {
    deletion_window_in_days = 7
    key_user_arns           = { terraform = var.sandbox_role_arn }
  }
}

run "setup_vpc" {
  state_key = "vpc"

  module {
    source = "../../../network/vpc"
  }

  variables {
    kms_key_arn = run.setup_kms.arn
    cidr_block  = "10.61.0.0/16"
    ha          = { multi_az = false }
    subnets     = { public = { cidrs = ["10.61.0.0/24"] }, private = { cidrs = ["10.61.1.0/24"] } }
    nat         = { mode = "none" }
    logging     = { create = false }
  }
}

run "internet_monitor" {
  state_key = "internet"

  variables {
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
}

run "internet_monitor_off" {
  state_key = "internet"

  variables {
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
            source_subnet_arn = replace(run.setup_vpc.arn, "vpc/${run.setup_vpc.id}", "subnet/${run.setup_vpc.subnet_ids["private"][0]}")
            destination       = "192.0.2.10"
          }
          tcp = {
            source_subnet_arn = replace(run.setup_vpc.arn, "vpc/${run.setup_vpc.id}", "subnet/${run.setup_vpc.subnet_ids["private"][0]}")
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
