variables {
  application = "shop"
  environment = "dev"
  name        = "net"
  kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
}

mock_provider "aws" {
  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:mocked" }
  }

  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_region" {
    defaults = { region = "eu-west-1" }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws", dns_suffix = "amazonaws.com" }
  }

  mock_data "aws_kms_key" {
    defaults = {
      arn            = "arn:aws:kms:eu-west-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  mock_resource "aws_internetmonitor_monitor" {
    defaults = { arn = "arn:aws:internetmonitor:eu-west-1:111122223333:monitor/x" }
  }

  mock_resource "aws_networkmonitor_monitor" {
    defaults = { arn = "arn:aws:networkmonitor:eu-west-1:111122223333:monitor/x" }
  }

  mock_resource "aws_networkmonitor_probe" {
    defaults = { probe_id = "probe-1" }
  }

  mock_resource "aws_networkflowmonitor_scope" {
    defaults = { scope_arn = "arn:aws:networkflowmonitor:eu-west-1:111122223333:scope/0a1b" }
  }

  mock_resource "aws_networkflowmonitor_monitor" {
    defaults = { monitor_arn = "arn:aws:networkflowmonitor:eu-west-1:111122223333:monitor/x" }
  }
}

run "nothing_by_default" {
  command = apply

  variables {
    kms_key_arn = null
  }

  assert {
    condition     = length(module.internet_monitor_log_group) == 0 && length(output.internet_monitor_log_group_names) == 0
    error_message = "No log group without an internet monitor."
  }

  assert {
    condition     = length(aws_internetmonitor_monitor.this) == 0 && length(aws_networkmonitor_monitor.this) == 0 && length(aws_networkmonitor_probe.this) == 0 && length(aws_networkflowmonitor_scope.this) == 0 && length(aws_networkflowmonitor_monitor.this) == 0
    error_message = "Every part must be off by default."
  }

  assert {
    condition     = output.flow_scope_arn == null && length(output.internet_monitor_arns) == 0 && length(output.probe_ids) == 0 && length(output.flow_monitor_arns) == 0
    error_message = "Outputs must be empty."
  }
}

run "internet_defaults" {
  command = apply

  variables {
    internet_monitors = { a = { resource_arns = ["arn:aws:ec2:eu-west-1:111122223333:vpc/vpc-0a1"] } }
  }

  assert {
    condition     = aws_internetmonitor_monitor.this["a"].monitor_name == "shop-dev-net-a" && aws_internetmonitor_monitor.this["a"].resources == toset(["arn:aws:ec2:eu-west-1:111122223333:vpc/vpc-0a1"]) && aws_internetmonitor_monitor.this["a"].status == "ACTIVE" && aws_internetmonitor_monitor.this["a"].traffic_percentage_to_monitor == 100 && aws_internetmonitor_monitor.this["a"].max_city_networks_to_monitor == 100
    error_message = "The monitor must be on, for all traffic, within the free city-networks."
  }

  assert {
    condition     = aws_internetmonitor_monitor.this["a"].health_events_config[0].availability_score_threshold == 95 && aws_internetmonitor_monitor.this["a"].health_events_config[0].performance_score_threshold == 95
    error_message = "Thresholds must always be sent."
  }

  assert {
    condition     = length(aws_internetmonitor_monitor.this["a"].internet_measurements_log_delivery) == 0 && output.internet_monitor_names["a"] == "shop-dev-net-a" && output.internet_monitor_arns["a"] == "arn:aws:internetmonitor:eu-west-1:111122223333:monitor/x"
    error_message = "No S3 delivery by default."
  }

  assert {
    condition = jsonencode(output.internet_monitor_log_group_names) == jsonencode({
      "a/byCity"        = "/aws/internet-monitor/shop-dev-net-a/byCity"
      "a/byCountry"     = "/aws/internet-monitor/shop-dev-net-a/byCountry"
      "a/byMetro"       = "/aws/internet-monitor/shop-dev-net-a/byMetro"
      "a/bySubdivision" = "/aws/internet-monitor/shop-dev-net-a/bySubdivision"
    })
    error_message = "The module must own the four log groups that AWS writes to."
  }

  assert {
    condition     = var.internet_monitor_logs.retention_in_days == 3 && alltrue([for group in values(module.internet_monitor_log_group) : group.kms_key_arn == "arn:aws:kms:eu-west-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"])
    error_message = "The log groups must keep 3 days and use your key."
  }

  assert {
    condition     = length(aws_networkmonitor_monitor.this) == 0 && length(aws_networkflowmonitor_scope.this) == 0 && length(aws_networkflowmonitor_monitor.this) == 0
    error_message = "Internet monitors must not turn on the other parts."
  }
}

run "internet_all_settings" {
  command = plan

  variables {
    internet_monitors = {
      a = {
        resource_arns           = ["arn:aws:ec2:eu-west-1:111122223333:vpc/vpc-0a1", "arn:aws:cloudfront::111122223333:distribution/E1ABC"]
        enabled                 = false
        traffic_percentage      = 50
        max_city_networks       = 500000
        health_event_thresholds = { availability = 99.5, performance = 90 }
        s3_delivery             = { bucket_name = "my-bucket", prefix = "im" }
      }
      b = { resource_arns = ["arn:aws:elasticloadbalancing:eu-west-1:111122223333:loadbalancer/net/x/0123abcd"] }
      c = { resource_arns = ["arn:aws:workspaces:eu-west-1:111122223333:directory/d-0123abcd"] }
    }
    tags = { Team = "x", Name = "mine", ManagedBy = "me" }
  }

  assert {
    condition     = aws_internetmonitor_monitor.this["a"].status == "INACTIVE" && aws_internetmonitor_monitor.this["a"].traffic_percentage_to_monitor == 50 && aws_internetmonitor_monitor.this["a"].max_city_networks_to_monitor == 500000 && length(aws_internetmonitor_monitor.this["a"].resources) == 2 && length(aws_internetmonitor_monitor.this) == 3
    error_message = "Settings must reach the monitor."
  }

  assert {
    condition     = aws_internetmonitor_monitor.this["a"].health_events_config[0].availability_score_threshold == 99.5 && aws_internetmonitor_monitor.this["a"].health_events_config[0].performance_score_threshold == 90
    error_message = "Thresholds must reach the monitor."
  }

  assert {
    condition     = aws_internetmonitor_monitor.this["a"].internet_measurements_log_delivery[0].s3_config[0].bucket_name == "my-bucket" && aws_internetmonitor_monitor.this["a"].internet_measurements_log_delivery[0].s3_config[0].bucket_prefix == "im" && aws_internetmonitor_monitor.this["a"].internet_measurements_log_delivery[0].s3_config[0].log_delivery_status == "ENABLED"
    error_message = "S3 delivery must be on."
  }

  assert {
    condition     = aws_internetmonitor_monitor.this["a"].tags == tomap({ Application = "shop", Environment = "dev", Name = "shop-dev-net-a", ManagedBy = "Terraform", Team = "x" })
    error_message = "Governance tags must win."
  }
}

run "s3_delivery_off" {
  command = plan

  variables {
    internet_monitors = {
      a = {
        resource_arns = ["arn:aws:ec2:eu-west-1:111122223333:vpc/vpc-0a1"]
        s3_delivery   = { bucket_name = "my-bucket", enabled = false }
      }
    }
  }

  assert {
    condition     = aws_internetmonitor_monitor.this["a"].internet_measurements_log_delivery[0].s3_config[0].log_delivery_status == "DISABLED"
    error_message = "enabled = false must send DISABLED."
  }
}

run "s3_delivery_null_enabled" {
  command = plan

  variables {
    internet_monitors = {
      a = {
        resource_arns = ["arn:aws:ec2:eu-west-1:111122223333:vpc/vpc-0a1"]
        s3_delivery   = { bucket_name = "my-bucket", enabled = null }
      }
    }
  }

  assert {
    condition     = aws_internetmonitor_monitor.this["a"].internet_measurements_log_delivery[0].s3_config[0].log_delivery_status == "ENABLED"
    error_message = "enabled = null must send ENABLED."
  }
}

run "internet_monitors_bad_key" {
  command = plan

  variables {
    internet_monitors = { "A b" = { resource_arns = ["arn:aws:ec2:eu-west-1:111122223333:vpc/vpc-0a1"] } }
  }

  expect_failures = [var.internet_monitors]
}

run "internet_monitors_long_key" {
  command = plan

  variables {
    internet_monitors = { aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa = { resource_arns = ["arn:aws:ec2:eu-west-1:111122223333:vpc/vpc-0a1"] } }
  }

  expect_failures = [var.internet_monitors]
}

run "internet_monitors_null_entry" {
  command = plan

  variables {
    internet_monitors = { a = null }
  }

  expect_failures = [var.internet_monitors]
}

run "internet_monitors_no_resource" {
  command = plan

  variables {
    internet_monitors = { a = { resource_arns = [] } }
  }

  expect_failures = [var.internet_monitors]
}

run "internet_monitors_too_many_resources" {
  command = plan

  variables {
    internet_monitors = { a = { resource_arns = [for i in range(51) : "arn:aws:ec2:eu-west-1:111122223333:vpc/vpc-0${i}"] } }
  }

  expect_failures = [var.internet_monitors]
}

run "internet_monitors_null_resources" {
  command = plan

  variables {
    internet_monitors = { a = { resource_arns = null } }
  }

  expect_failures = [var.internet_monitors]
}

run "internet_monitors_subnet" {
  command = plan

  variables {
    internet_monitors = { a = { resource_arns = ["arn:aws:ec2:eu-west-1:111122223333:subnet/subnet-0a1"] } }
  }

  expect_failures = [var.internet_monitors]
}

run "internet_monitors_alb" {
  command = plan

  variables {
    internet_monitors = { a = { resource_arns = ["arn:aws:elasticloadbalancing:eu-west-1:111122223333:loadbalancer/app/x/0123abcd"] } }
  }

  expect_failures = [var.internet_monitors]
}

run "internet_monitors_null_arn" {
  command = plan

  variables {
    internet_monitors = { a = { resource_arns = [null] } }
  }

  expect_failures = [var.internet_monitors]
}

run "internet_monitors_vpc_and_nlb" {
  command = plan

  variables {
    internet_monitors = { a = { resource_arns = ["arn:aws:ec2:eu-west-1:111122223333:vpc/vpc-0a1", "arn:aws:elasticloadbalancing:eu-west-1:111122223333:loadbalancer/net/x/0123abcd"] } }
  }

  expect_failures = [var.internet_monitors]
}

run "internet_monitors_vpc_and_workspaces" {
  command = plan

  variables {
    internet_monitors = { a = { resource_arns = ["arn:aws:ec2:eu-west-1:111122223333:vpc/vpc-0a1", "arn:aws:workspaces:eu-west-1:111122223333:directory/d-0123abcd"] } }
  }

  expect_failures = [var.internet_monitors]
}

run "internet_monitors_percentage_zero" {
  command = plan

  variables {
    internet_monitors = { a = { resource_arns = ["arn:aws:ec2:eu-west-1:111122223333:vpc/vpc-0a1"], traffic_percentage = 0 } }
  }

  expect_failures = [var.internet_monitors]
}

run "internet_monitors_percentage_high" {
  command = plan

  variables {
    internet_monitors = { a = { resource_arns = ["arn:aws:ec2:eu-west-1:111122223333:vpc/vpc-0a1"], traffic_percentage = 101 } }
  }

  expect_failures = [var.internet_monitors]
}

run "internet_monitors_percentage_fraction" {
  command = plan

  variables {
    internet_monitors = { a = { resource_arns = ["arn:aws:ec2:eu-west-1:111122223333:vpc/vpc-0a1"], traffic_percentage = 1.5 } }
  }

  expect_failures = [var.internet_monitors]
}

run "internet_monitors_city_networks_zero" {
  command = plan

  variables {
    internet_monitors = { a = { resource_arns = ["arn:aws:ec2:eu-west-1:111122223333:vpc/vpc-0a1"], max_city_networks = 0 } }
  }

  expect_failures = [var.internet_monitors]
}

run "internet_monitors_city_networks_high" {
  command = plan

  variables {
    internet_monitors = { a = { resource_arns = ["arn:aws:ec2:eu-west-1:111122223333:vpc/vpc-0a1"], max_city_networks = 500001 } }
  }

  expect_failures = [var.internet_monitors]
}

run "internet_monitors_city_networks_fraction" {
  command = plan

  variables {
    internet_monitors = { a = { resource_arns = ["arn:aws:ec2:eu-west-1:111122223333:vpc/vpc-0a1"], max_city_networks = 1.5 } }
  }

  expect_failures = [var.internet_monitors]
}

run "internet_monitors_threshold_zero" {
  command = plan

  variables {
    internet_monitors = { a = { resource_arns = ["arn:aws:ec2:eu-west-1:111122223333:vpc/vpc-0a1"], health_event_thresholds = { availability = 0 } } }
  }

  expect_failures = [var.internet_monitors]
}

run "internet_monitors_threshold_high" {
  command = plan

  variables {
    internet_monitors = { a = { resource_arns = ["arn:aws:ec2:eu-west-1:111122223333:vpc/vpc-0a1"], health_event_thresholds = { performance = 101 } } }
  }

  expect_failures = [var.internet_monitors]
}

run "internet_monitors_bucket_arn" {
  command = plan

  variables {
    internet_monitors = { a = { resource_arns = ["arn:aws:ec2:eu-west-1:111122223333:vpc/vpc-0a1"], s3_delivery = { bucket_name = "arn:aws:s3:::b" } } }
  }

  expect_failures = [var.internet_monitors]
}

run "internet_monitors_bucket_short" {
  command = plan

  variables {
    internet_monitors = { a = { resource_arns = ["arn:aws:ec2:eu-west-1:111122223333:vpc/vpc-0a1"], s3_delivery = { bucket_name = "ab" } } }
  }

  expect_failures = [var.internet_monitors]
}

run "internet_monitors_bucket_null" {
  command = plan

  variables {
    internet_monitors = { a = { resource_arns = ["arn:aws:ec2:eu-west-1:111122223333:vpc/vpc-0a1"], s3_delivery = { bucket_name = null } } }
  }

  expect_failures = [var.internet_monitors]
}

run "internet_monitors_bucket_empty_prefix" {
  command = plan

  variables {
    internet_monitors = { a = { resource_arns = ["arn:aws:ec2:eu-west-1:111122223333:vpc/vpc-0a1"], s3_delivery = { bucket_name = "my-bucket", prefix = "" } } }
  }

  expect_failures = [var.internet_monitors]
}

run "probe_defaults" {
  command = apply

  variables {
    probe_monitors = { dc = { probes = { a = { source_subnet_arn = "arn:aws:ec2:eu-west-1:111122223333:subnet/subnet-0a1", destination = "10.9.0.1" } } } }
  }

  assert {
    condition     = aws_networkmonitor_monitor.this["dc"].monitor_name == "shop-dev-net-dc" && aws_networkmonitor_monitor.this["dc"].aggregation_period == 60
    error_message = "A result every minute by default."
  }

  assert {
    condition     = aws_networkmonitor_probe.this["dc/a"].monitor_name == "shop-dev-net-dc" && aws_networkmonitor_probe.this["dc/a"].source_arn == "arn:aws:ec2:eu-west-1:111122223333:subnet/subnet-0a1" && aws_networkmonitor_probe.this["dc/a"].destination == "10.9.0.1" && aws_networkmonitor_probe.this["dc/a"].protocol == "ICMP" && aws_networkmonitor_probe.this["dc/a"].destination_port == null && aws_networkmonitor_probe.this["dc/a"].packet_size == 56
    error_message = "A probe without a port must ping."
  }

  assert {
    condition     = output.probe_ids == tomap({ "dc/a" = "probe-1" }) && output.probe_monitor_names["dc"] == "shop-dev-net-dc" && output.probe_monitor_arns["dc"] == "arn:aws:networkmonitor:eu-west-1:111122223333:monitor/x"
    error_message = "Probe IDs must be listed by monitor and label."
  }

  assert {
    condition     = length(aws_internetmonitor_monitor.this) == 0 && length(aws_networkflowmonitor_scope.this) == 0 && length(aws_networkflowmonitor_monitor.this) == 0
    error_message = "Probe monitors must not turn on the other parts."
  }
}

run "probe_monitors_all_settings" {
  command = plan

  variables {
    probe_monitors = {
      dc = {
        aggregation_period = 30
        probes = {
          a = { source_subnet_arn = "arn:aws:ec2:eu-west-1:111122223333:subnet/subnet-0a1", destination = "10.9.0.1", tcp_port = 443, packet_size = 8500 }
          b = { source_subnet_arn = "arn:aws:ec2:eu-west-1:111122223333:subnet/subnet-0a1", destination = "10.9.0.2" }
        }
      }
      six = { probes = { a = { source_subnet_arn = "arn:aws:ec2:eu-west-1:111122223333:subnet/subnet-0a1", destination = "2001:db8::1" } } }
    }
    tags = { Team = "x", Name = "mine", ManagedBy = "me" }
  }

  assert {
    condition     = aws_networkmonitor_monitor.this["dc"].aggregation_period == 30 && aws_networkmonitor_probe.this["dc/a"].protocol == "TCP" && aws_networkmonitor_probe.this["dc/a"].destination_port == 443 && aws_networkmonitor_probe.this["dc/a"].packet_size == 8500 && aws_networkmonitor_probe.this["dc/b"].protocol == "ICMP"
    error_message = "A port must mean TCP."
  }

  assert {
    condition     = length(aws_networkmonitor_probe.this) == 3 && aws_networkmonitor_probe.this["six/a"].destination == "2001:db8::1" && aws_networkmonitor_probe.this["six/a"].monitor_name == "shop-dev-net-six"
    error_message = "The same label in two monitors must make two probes, and IPv6 works in its own monitor."
  }

  assert {
    condition     = aws_networkmonitor_monitor.this["dc"].tags == tomap({ Application = "shop", Environment = "dev", Name = "shop-dev-net-dc", ManagedBy = "Terraform", Team = "x" }) && aws_networkmonitor_probe.this["dc/a"].tags == tomap({ Application = "shop", Environment = "dev", Name = "shop-dev-net-dc-a", ManagedBy = "Terraform", Team = "x" })
    error_message = "Governance tags must win, and each probe has its own Name."
  }
}

run "probe_monitors_bad_key" {
  command = plan

  variables {
    probe_monitors = { "A b" = { probes = { a = { source_subnet_arn = "arn:aws:ec2:eu-west-1:111122223333:subnet/subnet-0a1", destination = "10.9.0.1" } } } }
  }

  expect_failures = [var.probe_monitors]
}

run "probe_monitors_long_key" {
  command = plan

  variables {
    probe_monitors = { aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa = { probes = { a = { source_subnet_arn = "arn:aws:ec2:eu-west-1:111122223333:subnet/subnet-0a1", destination = "10.9.0.1" } } } }
  }

  expect_failures = [var.probe_monitors]
}

run "probe_monitors_null_entry" {
  command = plan

  variables {
    probe_monitors = { a = null }
  }

  expect_failures = [var.probe_monitors]
}

run "probe_monitors_period" {
  command = plan

  variables {
    probe_monitors = { dc = { probes = { a = { source_subnet_arn = "arn:aws:ec2:eu-west-1:111122223333:subnet/subnet-0a1", destination = "10.9.0.1" } }, aggregation_period = 45 } }
  }

  expect_failures = [var.probe_monitors]
}

run "probe_monitors_no_probes" {
  command = plan

  variables {
    probe_monitors = { dc = { probes = {} } }
  }

  expect_failures = [var.probe_monitors]
}

run "probe_monitors_null_probes" {
  command = plan

  variables {
    probe_monitors = { dc = { probes = null } }
  }

  expect_failures = [var.probe_monitors]
}

run "probe_monitors_null_probe" {
  command = plan

  variables {
    probe_monitors = { dc = { probes = { a = null } } }
  }

  expect_failures = [var.probe_monitors]
}

run "probe_monitors_bad_probe_label" {
  command = plan

  variables {
    probe_monitors = { dc = { probes = { "A b" = { source_subnet_arn = "arn:aws:ec2:eu-west-1:111122223333:subnet/subnet-0a1", destination = "10.9.0.1" } } } }
  }

  expect_failures = [var.probe_monitors]
}

run "probe_monitors_long_probe_label" {
  command = plan

  variables {
    probe_monitors = { dc = { probes = { aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa = { source_subnet_arn = "arn:aws:ec2:eu-west-1:111122223333:subnet/subnet-0a1", destination = "10.9.0.1" } } } }
  }

  expect_failures = [var.probe_monitors]
}

run "probe_monitors_subnet_id" {
  command = plan

  variables {
    probe_monitors = { dc = { probes = { a = { source_subnet_arn = "subnet-0a1", destination = "10.9.0.1" } } } }
  }

  expect_failures = [var.probe_monitors]
}

run "probe_monitors_name_as_destination" {
  command = plan

  variables {
    probe_monitors = { dc = { probes = { a = { source_subnet_arn = "arn:aws:ec2:eu-west-1:111122223333:subnet/subnet-0a1", destination = "db.example.com" } } } }
  }

  expect_failures = [var.probe_monitors]
}

run "probe_monitors_range" {
  command = plan

  variables {
    probe_monitors = { dc = { probes = { a = { source_subnet_arn = "arn:aws:ec2:eu-west-1:111122223333:subnet/subnet-0a1", destination = "10.9.0.0/24" } } } }
  }

  expect_failures = [var.probe_monitors]
}

run "probe_monitors_null_destination" {
  command = plan

  variables {
    probe_monitors = { dc = { probes = { a = { source_subnet_arn = "arn:aws:ec2:eu-west-1:111122223333:subnet/subnet-0a1", destination = null } } } }
  }

  expect_failures = [var.probe_monitors]
}

run "probe_monitors_link_local" {
  command = plan

  variables {
    probe_monitors = { dc = { probes = { a = { source_subnet_arn = "arn:aws:ec2:eu-west-1:111122223333:subnet/subnet-0a1", destination = "169.254.169.254" } } } }
  }

  expect_failures = [var.probe_monitors]
}

run "probe_monitors_aws_address" {
  command = plan

  variables {
    probe_monitors = { dc = { probes = { a = { source_subnet_arn = "arn:aws:ec2:eu-west-1:111122223333:subnet/subnet-0a1", destination = "10.0.0.2" } } } }
  }

  expect_failures = [var.probe_monitors]
}

run "probe_monitors_port_zero" {
  command = plan

  variables {
    probe_monitors = { dc = { probes = { a = { source_subnet_arn = "arn:aws:ec2:eu-west-1:111122223333:subnet/subnet-0a1", destination = "10.9.0.1", tcp_port = 0 } } } }
  }

  expect_failures = [var.probe_monitors]
}

run "probe_monitors_port_high" {
  command = plan

  variables {
    probe_monitors = { dc = { probes = { a = { source_subnet_arn = "arn:aws:ec2:eu-west-1:111122223333:subnet/subnet-0a1", destination = "10.9.0.1", tcp_port = 65536 } } } }
  }

  expect_failures = [var.probe_monitors]
}

run "probe_monitors_port_fraction" {
  command = plan

  variables {
    probe_monitors = { dc = { probes = { a = { source_subnet_arn = "arn:aws:ec2:eu-west-1:111122223333:subnet/subnet-0a1", destination = "10.9.0.1", tcp_port = 1.5 } } } }
  }

  expect_failures = [var.probe_monitors]
}

run "probe_monitors_packet_small" {
  command = plan

  variables {
    probe_monitors = { dc = { probes = { a = { source_subnet_arn = "arn:aws:ec2:eu-west-1:111122223333:subnet/subnet-0a1", destination = "10.9.0.1", packet_size = 55 } } } }
  }

  expect_failures = [var.probe_monitors]
}

run "probe_monitors_packet_big" {
  command = plan

  variables {
    probe_monitors = { dc = { probes = { a = { source_subnet_arn = "arn:aws:ec2:eu-west-1:111122223333:subnet/subnet-0a1", destination = "10.9.0.1", packet_size = 8501 } } } }
  }

  expect_failures = [var.probe_monitors]
}

run "probe_monitors_packet_fraction" {
  command = plan

  variables {
    probe_monitors = { dc = { probes = { a = { source_subnet_arn = "arn:aws:ec2:eu-west-1:111122223333:subnet/subnet-0a1", destination = "10.9.0.1", packet_size = 60.5 } } } }
  }

  expect_failures = [var.probe_monitors]
}

run "probe_monitors_both_ip_versions" {
  command = plan

  variables {
    probe_monitors = { dc = { probes = { a = { source_subnet_arn = "arn:aws:ec2:eu-west-1:111122223333:subnet/subnet-0a1", destination = "10.9.0.1" }, b = { source_subnet_arn = "arn:aws:ec2:eu-west-1:111122223333:subnet/subnet-0a1", destination = "2001:db8::1" } } } }
  }

  expect_failures = [var.probe_monitors]
}

run "scope_alone" {
  command = apply

  variables {
    flow_scope = {}
  }

  assert {
    condition     = length(aws_networkflowmonitor_scope.this[0].target) == 1 && length([for item in aws_networkflowmonitor_scope.this[0].target : item if item.region == "eu-west-1" && item.target_identifier[0].target_type == "ACCOUNT" && item.target_identifier[0].target_id[0].account_id == "111122223333"]) == 1 && length(aws_networkflowmonitor_monitor.this) == 0
    error_message = "The scope must cover this account in this Region."
  }

  assert {
    condition     = output.flow_scope_arn == "arn:aws:networkflowmonitor:eu-west-1:111122223333:scope/0a1b"
    error_message = "The scope must be in the outputs."
  }
}

run "scope_for_monitors" {
  command = apply

  variables {
    flow_monitors = { a = { local = ["arn:aws:ec2:eu-west-1:111122223333:vpc/vpc-0a1"], remote = null } }
  }

  assert {
    condition     = length(aws_networkflowmonitor_scope.this) == 1 && aws_networkflowmonitor_monitor.this["a"].scope_arn == "arn:aws:networkflowmonitor:eu-west-1:111122223333:scope/0a1b"
    error_message = "Flow monitors without a scope must create one and use it."
  }

  assert {
    condition     = length(aws_internetmonitor_monitor.this) == 0 && length(aws_networkmonitor_monitor.this) == 0
    error_message = "Flow monitors must not turn on the other parts."
  }
}

run "several_accounts" {
  command = plan

  variables {
    flow_scope = { targets = [{ account_id = "111122223333" }, { account_id = "444455556666", region = "us-east-1" }] }
    tags       = { Team = "x", Name = "mine", ManagedBy = "me" }
  }

  assert {
    condition     = length(aws_networkflowmonitor_scope.this[0].target) == 2 && length([for item in aws_networkflowmonitor_scope.this[0].target : item if item.region == "eu-west-1" && item.target_identifier[0].target_type == "ACCOUNT" && item.target_identifier[0].target_id[0].account_id == "111122223333"]) == 1 && length([for item in aws_networkflowmonitor_scope.this[0].target : item if item.region == "us-east-1" && item.target_identifier[0].target_type == "ACCOUNT" && item.target_identifier[0].target_id[0].account_id == "444455556666"]) == 1
    error_message = "Each target must have its account and Region."
  }

  assert {
    condition     = aws_networkflowmonitor_scope.this[0].tags == tomap({ Application = "shop", Environment = "dev", Name = "shop-dev-net", ManagedBy = "Terraform", Team = "x" })
    error_message = "Governance tags must win."
  }
}

run "flow_scope_at_limit" {
  command = plan

  variables {
    flow_scope = { targets = [for i in range(1000) : { account_id = format("%012d", i % 100), region = "us-north-${floor(i / 100)}" }] }
  }

  assert {
    condition     = length(aws_networkflowmonitor_scope.this[0].target) == 1000
    error_message = "AWS allows 1,000 pairs of 100 accounts and their Regions."
  }
}

run "flow_scope_too_many_pairs" {
  command = plan

  variables {
    flow_scope = { targets = [for i in range(1001) : { account_id = format("%012d", i % 100), region = "${i < 1000 ? "us" : "eu"}-north-${floor(i / 100) % 10}" }] }
  }

  expect_failures = [var.flow_scope]
}

run "null_targets" {
  command = plan

  variables {
    flow_scope = { targets = null }
  }

  assert {
    condition     = length(aws_networkflowmonitor_scope.this[0].target) == 1
    error_message = "null targets must mean this account."
  }
}

run "existing_scope" {
  command = apply

  variables {
    flow_scope = { existing = { arn = "arn:aws:networkflowmonitor:eu-west-1:111122223333:scope/0a1b" } }
    flow_monitors = {
      all  = { local = ["arn:aws:ec2:eu-west-1:111122223333:vpc/vpc-0a1", "arn:aws:ec2:eu-west-1:111122223333:subnet/subnet-0a1", "arn:aws:eks:eu-west-1:111122223333:cluster/main", "eu-west-1a", "eu-west-1"], remote = ["arn:aws:ec2:eu-west-1:111122223333:vpc/vpc-0a1", "arn:aws:ec2:eu-west-1:111122223333:subnet/subnet-0a1", "eu-west-1-lon-1a", "eu-west-1", "S3", "DynamoDB"] }
      far  = { local = ["arn:aws:ec2:eu-west-1:111122223333:vpc/vpc-0a1"], remote = ["us-east-1"] }
      open = { local = ["arn:aws:ec2:eu-west-1:111122223333:vpc/vpc-0a1"] }
    }
    tags = { Team = "x", Name = "mine", ManagedBy = "me" }
  }

  assert {
    condition     = length(aws_networkflowmonitor_scope.this) == 0 && output.flow_scope_arn == "arn:aws:networkflowmonitor:eu-west-1:111122223333:scope/0a1b" && aws_networkflowmonitor_monitor.this["all"].scope_arn == "arn:aws:networkflowmonitor:eu-west-1:111122223333:scope/0a1b"
    error_message = "A given scope must be used, not created."
  }

  assert {
    condition     = length([for item in aws_networkflowmonitor_monitor.this["all"].local_resource : item if item.identifier == "arn:aws:ec2:eu-west-1:111122223333:vpc/vpc-0a1" && item.type == "AWS::EC2::VPC"]) == 1 && length([for item in aws_networkflowmonitor_monitor.this["all"].local_resource : item if item.identifier == "arn:aws:ec2:eu-west-1:111122223333:subnet/subnet-0a1" && item.type == "AWS::EC2::Subnet"]) == 1 && length([for item in aws_networkflowmonitor_monitor.this["all"].local_resource : item if item.identifier == "arn:aws:eks:eu-west-1:111122223333:cluster/main" && item.type == "AWS::EKS::Cluster"]) == 1 && length([for item in aws_networkflowmonitor_monitor.this["all"].local_resource : item if item.identifier == "eu-west-1a" && item.type == "AWS::AvailabilityZone"]) == 1 && length([for item in aws_networkflowmonitor_monitor.this["all"].local_resource : item if item.identifier == "eu-west-1" && item.type == "AWS::Region"]) == 1
    error_message = "Local types must follow from the values."
  }

  assert {
    condition     = length([for item in aws_networkflowmonitor_monitor.this["all"].remote_resource : item if item.identifier == "arn:aws:ec2:eu-west-1:111122223333:vpc/vpc-0a1" && item.type == "AWS::EC2::VPC"]) == 1 && length([for item in aws_networkflowmonitor_monitor.this["all"].remote_resource : item if item.identifier == "arn:aws:ec2:eu-west-1:111122223333:subnet/subnet-0a1" && item.type == "AWS::EC2::Subnet"]) == 1 && length([for item in aws_networkflowmonitor_monitor.this["all"].remote_resource : item if item.identifier == "eu-west-1-lon-1a" && item.type == "AWS::AvailabilityZone"]) == 1 && length([for item in aws_networkflowmonitor_monitor.this["all"].remote_resource : item if item.identifier == "eu-west-1" && item.type == "AWS::Region"]) == 1 && length([for item in aws_networkflowmonitor_monitor.this["all"].remote_resource : item if item.identifier == "S3" && item.type == "AWS::AWSService"]) == 1 && length([for item in aws_networkflowmonitor_monitor.this["all"].remote_resource : item if item.identifier == "DynamoDB" && item.type == "AWS::AWSService"]) == 1 && length([for item in aws_networkflowmonitor_monitor.this["far"].remote_resource : item if item.identifier == "us-east-1" && item.type == "AWS::Region"]) == 1
    error_message = "Remote types must follow from the values."
  }

  assert {
    condition     = length(aws_networkflowmonitor_monitor.this["open"].remote_resource) == 0 && aws_networkflowmonitor_monitor.this["far"].monitor_name == "shop-dev-net-far" && output.flow_monitor_names["far"] == "shop-dev-net-far" && output.flow_monitor_arns["far"] == "arn:aws:networkflowmonitor:eu-west-1:111122223333:monitor/x"
    error_message = "Names must end in the label."
  }

  assert {
    condition     = aws_networkflowmonitor_monitor.this["far"].tags == tomap({ Application = "shop", Environment = "dev", Name = "shop-dev-net-far", ManagedBy = "Terraform", Team = "x" })
    error_message = "Governance tags must win."
  }
}

run "name_longest" {
  command = plan

  variables {
    name           = join("", [for i in range(140) : "a"])
    flow_scope     = {}
    probe_monitors = { aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa = { probes = { bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb = { source_subnet_arn = "arn:aws:ec2:eu-west-1:111122223333:subnet/subnet-0a1", destination = "10.9.0.1" } } } }
  }

  assert {
    condition     = length(aws_networkflowmonitor_scope.this[0].tags["Name"]) == 149 && length(aws_networkmonitor_monitor.this["aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"].monitor_name) == 200 && length(aws_networkmonitor_probe.this["aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa/bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"].tags["Name"]) == 251
    error_message = "The longest name and labels must fit."
  }
}

run "application_empty" {
  command = plan

  variables {
    application = ""
  }

  expect_failures = [var.application]
}

run "application_bad_character" {
  command = plan

  variables {
    application = "a.b"
  }

  expect_failures = [var.application]
}

run "environment_unknown" {
  command = plan

  variables {
    environment = "production"
  }

  expect_failures = [var.environment]
}

run "name_empty" {
  command = plan

  variables {
    name = ""
  }

  expect_failures = [var.name]
}

run "name_bad_character" {
  command = plan

  variables {
    name = "a.b"
  }

  expect_failures = [var.name]
}

run "name_too_long" {
  command = plan

  variables {
    name = join("", [for i in range(141) : "a"])
  }

  expect_failures = [var.name]
}

run "tags_too_many" {
  command = plan

  variables {
    tags = { for i in range(47) : "k${i}" => "v" }
  }

  expect_failures = [var.tags]
}

run "tags_bad_key" {
  command = plan

  variables {
    tags = { "a*b" = "v" }
  }

  expect_failures = [var.tags]
}

run "tags_long_value" {
  command = plan

  variables {
    tags = { a = join("", [for i in range(257) : "a"]) }
  }

  expect_failures = [var.tags]
}

run "tags_null_value" {
  command = plan

  variables {
    tags = { a = null }
  }

  expect_failures = [var.tags]
}

run "tags_aws_prefix" {
  command = plan

  variables {
    tags = { "AWS:x" = "v" }
  }

  expect_failures = [var.tags]
}

run "flow_scope_wrong_service" {
  command = plan

  variables {
    flow_scope = { existing = { arn = "arn:aws:ec2:eu-west-1:111122223333:vpc/vpc-0a1" } }
  }

  expect_failures = [var.flow_scope]
}

run "flow_scope_targets_with_arn" {
  command = plan

  variables {
    flow_scope = { existing = { arn = "arn:aws:networkflowmonitor:eu-west-1:111122223333:scope/0a1b" }, targets = [{ account_id = "111122223333" }] }
  }

  expect_failures = [var.flow_scope]
}

run "flow_scope_too_many" {
  command = plan

  variables {
    flow_scope = { targets = [for i in range(101) : { account_id = format("%012d", i) }] }
  }

  expect_failures = [var.flow_scope]
}

run "flow_scope_short_account" {
  command = plan

  variables {
    flow_scope = { targets = [{ account_id = "123" }] }
  }

  expect_failures = [var.flow_scope]
}

run "flow_scope_null_account" {
  command = plan

  variables {
    flow_scope = { targets = [{ account_id = null }] }
  }

  expect_failures = [var.flow_scope]
}

run "flow_scope_zone" {
  command = plan

  variables {
    flow_scope = { targets = [{ account_id = "111122223333", region = "eu-west-1a" }] }
  }

  expect_failures = [var.flow_scope]
}

run "flow_monitors_bad_key" {
  command = plan

  variables {
    flow_monitors = { "A" = { local = ["arn:aws:ec2:eu-west-1:111122223333:vpc/vpc-0a1"] } }
  }

  expect_failures = [var.flow_monitors]
}

run "flow_monitors_long_key" {
  command = plan

  variables {
    flow_monitors = { aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa = { local = ["arn:aws:ec2:eu-west-1:111122223333:vpc/vpc-0a1"] } }
  }

  expect_failures = [var.flow_monitors]
}

run "flow_monitors_no_local" {
  command = plan

  variables {
    flow_monitors = { a = { local = [], remote = [] } }
  }

  expect_failures = [var.flow_monitors]
}

run "flow_monitors_many_local" {
  command = plan

  variables {
    flow_monitors = { a = { local = [for i in range(26) : "arn:aws:ec2:eu-west-1:111122223333:vpc/vpc-0${i}"], remote = [] } }
  }

  expect_failures = [var.flow_monitors]
}

run "flow_monitors_many_remote" {
  command = plan

  variables {
    flow_monitors = { a = { local = ["arn:aws:ec2:eu-west-1:111122223333:vpc/vpc-0a1"], remote = [for i in range(26) : "arn:aws:ec2:eu-west-1:111122223333:vpc/vpc-0${i}"] } }
  }

  expect_failures = [var.flow_monitors]
}

run "flow_monitors_service_as_local" {
  command = plan

  variables {
    flow_monitors = { a = { local = ["S3"], remote = [] } }
  }

  expect_failures = [var.flow_monitors]
}

run "flow_monitors_id_as_local" {
  command = plan

  variables {
    flow_monitors = { a = { local = ["vpc-0a1"], remote = [] } }
  }

  expect_failures = [var.flow_monitors]
}

run "flow_monitors_null_local" {
  command = plan

  variables {
    flow_monitors = { a = { local = [null], remote = [] } }
  }

  expect_failures = [var.flow_monitors]
}

run "flow_monitors_null_local_set" {
  command = plan

  variables {
    flow_monitors = { a = { local = null, remote = [] } }
  }

  expect_failures = [var.flow_monitors]
}

run "flow_monitors_cluster_as_remote" {
  command = plan

  variables {
    flow_monitors = { a = { local = ["arn:aws:ec2:eu-west-1:111122223333:vpc/vpc-0a1"], remote = ["arn:aws:eks:eu-west-1:111122223333:cluster/main"] } }
  }

  expect_failures = [var.flow_monitors]
}

run "flow_monitors_unknown_service" {
  command = plan

  variables {
    flow_monitors = { a = { local = ["arn:aws:ec2:eu-west-1:111122223333:vpc/vpc-0a1"], remote = ["SQS"] } }
  }

  expect_failures = [var.flow_monitors]
}

run "flow_monitors_two_local_regions" {
  command = plan

  variables {
    flow_monitors = { a = { local = ["arn:aws:ec2:eu-west-1:111122223333:vpc/vpc-0a1", "arn:aws:ec2:eu-west-2:111122223333:vpc/vpc-0a1"], remote = [] } }
  }

  expect_failures = [var.flow_monitors]
}

run "flow_monitors_vpc_in_other_region" {
  command = plan

  variables {
    flow_monitors = { a = { local = ["arn:aws:ec2:eu-west-1:111122223333:vpc/vpc-0a1"], remote = ["arn:aws:ec2:eu-west-2:111122223333:vpc/vpc-0a1"] } }
  }

  expect_failures = [var.flow_monitors]
}

run "flow_monitors_zone_in_other_region" {
  command = plan

  variables {
    flow_monitors = { a = { local = ["arn:aws:ec2:eu-west-1:111122223333:vpc/vpc-0a1"], remote = ["us-east-1a"] } }
  }

  expect_failures = [var.flow_monitors]
}

run "flow_monitors_other_region_and_service" {
  command = plan

  variables {
    flow_monitors = { a = { local = ["arn:aws:ec2:eu-west-1:111122223333:vpc/vpc-0a1"], remote = ["us-east-1", "S3"] } }
  }

  expect_failures = [var.flow_monitors]
}

run "flow_monitors_null_entry" {
  command = plan

  variables {
    flow_monitors = { a = null }
  }

  expect_failures = [var.flow_monitors]
}

run "alarms_off" {
  command = plan

  variables {
    internet_monitors = { web = { resource_arns = ["arn:aws:ec2:eu-west-1:111122223333:vpc/vpc-0a1"], health_event_thresholds = { availability = 98 } } }
    probe_monitors    = { dc-ipv6 = { probes = { ping = { source_subnet_arn = "arn:aws:ec2:eu-west-1:111122223333:subnet/subnet-0a1", destination = "192.0.2.10" } } } }
    flow_monitors     = { apps = { local = ["eu-west-1"] } }
  }

  assert {
    condition     = length(local.alarms) == 0 && length(output.alarm_arns) == 0
    error_message = "Alarms must be off by default."
  }
}

run "alarms_on" {
  command = apply

  variables {
    internet_monitors = { web = { resource_arns = ["arn:aws:ec2:eu-west-1:111122223333:vpc/vpc-0a1"], health_event_thresholds = { availability = 98 } } }
    probe_monitors    = { dc-ipv6 = { probes = { ping = { source_subnet_arn = "arn:aws:ec2:eu-west-1:111122223333:subnet/subnet-0a1", destination = "192.0.2.10" } } } }
    flow_monitors     = { apps = { local = ["eu-west-1"] } }

    alarms = { create = true, sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts" }
  }

  assert {
    condition     = keys(local.alarms) == ["apps_aws_network", "dc-ipv6_aws_line", "dc-ipv6_packet_loss", "web_availability", "web_performance"]
    error_message = "Every alarm with a default must exist, and none that needs a threshold."
  }

  assert {
    condition     = length(output.alarm_arns) == 5
    error_message = "Outputs must have every alarm."
  }
}

run "alarms_with_thresholds" {
  command = plan

  variables {
    internet_monitors = { web = { resource_arns = ["arn:aws:ec2:eu-west-1:111122223333:vpc/vpc-0a1"], health_event_thresholds = { availability = 98 } } }
    probe_monitors    = { dc-ipv6 = { probes = { ping = { source_subnet_arn = "arn:aws:ec2:eu-west-1:111122223333:subnet/subnet-0a1", destination = "192.0.2.10" } } } }
    flow_monitors     = { apps = { local = ["eu-west-1"] } }

    alarms = { create = true, thresholds = { dc-ipv6_round_trip = 11, apps_timeouts = 12, apps_retransmissions = 13, web_traffic_monitored = 80, web_bytes_in = 14, web_bytes_out = 15 } }
  }

  assert {
    condition     = length(local.alarms) == 11
    error_message = "A threshold must turn on an alarm that needs one."
  }

  assert {
    condition     = local.alarms["dc-ipv6_round_trip"].threshold == 11
    error_message = "The threshold must be used."
  }

  assert {
    condition     = local.alarms["apps_timeouts"].threshold == 12
    error_message = "The threshold must be used."
  }

  assert {
    condition     = local.alarms["apps_retransmissions"].threshold == 13
    error_message = "The threshold must be used."
  }
}

run "alarms_all_disabled" {
  command = plan

  variables {
    internet_monitors = { web = { resource_arns = ["arn:aws:ec2:eu-west-1:111122223333:vpc/vpc-0a1"], health_event_thresholds = { availability = 98 } } }
    probe_monitors    = { dc-ipv6 = { probes = { ping = { source_subnet_arn = "arn:aws:ec2:eu-west-1:111122223333:subnet/subnet-0a1", destination = "192.0.2.10" } } } }
    flow_monitors     = { apps = { local = ["eu-west-1"] } }

    alarms = { create = true, disabled = ["apps_aws_network", "apps_retransmissions", "apps_timeouts", "dc-ipv6_aws_line", "dc-ipv6_packet_loss", "dc-ipv6_round_trip", "web_availability", "web_bytes_in", "web_bytes_out", "web_performance", "web_traffic_monitored"], thresholds = { web_availability = 7 } }
  }

  assert {
    condition     = length(local.alarms) == 0
    error_message = "disabled must win, also over a threshold."
  }
}

run "alarms_one_disabled" {
  command = plan

  variables {
    internet_monitors = { web = { resource_arns = ["arn:aws:ec2:eu-west-1:111122223333:vpc/vpc-0a1"], health_event_thresholds = { availability = 98 } } }
    probe_monitors    = { dc-ipv6 = { probes = { ping = { source_subnet_arn = "arn:aws:ec2:eu-west-1:111122223333:subnet/subnet-0a1", destination = "192.0.2.10" } } } }
    flow_monitors     = { apps = { local = ["eu-west-1"] } }

    alarms = { create = true, disabled = ["dc-ipv6_packet_loss"] }
  }

  assert {
    condition     = !contains(keys(local.alarms), "dc-ipv6_packet_loss") && length(local.alarms) == 4
    error_message = "Only this alarm may go."
  }
}

run "alarms_threshold_changed" {
  command = plan

  variables {
    internet_monitors = { web = { resource_arns = ["arn:aws:ec2:eu-west-1:111122223333:vpc/vpc-0a1"], health_event_thresholds = { availability = 98 } } }
    probe_monitors    = { dc-ipv6 = { probes = { ping = { source_subnet_arn = "arn:aws:ec2:eu-west-1:111122223333:subnet/subnet-0a1", destination = "192.0.2.10" } } } }
    flow_monitors     = { apps = { local = ["eu-west-1"] } }

    alarms = { create = true, thresholds = { dc-ipv6_packet_loss = 42 } }
  }

  assert {
    condition     = local.alarms["dc-ipv6_packet_loss"].threshold == 42 && endswith(local.alarms["dc-ipv6_packet_loss"].description, "Threshold: 42.")
    error_message = "Alarm and description must have the new threshold."
  }
}

run "alarms_bad_topic" {
  command = plan

  variables {
    internet_monitors = { web = { resource_arns = ["arn:aws:ec2:eu-west-1:111122223333:vpc/vpc-0a1"], health_event_thresholds = { availability = 98 } } }
    probe_monitors    = { dc-ipv6 = { probes = { ping = { source_subnet_arn = "arn:aws:ec2:eu-west-1:111122223333:subnet/subnet-0a1", destination = "192.0.2.10" } } } }
    flow_monitors     = { apps = { local = ["eu-west-1"] } }

    alarms = { sns_topic_arn = "alerts" }
  }

  expect_failures = [var.alarms]
}

run "alarms_unknown_disabled" {
  command = plan

  variables {
    internet_monitors = { web = { resource_arns = ["arn:aws:ec2:eu-west-1:111122223333:vpc/vpc-0a1"], health_event_thresholds = { availability = 98 } } }
    probe_monitors    = { dc-ipv6 = { probes = { ping = { source_subnet_arn = "arn:aws:ec2:eu-west-1:111122223333:subnet/subnet-0a1", destination = "192.0.2.10" } } } }
    flow_monitors     = { apps = { local = ["eu-west-1"] } }

    alarms = { disabled = ["nope"] }
  }

  expect_failures = [var.alarms]
}

run "alarms_unknown_threshold" {
  command = plan

  variables {
    internet_monitors = { web = { resource_arns = ["arn:aws:ec2:eu-west-1:111122223333:vpc/vpc-0a1"], health_event_thresholds = { availability = 98 } } }
    probe_monitors    = { dc-ipv6 = { probes = { ping = { source_subnet_arn = "arn:aws:ec2:eu-west-1:111122223333:subnet/subnet-0a1", destination = "192.0.2.10" } } } }
    flow_monitors     = { apps = { local = ["eu-west-1"] } }

    alarms = { thresholds = { nope = 1 } }
  }

  expect_failures = [var.alarms]
}

run "alarms_zero_threshold" {
  command = plan

  variables {
    internet_monitors = { web = { resource_arns = ["arn:aws:ec2:eu-west-1:111122223333:vpc/vpc-0a1"], health_event_thresholds = { availability = 98 } } }
    probe_monitors    = { dc-ipv6 = { probes = { ping = { source_subnet_arn = "arn:aws:ec2:eu-west-1:111122223333:subnet/subnet-0a1", destination = "192.0.2.10" } } } }
    flow_monitors     = { apps = { local = ["eu-west-1"] } }

    alarms = { thresholds = { web_availability = 0 } }
  }

  expect_failures = [var.alarms]
}

run "alarms_values" {
  command = plan

  variables {
    internet_monitors = { web = { resource_arns = ["arn:aws:ec2:eu-west-1:111122223333:vpc/vpc-0a1"], health_event_thresholds = { availability = 98 } } }
    probe_monitors    = { dc-ipv6 = { probes = { ping = { source_subnet_arn = "arn:aws:ec2:eu-west-1:111122223333:subnet/subnet-0a1", destination = "192.0.2.10" } } } }
    flow_monitors     = { apps = { local = ["eu-west-1"] } }

    alarms = { create = true, thresholds = { dc-ipv6_round_trip = 20000, apps_timeouts = 5, apps_retransmissions = 6 } }
  }

  assert {
    condition     = local.alarms["web_availability"].threshold == 98 && local.alarms["web_performance"].threshold == 95 && local.alarms["web_availability"].comparison_operator == "LessThanThreshold" && local.alarms["web_performance"].comparison_operator == "LessThanThreshold"
    error_message = "The thresholds of the health events must be the defaults."
  }

  assert {
    condition     = local.alarms["web_availability"].metric_queries.q1.expression == "SELECT MIN(AvailabilityScore) FROM SCHEMA(\"AWS/InternetMonitor\", MeasurementSource, MonitorName) WHERE MonitorName = 'shop-dev-net-web'" && local.alarms["web_performance"].metric_queries.q1.expression == "SELECT MIN(PerformanceScore) FROM SCHEMA(\"AWS/InternetMonitor\", MeasurementSource, MonitorName) WHERE MonitorName = 'shop-dev-net-web'"
    error_message = "Internet alarms must watch only this monitor."
  }

  assert {
    condition     = local.alarms["dc-ipv6_packet_loss"].metric_queries.q1.expression == "SELECT MAX(PacketLoss) FROM \"AWS/NetworkMonitor\" WHERE Monitor = 'shop-dev-net-dc-ipv6'" && local.alarms["dc-ipv6_round_trip"].metric_queries.q1.expression == "SELECT MAX(RTT) FROM \"AWS/NetworkMonitor\" WHERE Monitor = 'shop-dev-net-dc-ipv6'" && local.alarms["dc-ipv6_aws_line"].metric_queries.q1.expression == "SELECT MAX(HealthIndicator) FROM \"AWS/NetworkMonitor\" WHERE Monitor = 'shop-dev-net-dc-ipv6'"
    error_message = "Probe alarms must watch only this monitor."
  }

  assert {
    condition     = local.alarms["apps_timeouts"].metric_queries.q1.expression == "SELECT SUM(Timeouts) FROM SCHEMA(\"AWS/NetworkFlowMonitor\", MeasurementSource, MonitorName) WHERE MonitorName = 'shop-dev-net-apps'" && local.alarms["apps_retransmissions"].metric_queries.q1.expression == "SELECT SUM(Retransmissions) FROM SCHEMA(\"AWS/NetworkFlowMonitor\", MeasurementSource, MonitorName) WHERE MonitorName = 'shop-dev-net-apps'" && local.alarms["apps_aws_network"].metric_queries.q1.expression == "SELECT MAX(HealthIndicator) FROM SCHEMA(\"AWS/NetworkFlowMonitor\", MeasurementSource, MonitorName) WHERE MonitorName = 'shop-dev-net-apps'"
    error_message = "Flow alarms must watch only this monitor."
  }

  assert {
    condition     = alltrue([for key in ["web_availability", "web_performance", "apps_timeouts", "apps_retransmissions", "apps_aws_network"] : local.alarms[key].metric_queries.q1.period * local.alarms[key].evaluation_periods == 1500])
    error_message = "AWS asks for at least 25 minutes."
  }

  assert {
    condition     = local.alarms["dc-ipv6_packet_loss"].treat_missing_data == "breaching" && alltrue([for key, alarm in local.alarms : alarm.treat_missing_data == "notBreaching" if key != "dc-ipv6_packet_loss"])
    error_message = "Only silent probes are a problem."
  }

  assert {
    condition     = local.alarms["dc-ipv6_packet_loss"].threshold == 5 && local.alarms["dc-ipv6_aws_line"].threshold == 1 && local.alarms["apps_aws_network"].threshold == 1 && alltrue([for key, alarm in local.alarms : alarm.comparison_operator == "GreaterThanOrEqualToThreshold" if !startswith(key, "web")])
    error_message = "The defaults must be as documented."
  }
}

run "alarms_percent_above_100" {
  command = plan

  variables {
    internet_monitors = { web = { resource_arns = ["arn:aws:ec2:eu-west-1:111122223333:vpc/vpc-0a1"], health_event_thresholds = { availability = 98 } } }
    probe_monitors    = { dc-ipv6 = { probes = { ping = { source_subnet_arn = "arn:aws:ec2:eu-west-1:111122223333:subnet/subnet-0a1", destination = "192.0.2.10" } } } }
    flow_monitors     = { apps = { local = ["eu-west-1"] } }

    alarms = { thresholds = { dc-ipv6_packet_loss = 101 } }
  }

  expect_failures = [var.alarms]
}

run "alarms_round_trip_above_100" {
  command = plan

  variables {
    internet_monitors = { web = { resource_arns = ["arn:aws:ec2:eu-west-1:111122223333:vpc/vpc-0a1"], health_event_thresholds = { availability = 98 } } }
    probe_monitors    = { dc-ipv6 = { probes = { ping = { source_subnet_arn = "arn:aws:ec2:eu-west-1:111122223333:subnet/subnet-0a1", destination = "192.0.2.10" } } } }
    flow_monitors     = { apps = { local = ["eu-west-1"] } }

    alarms = { create = true, thresholds = { dc-ipv6_round_trip = 101 } }
  }

  assert {
    condition     = local.alarms["dc-ipv6_round_trip"].threshold == 101
    error_message = "The round trip is not a percentage."
  }
}

run "alarms_internet_traffic" {
  command = plan

  variables {
    internet_monitors = { web = { resource_arns = ["arn:aws:ec2:eu-west-1:111122223333:vpc/vpc-0a1"] } }
    alarms            = { create = true, thresholds = { web_traffic_monitored = 80, web_bytes_in = 14, web_bytes_out = 15 } }
  }

  assert {
    condition     = strcontains(local.alarms["web_traffic_monitored"].metric_queries.q1.expression, "MIN(TrafficMonitoredPercent)") && local.alarms["web_traffic_monitored"].comparison_operator == "LessThanThreshold" && local.alarms["web_traffic_monitored"].evaluation_periods == 3 && strcontains(local.alarms["web_bytes_in"].metric_queries.q1.expression, "SUM(BytesIn)") && strcontains(local.alarms["web_bytes_out"].metric_queries.q1.expression, "SUM(BytesOut)") && alltrue([for key in ["web_traffic_monitored", "web_bytes_in", "web_bytes_out"] : local.alarms[key].metric_queries.q1.period == 3600 && endswith(local.alarms[key].metric_queries.q1.expression, "-web'")])
    error_message = "Each alarm must read its metric of this monitor, each hour."
  }
}

run "alarms_traffic_above_100" {
  command = plan

  variables {
    internet_monitors = { web = { resource_arns = ["arn:aws:ec2:eu-west-1:111122223333:vpc/vpc-0a1"] } }
    alarms            = { thresholds = { web_traffic_monitored = 101 } }
  }

  expect_failures = [var.alarms]
}

run "internet_logs_with_aws_key" {
  command = plan

  variables {
    encryption            = "aws_key"
    kms_key_arn           = null
    internet_monitor_logs = { retention_in_days = 30 }
    internet_monitors     = { a = { resource_arns = ["arn:aws:ec2:eu-west-1:111122223333:vpc/vpc-0a1"] } }
  }

  assert {
    condition     = length(module.internet_monitor_log_group) == 4
    error_message = "The key of AWS must work without kms_key_arn."
  }
}

run "internet_logs_without_key" {
  command = plan

  variables {
    kms_key_arn       = null
    internet_monitors = { a = { resource_arns = ["arn:aws:ec2:eu-west-1:111122223333:vpc/vpc-0a1"] } }
  }

  expect_failures = [var.kms_key_arn]
}

run "internet_logs_key_with_aws_key" {
  command = plan

  variables {
    encryption = "aws_key"
  }

  expect_failures = [var.kms_key_arn]
}

run "internet_logs_key_alias" {
  command = plan

  variables {
    kms_key_arn = "alias/x"
  }

  expect_failures = [var.kms_key_arn]
}

run "internet_logs_bad_encryption" {
  command = plan

  variables {
    encryption  = "off"
    kms_key_arn = null
  }

  expect_failures = [var.encryption]
}

run "internet_logs_bad_retention" {
  command = plan

  variables {
    internet_monitor_logs = { retention_in_days = 8 }
  }

  expect_failures = [var.internet_monitor_logs]
}
