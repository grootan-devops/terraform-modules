mock_provider "aws" {
  mock_resource "aws_ec2_traffic_mirror_filter" {
    defaults = {
      id = "tmf-0123456789abcdef0"
    }
  }

  mock_resource "aws_ec2_traffic_mirror_target" {
    defaults = {
      id = "tmt-0123456789abcdef0"
    }
  }

  mock_resource "aws_ec2_traffic_mirror_session" {
    defaults = {
      id = "tms-0123456789abcdef0"
    }
  }
}

variables {
  application = "security"
  environment = "prod"
  name        = "ids"

  targets = {
    sensor = {
      network_load_balancer_arn = "arn:aws:elasticloadbalancing:us-east-1:111122223333:loadbalancer/net/ids-sensors/0123456789abcdef0"
    }
  }

  filters = {
    web = {
      inbound_rules = {
        https = {
          rule_number            = 100
          rule_action            = "accept"
          protocol               = 6
          source_cidr_block      = "10.0.0.0/16"
          destination_cidr_block = "10.0.0.0/16"
          destination_port_range = { from_port = 443, to_port = 443 }
        }
      }
      outbound_rules = {
        https = {
          rule_number            = 100
          rule_action            = "accept"
          protocol               = 6
          source_cidr_block      = "10.0.0.0/16"
          destination_cidr_block = "10.0.0.0/16"
          source_port_range      = { from_port = 443, to_port = 443 }
        }
      }
    }
  }

  sessions = {
    web-app = {
      network_interface_id = "eni-0123456789abcdef0"
      target               = "sensor"
      filter               = "web"
      session_number       = 1
    }
  }
}

run "filter_rules_are_keyed_by_direction" {
  command = plan

  assert {
    condition     = aws_ec2_traffic_mirror_filter_rule.this["web:ingress:https"].traffic_direction == "ingress"
    error_message = "inbound_rules must map to ingress."
  }

  assert {
    condition     = aws_ec2_traffic_mirror_filter_rule.this["web:egress:https"].traffic_direction == "egress"
    error_message = "outbound_rules must map to egress."
  }
}

run "no_filter_without_rules" {
  command = plan

  variables {
    filters = {
      empty = {}
    }
    sessions = {}
  }

  expect_failures = [var.filters]
}

run "rule_numbers_unique_per_direction" {
  command = plan

  variables {
    filters = {
      web = {
        inbound_rules = {
          a = { rule_number = 100, rule_action = "accept", source_cidr_block = "10.0.0.0/16", destination_cidr_block = "10.0.0.0/16" }
          b = { rule_number = 100, rule_action = "reject", source_cidr_block = "0.0.0.0/0", destination_cidr_block = "0.0.0.0/0" }
        }
      }
    }
  }

  expect_failures = [var.filters]
}

run "target_needs_exactly_one_type" {
  command = plan

  variables {
    targets = {
      sensor = {
        network_interface_id      = "eni-0123456789abcdef0"
        network_load_balancer_arn = "arn:aws:elasticloadbalancing:us-east-1:111122223333:loadbalancer/net/ids-sensors/0123456789abcdef0"
      }
    }
  }

  expect_failures = [var.targets]
}

run "session_number_range" {
  command = plan

  variables {
    sessions = {
      web-app = {
        network_interface_id = "eni-0123456789abcdef0"
        target               = "sensor"
        filter               = "web"
        session_number       = 0
      }
    }
  }

  expect_failures = [var.sessions]
}
