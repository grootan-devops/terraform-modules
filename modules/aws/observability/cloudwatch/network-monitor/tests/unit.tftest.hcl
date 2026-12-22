mock_provider "aws" {
  mock_resource "aws_networkmonitor_monitor" {
    defaults = {
      arn = "arn:aws:networkmonitor:us-east-1:111122223333:monitor/shop-dev-core"
    }
  }
}

variables {
  application = "shop"
  environment = "dev"
  name        = "core"
  probes = {
    orders_api = {
      source_subnet_arn = "arn:aws:ec2:us-east-1:111122223333:subnet/subnet-0123456789abcdef0"
      destination       = "10.20.0.15"
      protocol          = "TCP"
      destination_port  = 443
    }
  }
}

run "defaults" {
  command = plan

  assert {
    condition     = aws_networkmonitor_monitor.this.monitor_name == "shop-dev-core"
    error_message = "The monitor name must be <application>-<environment>-<name>."
  }

  assert {
    condition     = aws_networkmonitor_monitor.this.aggregation_period == 60
    error_message = "aggregation_period must default to 60."
  }

  assert {
    condition     = length(aws_networkmonitor_probe.this) == 1
    error_message = "Exactly one probe must be rendered for one probe entry."
  }
}

run "icmp_probe_without_port" {
  command = plan

  variables {
    probes = {
      ping = {
        source_subnet_arn = "arn:aws:ec2:us-east-1:111122223333:subnet/subnet-0123456789abcdef0"
        destination       = "10.20.0.2"
        protocol          = "ICMP"
      }
    }
  }

  assert {
    condition     = aws_networkmonitor_probe.this["ping"].protocol == "ICMP"
    error_message = "ICMP probe must render with protocol ICMP."
  }
}

run "empty_probes_rejected" {
  command = plan

  variables {
    probes = {}
  }

  expect_failures = [var.probes]
}

run "tcp_without_port_rejected" {
  command = plan

  variables {
    probes = {
      bad = {
        source_subnet_arn = "arn:aws:ec2:us-east-1:111122223333:subnet/subnet-0123456789abcdef0"
        destination       = "10.20.0.15"
        protocol          = "TCP"
      }
    }
  }

  expect_failures = [var.probes]
}

run "hostname_destination_rejected" {
  command = plan

  variables {
    probes = {
      bad = {
        source_subnet_arn = "arn:aws:ec2:us-east-1:111122223333:subnet/subnet-0123456789abcdef0"
        destination       = "api.example.internal"
        protocol          = "ICMP"
      }
    }
  }

  expect_failures = [var.probes]
}

run "bad_aggregation_period_rejected" {
  command = plan

  variables {
    aggregation_period = 45
  }

  expect_failures = [var.aggregation_period]
}
