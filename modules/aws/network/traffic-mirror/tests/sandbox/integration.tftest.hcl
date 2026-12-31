variable "sandbox_region" {
  type = string
}

provider "aws" {}

variables {
  application = "mirror-sbx"
  environment = "dev"
  name        = "mirror"
}

run "setup_vpc" {
  state_key = "vpc"

  module {
    source = "../vpc"
  }

  variables {
    cidr_block = "10.230.0.0/16"
    encryption = "aws_key"
    subnets = {
      private = {
        type        = "private"
        cidr_blocks = { "${var.sandbox_region}a" = "10.230.0.0/24", "${var.sandbox_region}b" = "10.230.1.0/24" }
      }
    }
    flow_logs = { cloudwatch = { enabled = false } }
  }
}

run "setup_source" {
  state_key = "source"

  module {
    source = "./tests/sandbox/source"
  }

  variables {
    subnet_id = run.setup_vpc.subnet_ids["private"][0]
  }
}

run "setup_sensor" {
  state_key = "sensor"

  module {
    source = "./tests/sandbox/source"
  }

  variables {
    subnet_id = run.setup_vpc.subnet_ids["private"][0]
  }
}

run "setup_nlb" {
  state_key = "nlb"

  module {
    source = "../load-balancer"
  }

  variables {
    type                = "network"
    vpc_id              = run.setup_vpc.id
    subnet_ids          = run.setup_vpc.subnet_ids["private"]
    deletion_protection = false
    target_groups       = { sensors = { protocol = "UDP", port = 4789, health_check = { protocol = "TCP", port = "8080" } } }
    listeners           = { vxlan = { protocol = "UDP", port = 4789, forward_to = "sensors" } }
  }
}

run "mirror" {
  variables {
    targets = {
      sensor = { network_interface_id = run.setup_sensor.network_interface_id, description = "first" }
      fleet  = { network_load_balancer_arn = run.setup_nlb.arn, description = "first" }
    }

    filters = {
      web = {
        description      = "first"
        network_services = ["amazon-dns"]
        ingress_rules = {
          https = {
            rule_number            = 100
            rule_action            = "accept"
            protocol               = 6
            source_cidr_block      = "0.0.0.0/0"
            destination_cidr_block = "10.230.0.0/16"
            destination_port_range = { from_port = 443 }
          }
          https-ipv6 = {
            rule_number            = 200
            rule_action            = "accept"
            protocol               = 6
            source_cidr_block      = "::/0"
            destination_cidr_block = "::/0"
            destination_port_range = { from_port = 443 }
          }
        }
        egress_rules = {
          all = { rule_number = 100, rule_action = "accept", source_cidr_block = "10.230.0.0/16", destination_cidr_block = "0.0.0.0/0" }
        }
      }
    }

    sessions = {
      app = {
        network_interface_id = run.setup_source.network_interface_id
        session_number       = 1
        target               = "sensor"
        filter               = "web"
        packet_length        = 8500
        virtual_network_id   = 100
        source_instance      = { id = run.setup_source.instance_id }
      }
      fleet = {
        network_interface_id = run.setup_source.network_interface_id
        session_number       = 2
        target               = "fleet"
        filter               = "web"
      }
    }

    alarms = { create = true }
  }

  assert {
    condition     = alltrue([for key in ["sensor", "fleet"] : can(regex(":traffic-mirror-target/tmt-", output.target_arns[key]))])
    error_message = "AWS must accept an interface and a load balancer target."
  }

  assert {
    condition     = length(output.session_ids) == 2 && length(output.alarm_arns) == 2
    error_message = "AWS must accept both sessions and both alarms."
  }
}

run "replace_target_and_filter" {
  variables {
    targets = {
      sensor = { network_interface_id = run.setup_sensor.network_interface_id, description = "second" }
      fleet  = { network_load_balancer_arn = run.setup_nlb.arn, description = "second" }
    }

    filters = {
      web = {
        description = "second"
        egress_rules = {
          all = { rule_number = 100, rule_action = "accept", source_cidr_block = "10.230.0.0/16", destination_cidr_block = "0.0.0.0/0" }
        }
      }
    }

    sessions = {
      app = {
        network_interface_id = run.setup_source.network_interface_id
        session_number       = 1
        target               = "sensor"
        filter               = "web"
      }
      fleet = {
        network_interface_id = run.setup_source.network_interface_id
        session_number       = 2
        target               = "fleet"
        filter               = "web"
      }
    }
  }

  assert {
    condition     = output.target_ids["sensor"] != run.mirror.target_ids["sensor"] && output.target_ids["fleet"] != run.mirror.target_ids["fleet"] && output.filter_ids["web"] != run.mirror.filter_ids["web"]
    error_message = "Targets and filter in use must be replaced without an error."
  }

  assert {
    condition     = length(output.session_ids) == 2 && length(output.alarm_arns) == 0
    error_message = "The sessions stay and the alarms go."
  }
}
