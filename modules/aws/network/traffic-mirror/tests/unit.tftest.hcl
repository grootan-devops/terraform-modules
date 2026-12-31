variables {
  application = "shop"
  environment = "dev"
  name        = "mirror"
}

mock_provider "aws" {
  mock_resource "aws_ec2_traffic_mirror_target" {
    defaults = {
      id  = "tmt-0aaaaaaaaaaaaaaaa"
      arn = "arn:aws:ec2:us-east-1:111122223333:traffic-mirror-target/tmt-0aaaaaaaaaaaaaaaa"
    }
  }

  mock_resource "aws_ec2_traffic_mirror_filter" {
    defaults = { id = "tmf-0bbbbbbbbbbbbbbbb" }
  }

  mock_resource "aws_ec2_traffic_mirror_session" {
    defaults = { id = "tms-0cccccccccccccccc" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:mocked" }
  }
}

run "defaults" {
  command = plan

  assert {
    condition     = length(aws_ec2_traffic_mirror_target.this) + length(aws_ec2_traffic_mirror_filter.this) + length(aws_ec2_traffic_mirror_filter_rule.this) + length(aws_ec2_traffic_mirror_session.this) + length(local.alarms) == 0
    error_message = "Nothing is created by default."
  }

  assert {
    condition     = length(output.target_ids) + length(output.target_arns) + length(output.filter_ids) + length(output.session_ids) + length(output.alarm_arns) == 0
    error_message = "Every output is empty by default."
  }
}

run "environment_unknown" {
  command = plan

  variables {
    environment = "production"
  }

  expect_failures = [var.environment]
}

run "application_empty" {
  command = plan

  variables {
    application = ""
  }

  expect_failures = [var.application]
}

run "name_space" {
  command = plan

  variables {
    name = "my mirror"
  }

  expect_failures = [var.name]
}

run "name_at_limit" {
  command = plan

  variables {
    name = replace(format("%171s", ""), " ", "x")
  }

  assert {
    condition     = length(local.rendered_name) == 180
    error_message = "180 characters must be accepted."
  }
}

run "name_too_long" {
  command = plan

  variables {
    name = replace(format("%172s", ""), " ", "x")
  }

  expect_failures = [var.name]
}

run "tags_too_many" {
  command = plan

  variables {
    tags = { for i in range(47) : "key${i}" => "v" }
  }

  expect_failures = [var.tags]
}

run "tags_reserved_prefix" {
  command = plan

  variables {
    tags = { "aws:team" = "sec" }
  }

  expect_failures = [var.tags]
}

run "null_inputs" {
  command = plan

  variables {
    targets  = null
    filters  = null
    sessions = null
    alarms   = null
    tags     = null
  }

  assert {
    condition     = length(aws_ec2_traffic_mirror_session.this) + length(aws_ec2_traffic_mirror_target.this) + length(aws_ec2_traffic_mirror_filter.this) == 0
    error_message = "null means the default."
  }
}

run "targets_of_each_type" {
  command   = apply
  state_key = "targets"

  variables {
    tags = { Team = "sec", Name = "other" }
    targets = {
      eni  = { network_interface_id = "eni-0123456789abcdef0", description = "Sensor" }
      nlb  = { network_load_balancer_arn = "arn:aws:elasticloadbalancing:us-east-1:111122223333:loadbalancer/net/sensors/1a2b3c4d5e6f7a8b" }
      gwlb = { gateway_load_balancer_endpoint_id = "vpce-0123456789abcdef0" }
    }
  }

  assert {
    condition     = aws_ec2_traffic_mirror_target.this["eni"].network_interface_id == "eni-0123456789abcdef0" && aws_ec2_traffic_mirror_target.this["eni"].description == "Sensor"
    error_message = "The interface target is expected."
  }

  assert {
    condition     = aws_ec2_traffic_mirror_target.this["nlb"].network_load_balancer_arn == "arn:aws:elasticloadbalancing:us-east-1:111122223333:loadbalancer/net/sensors/1a2b3c4d5e6f7a8b" && aws_ec2_traffic_mirror_target.this["gwlb"].gateway_load_balancer_endpoint_id == "vpce-0123456789abcdef0"
    error_message = "The load balancer and endpoint targets are expected."
  }

  assert {
    condition     = aws_ec2_traffic_mirror_target.this["nlb"].tags == tomap({ Application = "shop", Environment = "dev", Name = "shop-dev-mirror-nlb", ManagedBy = "Terraform", Team = "sec" })
    error_message = "Each target has the governance tags and its own name."
  }

  assert {
    condition     = length(output.target_arns) == 3 && output.target_ids["eni"] == "tmt-0aaaaaaaaaaaaaaaa"
    error_message = "The target outputs are expected."
  }
}

run "target_key_invalid" {
  command = plan

  variables {
    targets = { "my_sensor" = { network_interface_id = "eni-0123456789abcdef0" } }
  }

  expect_failures = [var.targets]
}

run "target_without_resource" {
  command = plan

  variables {
    targets = { a = {} }
  }

  expect_failures = [var.targets]
}

run "target_with_two_resources" {
  command = plan

  variables {
    targets = { a = { network_interface_id = "eni-0123456789abcdef0", gateway_load_balancer_endpoint_id = "vpce-0123456789abcdef0" } }
  }

  expect_failures = [var.targets]
}

run "target_interface_invalid" {
  command = plan

  variables {
    targets = { a = { network_interface_id = "i-0123456789abcdef0" } }
  }

  expect_failures = [var.targets]
}

run "target_application_load_balancer" {
  command = plan

  variables {
    targets = { a = { network_load_balancer_arn = "arn:aws:elasticloadbalancing:us-east-1:111122223333:loadbalancer/app/web/1a2b3c4d5e6f7a8b" } }
  }

  expect_failures = [var.targets]
}

run "target_endpoint_invalid" {
  command = plan

  variables {
    targets = { a = { gateway_load_balancer_endpoint_id = "vpce-svc-0123456789abcdef0" } }
  }

  expect_failures = [var.targets]
}

run "filter_with_all_fields" {
  command   = apply
  state_key = "filters"

  variables {
    filters = {
      web = {
        description      = "Web"
        network_services = ["amazon-dns"]
        ingress_rules = {
          https = {
            rule_number            = 100
            rule_action            = "accept"
            protocol               = 6
            source_cidr_block      = "0.0.0.0/0"
            destination_cidr_block = "10.0.0.0/16"
            source_port_range      = { from_port = 1024, to_port = 65535 }
            destination_port_range = { from_port = 443 }
            description            = "HTTPS"
          }
        }
        egress_rules = {
          all = { rule_number = 100, rule_action = "reject", source_cidr_block = "2001:db8::/56", destination_cidr_block = "::/0" }
        }
      }
    }
  }

  assert {
    condition     = aws_ec2_traffic_mirror_filter.this["web"].description == "Web" && aws_ec2_traffic_mirror_filter.this["web"].network_services == toset(["amazon-dns"])
    error_message = "The filter fields are expected."
  }

  assert {
    condition     = aws_ec2_traffic_mirror_filter_rule.this["web/ingress/https"].traffic_direction == "ingress" && aws_ec2_traffic_mirror_filter_rule.this["web/ingress/https"].rule_number == 100 && aws_ec2_traffic_mirror_filter_rule.this["web/ingress/https"].rule_action == "accept" && aws_ec2_traffic_mirror_filter_rule.this["web/ingress/https"].protocol == 6 && aws_ec2_traffic_mirror_filter_rule.this["web/ingress/https"].description == "HTTPS"
    error_message = "The rule fields are expected."
  }

  assert {
    condition     = aws_ec2_traffic_mirror_filter_rule.this["web/ingress/https"].source_port_range[0].from_port == 1024 && aws_ec2_traffic_mirror_filter_rule.this["web/ingress/https"].source_port_range[0].to_port == 65535 && aws_ec2_traffic_mirror_filter_rule.this["web/ingress/https"].destination_port_range[0].to_port == 443
    error_message = "The port ranges are expected, and to_port defaults to from_port."
  }

  assert {
    condition     = aws_ec2_traffic_mirror_filter_rule.this["web/egress/all"].traffic_direction == "egress" && aws_ec2_traffic_mirror_filter_rule.this["web/egress/all"].destination_cidr_block == "::/0" && length(aws_ec2_traffic_mirror_filter_rule.this["web/egress/all"].source_port_range) == 0
    error_message = "The IPv6 egress rule without ports is expected."
  }

  assert {
    condition     = output.filter_ids["web"] == "tmf-0bbbbbbbbbbbbbbbb" && aws_ec2_traffic_mirror_filter_rule.this["web/egress/all"].traffic_mirror_filter_id == "tmf-0bbbbbbbbbbbbbbbb"
    error_message = "The rules belong to the filter."
  }
}

run "filter_without_rules" {
  command = plan

  variables {
    filters = { none = {} }
  }

  assert {
    condition     = length(aws_ec2_traffic_mirror_filter.this) == 1 && length(aws_ec2_traffic_mirror_filter_rule.this) == 0
    error_message = "An empty filter is allowed and copies nothing."
  }
}

run "ten_rules_and_limits" {
  command = plan

  variables {
    filters = {
      f = {
        ingress_rules = { for i in range(5) : "r${i}" => { rule_number = i + 1, rule_action = "accept", protocol = 17, source_cidr_block = "10.0.0.0/16", destination_cidr_block = "10.0.0.0/16", destination_port_range = { from_port = 1, to_port = 65535 } } }
        egress_rules  = { for i in range(5) : "r${i}" => { rule_number = i + 1, rule_action = "reject", protocol = 255, source_cidr_block = "10.0.0.0/16", destination_cidr_block = "10.0.0.0/16" } }
      }
    }
  }

  assert {
    condition     = length(aws_ec2_traffic_mirror_filter_rule.this) == 10
    error_message = "10 rules and the same number in both directions are accepted."
  }
}

run "filter_key_invalid" {
  command = plan

  variables {
    filters = { "My" = {} }
  }

  expect_failures = [var.filters]
}

run "network_service_unknown" {
  command = plan

  variables {
    filters = { f = { network_services = ["amazon-ntp"] } }
  }

  expect_failures = [var.filters]
}

run "eleven_rules" {
  command = plan

  variables {
    filters = { f = { ingress_rules = { for i in range(11) : "r${i}" => { rule_number = i + 1, rule_action = "accept", source_cidr_block = "10.0.0.0/16", destination_cidr_block = "10.0.0.0/16" } } } }
  }

  expect_failures = [var.filters]
}

run "rule_number_twice" {
  command = plan

  variables {
    filters = { f = { ingress_rules = { a = { rule_number = 100, rule_action = "accept", source_cidr_block = "10.0.0.0/16", destination_cidr_block = "10.0.0.0/16" }, b = { rule_number = 100, rule_action = "accept", source_cidr_block = "10.0.0.0/16", destination_cidr_block = "10.0.0.0/16" } } } }
  }

  expect_failures = [var.filters]
}

run "rule_number_zero" {
  command = plan

  variables {
    filters = { f = { ingress_rules = { a = { rule_number = 0, rule_action = "accept", source_cidr_block = "10.0.0.0/16", destination_cidr_block = "10.0.0.0/16" } } } }
  }

  expect_failures = [var.filters]
}

run "rule_action_unknown" {
  command = plan

  variables {
    filters = { f = { ingress_rules = { a = { rule_number = 100, rule_action = "allow", source_cidr_block = "10.0.0.0/16", destination_cidr_block = "10.0.0.0/16" } } } }
  }

  expect_failures = [var.filters]
}

run "protocol_zero" {
  command = plan

  variables {
    filters = { f = { ingress_rules = { a = { rule_number = 100, rule_action = "accept", source_cidr_block = "10.0.0.0/16", destination_cidr_block = "10.0.0.0/16", protocol = 0 } } } }
  }

  expect_failures = [var.filters]
}

run "protocol_too_high" {
  command = plan

  variables {
    filters = { f = { ingress_rules = { a = { rule_number = 100, rule_action = "accept", source_cidr_block = "10.0.0.0/16", destination_cidr_block = "10.0.0.0/16", protocol = 256 } } } }
  }

  expect_failures = [var.filters]
}

run "ports_without_protocol" {
  command = plan

  variables {
    filters = { f = { ingress_rules = { a = { rule_number = 100, rule_action = "accept", source_cidr_block = "10.0.0.0/16", destination_cidr_block = "10.0.0.0/16", destination_port_range = { from_port = 443 } } } } }
  }

  expect_failures = [var.filters]
}

run "ports_with_icmp" {
  command = plan

  variables {
    filters = { f = { ingress_rules = { a = { rule_number = 100, rule_action = "accept", source_cidr_block = "10.0.0.0/16", destination_cidr_block = "10.0.0.0/16", protocol = 1, source_port_range = { from_port = 1 } } } } }
  }

  expect_failures = [var.filters]
}

run "port_zero" {
  command = plan

  variables {
    filters = { f = { ingress_rules = { a = { rule_number = 100, rule_action = "accept", source_cidr_block = "10.0.0.0/16", destination_cidr_block = "10.0.0.0/16", protocol = 6, destination_port_range = { from_port = 0 } } } } }
  }

  expect_failures = [var.filters]
}

run "port_range_backwards" {
  command = plan

  variables {
    filters = { f = { ingress_rules = { a = { rule_number = 100, rule_action = "accept", source_cidr_block = "10.0.0.0/16", destination_cidr_block = "10.0.0.0/16", protocol = 6, source_port_range = { from_port = 443, to_port = 80 } } } } }
  }

  expect_failures = [var.filters]
}

run "cidr_with_host_bits" {
  command = plan

  variables {
    filters = { f = { ingress_rules = { a = { rule_number = 100, rule_action = "accept", source_cidr_block = "10.0.0.1/16", destination_cidr_block = "10.0.0.0/16" } } } }
  }

  expect_failures = [var.filters]
}

run "cidr_invalid" {
  command = plan

  variables {
    filters = { f = { ingress_rules = { a = { rule_number = 100, rule_action = "accept", source_cidr_block = "10.0.0.0/16", destination_cidr_block = "10.0.0.0" } } } }
  }

  expect_failures = [var.filters]
}

run "cidr_families_mixed" {
  command = plan

  variables {
    filters = { f = { ingress_rules = { a = { rule_number = 100, rule_action = "accept", source_cidr_block = "10.0.0.0/16", destination_cidr_block = "::/0" } } } }
  }

  expect_failures = [var.filters]
}

run "session_with_keys" {
  command   = apply
  state_key = "sessions"

  variables {
    targets  = { sensor = { network_interface_id = "eni-0fedcba9876543210" } }
    filters  = { all = { ingress_rules = { a = { rule_number = 100, rule_action = "accept", source_cidr_block = "10.0.0.0/16", destination_cidr_block = "10.0.0.0/16" } } } }
    sessions = { app = { network_interface_id = "eni-0123456789abcdef0", session_number = 7, target = "sensor", filter = "all", packet_length = 128, virtual_network_id = 42, description = "App" } }
  }

  assert {
    condition     = aws_ec2_traffic_mirror_session.this["app"].traffic_mirror_target_id == "tmt-0aaaaaaaaaaaaaaaa" && aws_ec2_traffic_mirror_session.this["app"].traffic_mirror_filter_id == "tmf-0bbbbbbbbbbbbbbbb"
    error_message = "The keys must lead to the target and filter of this call."
  }

  assert {
    condition     = aws_ec2_traffic_mirror_session.this["app"].network_interface_id == "eni-0123456789abcdef0" && aws_ec2_traffic_mirror_session.this["app"].session_number == 7 && aws_ec2_traffic_mirror_session.this["app"].packet_length == 128 && aws_ec2_traffic_mirror_session.this["app"].virtual_network_id == 42 && aws_ec2_traffic_mirror_session.this["app"].description == "App"
    error_message = "The session fields are expected."
  }

  assert {
    condition     = aws_ec2_traffic_mirror_session.this["app"].tags["Name"] == "shop-dev-mirror-app" && output.session_ids["app"] == "tms-0cccccccccccccccc"
    error_message = "Name tag and output are expected."
  }
}

run "session_removed_again" {
  command   = apply
  state_key = "sessions"

  variables {
    targets = { sensor = { network_interface_id = "eni-0fedcba9876543210" } }
    filters = { all = { ingress_rules = { a = { rule_number = 100, rule_action = "accept", source_cidr_block = "10.0.0.0/16", destination_cidr_block = "10.0.0.0/16" } } } }
  }

  assert {
    condition     = length(aws_ec2_traffic_mirror_session.this) == 0 && length(aws_ec2_traffic_mirror_target.this) == 1 && length(aws_ec2_traffic_mirror_filter.this) == 1
    error_message = "The session goes, target and filter stay."
  }
}

run "session_with_outside_ids" {
  command = plan

  variables {
    sessions = { app = { network_interface_id = "eni-0123456789abcdef0", session_number = 1, target_id = "tmt-0123456789abcdef0", filter_id = "tmf-0123456789abcdef0" } }
  }

  assert {
    condition     = aws_ec2_traffic_mirror_session.this["app"].traffic_mirror_target_id == "tmt-0123456789abcdef0" && aws_ec2_traffic_mirror_session.this["app"].traffic_mirror_filter_id == "tmf-0123456789abcdef0" && length(aws_ec2_traffic_mirror_target.this) == 0
    error_message = "IDs from outside are used as they are."
  }
}

run "session_limits" {
  command = plan

  variables {
    sessions = {
      a = { network_interface_id = "eni-0123456789abcdef0", session_number = 1, packet_length = 35, virtual_network_id = 1, target_id = "tmt-0123456789abcdef0", filter_id = "tmf-0123456789abcdef0" }
      b = { network_interface_id = "eni-0123456789abcdef0", session_number = 32766, packet_length = 8500, virtual_network_id = 16777215, target_id = "tmt-0123456789abcdef0", filter_id = "tmf-0123456789abcdef0" }
      c = { network_interface_id = "eni-0123456789abcdef0", session_number = 2, target_id = "tmt-0123456789abcdef0", filter_id = "tmf-0123456789abcdef0" }
    }
  }

  assert {
    condition     = length(aws_ec2_traffic_mirror_session.this) == 3
    error_message = "3 sessions and the limit values are accepted."
  }
}

run "session_key_invalid" {
  command = plan

  variables {
    sessions = { "1app" = { network_interface_id = "eni-0123456789abcdef0", session_number = 1, target_id = "tmt-0123456789abcdef0", filter_id = "tmf-0123456789abcdef0" } }
  }

  expect_failures = [var.sessions]
}

run "session_two_targets" {
  command = plan

  variables {
    targets  = { sensor = { network_interface_id = "eni-0fedcba9876543210" } }
    filters  = { all = { ingress_rules = { a = { rule_number = 100, rule_action = "accept", source_cidr_block = "10.0.0.0/16", destination_cidr_block = "10.0.0.0/16" } } } }
    sessions = { app = { network_interface_id = "eni-0123456789abcdef0", session_number = 1, target = "sensor", target_id = "tmt-0123456789abcdef0", filter_id = "tmf-0123456789abcdef0" } }
  }

  expect_failures = [var.sessions]
}

run "session_no_target" {
  command = plan

  variables {
    sessions = { app = { network_interface_id = "eni-0123456789abcdef0", session_number = 1, filter_id = "tmf-0123456789abcdef0" } }
  }

  expect_failures = [var.sessions]
}

run "session_two_filters" {
  command = plan

  variables {
    targets  = { sensor = { network_interface_id = "eni-0fedcba9876543210" } }
    filters  = { all = { ingress_rules = { a = { rule_number = 100, rule_action = "accept", source_cidr_block = "10.0.0.0/16", destination_cidr_block = "10.0.0.0/16" } } } }
    sessions = { app = { network_interface_id = "eni-0123456789abcdef0", session_number = 1, filter = "all", target_id = "tmt-0123456789abcdef0", filter_id = "tmf-0123456789abcdef0" } }
  }

  expect_failures = [var.sessions]
}

run "session_no_filter" {
  command = plan

  variables {
    sessions = { app = { network_interface_id = "eni-0123456789abcdef0", session_number = 1, target_id = "tmt-0123456789abcdef0" } }
  }

  expect_failures = [var.sessions]
}

run "session_unknown_target_key" {
  command = plan

  variables {
    targets  = { sensor = { network_interface_id = "eni-0fedcba9876543210" } }
    filters  = { all = { ingress_rules = { a = { rule_number = 100, rule_action = "accept", source_cidr_block = "10.0.0.0/16", destination_cidr_block = "10.0.0.0/16" } } } }
    sessions = { app = { network_interface_id = "eni-0123456789abcdef0", session_number = 1, target = "other", filter = "all" } }
  }

  expect_failures = [var.sessions]
}

run "session_unknown_filter_key" {
  command = plan

  variables {
    targets  = { sensor = { network_interface_id = "eni-0fedcba9876543210" } }
    filters  = { all = { ingress_rules = { a = { rule_number = 100, rule_action = "accept", source_cidr_block = "10.0.0.0/16", destination_cidr_block = "10.0.0.0/16" } } } }
    sessions = { app = { network_interface_id = "eni-0123456789abcdef0", session_number = 1, target = "sensor", filter = "other" } }
  }

  expect_failures = [var.sessions]
}

run "session_interface_invalid" {
  command = plan

  variables {
    sessions = { app = { network_interface_id = "i-0123456789abcdef0", session_number = 1, target_id = "tmt-0123456789abcdef0", filter_id = "tmf-0123456789abcdef0" } }
  }

  expect_failures = [var.sessions]
}

run "session_target_id_invalid" {
  command = plan

  variables {
    sessions = { app = { network_interface_id = "eni-0123456789abcdef0", session_number = 1, target_id = "tmf-0123456789abcdef0", filter_id = "tmf-0123456789abcdef0" } }
  }

  expect_failures = [var.sessions]
}

run "session_filter_id_invalid" {
  command = plan

  variables {
    sessions = { app = { network_interface_id = "eni-0123456789abcdef0", session_number = 1, target_id = "tmt-0123456789abcdef0", filter_id = "tmt-0123456789abcdef0" } }
  }

  expect_failures = [var.sessions]
}

run "session_instance_invalid" {
  command = plan

  variables {
    sessions = { app = { network_interface_id = "eni-0123456789abcdef0", session_number = 1, target_id = "tmt-0123456789abcdef0", filter_id = "tmf-0123456789abcdef0", source_instance = { id = "eni-0123456789abcdef0" } } }
  }

  expect_failures = [var.sessions]
}

run "session_number_zero" {
  command = plan

  variables {
    sessions = { app = { network_interface_id = "eni-0123456789abcdef0", session_number = 0, target_id = "tmt-0123456789abcdef0", filter_id = "tmf-0123456789abcdef0" } }
  }

  expect_failures = [var.sessions]
}

run "session_number_too_high" {
  command = plan

  variables {
    sessions = { app = { network_interface_id = "eni-0123456789abcdef0", session_number = 32767, target_id = "tmt-0123456789abcdef0", filter_id = "tmf-0123456789abcdef0" } }
  }

  expect_failures = [var.sessions]
}

run "four_sessions_on_one_interface" {
  command = plan

  variables {
    sessions = { for i in range(4) : "s${i}" => { network_interface_id = "eni-0123456789abcdef0", session_number = i + 1, target_id = "tmt-0123456789abcdef0", filter_id = "tmf-0123456789abcdef0" } }
  }

  expect_failures = [var.sessions]
}

run "session_number_twice" {
  command = plan

  variables {
    sessions = { a = { network_interface_id = "eni-0123456789abcdef0", session_number = 1, target_id = "tmt-0123456789abcdef0", filter_id = "tmf-0123456789abcdef0" }, b = { network_interface_id = "eni-0123456789abcdef0", session_number = 1, target_id = "tmt-0123456789abcdef0", filter_id = "tmf-0123456789abcdef0" } }
  }

  expect_failures = [var.sessions]
}

run "source_is_a_target" {
  command = plan

  variables {
    targets  = { sensor = { network_interface_id = "eni-0123456789abcdef0" } }
    sessions = { app = { network_interface_id = "eni-0123456789abcdef0", session_number = 1, target_id = "tmt-0123456789abcdef0", filter_id = "tmf-0123456789abcdef0" } }
  }

  expect_failures = [var.sessions]
}

run "packet_length_too_small" {
  command = plan

  variables {
    sessions = { app = { network_interface_id = "eni-0123456789abcdef0", session_number = 1, target_id = "tmt-0123456789abcdef0", filter_id = "tmf-0123456789abcdef0", packet_length = 34 } }
  }

  expect_failures = [var.sessions]
}

run "packet_length_too_big" {
  command = plan

  variables {
    sessions = { app = { network_interface_id = "eni-0123456789abcdef0", session_number = 1, target_id = "tmt-0123456789abcdef0", filter_id = "tmf-0123456789abcdef0", packet_length = 8501 } }
  }

  expect_failures = [var.sessions]
}

run "vni_zero" {
  command = plan

  variables {
    sessions = { app = { network_interface_id = "eni-0123456789abcdef0", session_number = 1, target_id = "tmt-0123456789abcdef0", filter_id = "tmf-0123456789abcdef0", virtual_network_id = 0 } }
  }

  expect_failures = [var.sessions]
}

run "vni_too_big" {
  command = plan

  variables {
    sessions = { app = { network_interface_id = "eni-0123456789abcdef0", session_number = 1, target_id = "tmt-0123456789abcdef0", filter_id = "tmf-0123456789abcdef0", virtual_network_id = 16777216 } }
  }

  expect_failures = [var.sessions]
}

run "alarms_on" {
  command   = apply
  state_key = "alarms"

  variables {
    sessions = {
      app   = { network_interface_id = "eni-0123456789abcdef0", session_number = 1, target_id = "tmt-0123456789abcdef0", filter_id = "tmf-0123456789abcdef0", source_instance = { id = "i-0123456789abcdef0" } }
      other = { network_interface_id = "eni-0fedcba9876543210", session_number = 1, target_id = "tmt-0123456789abcdef0", filter_id = "tmf-0123456789abcdef0" }
    }
    alarms = { create = true, sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts" }
  }

  assert {
    condition     = toset(keys(output.alarm_arns)) == toset(["app_skipped_in", "app_skipped_out"])
    error_message = "Alarms only for the session with source_instance."
  }

  assert {
    condition     = local.alarms["app_skipped_in"].metric_name == "NetworkSkipMirrorIn" && local.alarms["app_skipped_out"].metric_name == "NetworkSkipMirrorOut" && local.alarms["app_skipped_in"].namespace == "AWS/EC2" && local.alarms["app_skipped_in"].threshold == 0
    error_message = "The dropped bytes of the instance are watched."
  }

  assert {
    condition     = local.alarms["app_skipped_in"].dimensions.InstanceId == "i-0123456789abcdef0"
    error_message = "The alarm names the source instance."
  }
}

run "alarms_disabled_and_threshold" {
  command   = apply
  state_key = "alarms"

  variables {
    sessions = {
      app   = { network_interface_id = "eni-0123456789abcdef0", session_number = 1, target_id = "tmt-0123456789abcdef0", filter_id = "tmf-0123456789abcdef0", source_instance = { id = "i-0123456789abcdef0" } }
      other = { network_interface_id = "eni-0fedcba9876543210", session_number = 1, target_id = "tmt-0123456789abcdef0", filter_id = "tmf-0123456789abcdef0" }
    }
    alarms = { create = true, disabled = ["app_skipped_out"], thresholds = { app_skipped_in = 1000 } }
  }

  assert {
    condition     = toset(keys(output.alarm_arns)) == toset(["app_skipped_in"]) && local.alarms["app_skipped_in"].threshold == 1000
    error_message = "disabled removes one alarm and thresholds sets the other."
  }
}

run "alarms_off_again" {
  command   = apply
  state_key = "alarms"

  variables {
    sessions = {
      app   = { network_interface_id = "eni-0123456789abcdef0", session_number = 1, target_id = "tmt-0123456789abcdef0", filter_id = "tmf-0123456789abcdef0", source_instance = { id = "i-0123456789abcdef0" } }
      other = { network_interface_id = "eni-0fedcba9876543210", session_number = 1, target_id = "tmt-0123456789abcdef0", filter_id = "tmf-0123456789abcdef0" }
    }
  }

  assert {
    condition     = length(output.alarm_arns) == 0 && length(aws_ec2_traffic_mirror_session.this) == 2
    error_message = "Alarms go and the sessions stay."
  }
}

run "alarms_unknown_key" {
  command = plan

  variables {
    sessions = {
      app   = { network_interface_id = "eni-0123456789abcdef0", session_number = 1, target_id = "tmt-0123456789abcdef0", filter_id = "tmf-0123456789abcdef0", source_instance = { id = "i-0123456789abcdef0" } }
      other = { network_interface_id = "eni-0fedcba9876543210", session_number = 1, target_id = "tmt-0123456789abcdef0", filter_id = "tmf-0123456789abcdef0" }
    }
    alarms = { create = true, disabled = ["other_skipped_in"] }
  }

  expect_failures = [var.alarms]
}

run "alarms_negative_threshold" {
  command = plan

  variables {
    sessions = {
      app   = { network_interface_id = "eni-0123456789abcdef0", session_number = 1, target_id = "tmt-0123456789abcdef0", filter_id = "tmf-0123456789abcdef0", source_instance = { id = "i-0123456789abcdef0" } }
      other = { network_interface_id = "eni-0fedcba9876543210", session_number = 1, target_id = "tmt-0123456789abcdef0", filter_id = "tmf-0123456789abcdef0" }
    }
    alarms = { create = true, thresholds = { app_skipped_in = -1 } }
  }

  expect_failures = [var.alarms]
}

run "alarms_topic_invalid" {
  command = plan

  variables {
    alarms = { sns_topic_arn = "alerts" }
  }

  expect_failures = [var.alarms]
}
