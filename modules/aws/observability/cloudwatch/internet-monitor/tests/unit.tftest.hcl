mock_provider "aws" {
  mock_resource "aws_internetmonitor_monitor" {
    defaults = {
      arn = "arn:aws:internetmonitor:us-east-1:111122223333:monitor/shop-dev-web"
    }
  }
}

variables {
  application = "shop"
  environment = "dev"
  name        = "web"
  resources   = ["arn:aws:ec2:us-east-1:111122223333:vpc/vpc-0123456789abcdef0"]
}

run "defaults" {
  command = plan

  assert {
    condition     = aws_internetmonitor_monitor.this.monitor_name == "shop-dev-web"
    error_message = "The monitor name must be <application>-<environment>-<name>."
  }

  assert {
    condition     = length(aws_internetmonitor_monitor.this.internet_measurements_log_delivery) == 0
    error_message = "Internet measurement log delivery must be off by default."
  }

  assert {
    condition     = aws_internetmonitor_monitor.this.tags.ManagedBy == "Terraform" && aws_internetmonitor_monitor.this.tags.Name == "shop-dev-web"
    error_message = "Governance tags must be applied."
  }
}

run "s3_delivery_and_limits" {
  command = plan

  variables {
    traffic_percentage_to_monitor = 50
    max_city_networks_to_monitor  = 100
    status                        = "ACTIVE"
    internet_measurements_s3 = {
      bucket_name   = "shop-dev-internet-measurements"
      bucket_prefix = "im/"
    }
  }

  assert {
    condition     = aws_internetmonitor_monitor.this.traffic_percentage_to_monitor == 50
    error_message = "traffic_percentage_to_monitor must pass through."
  }

  assert {
    condition     = aws_internetmonitor_monitor.this.internet_measurements_log_delivery[0].s3_config[0].log_delivery_status == "ENABLED"
    error_message = "log_delivery_status must default to ENABLED."
  }
}

run "empty_resources_rejected" {
  command = plan

  variables {
    resources = []
  }

  expect_failures = [var.resources]
}

run "non_vpc_arn_rejected" {
  command = plan

  variables {
    resources = ["arn:aws:ec2:us-east-1:111122223333:subnet/subnet-0123"]
  }

  expect_failures = [var.resources]
}

run "traffic_percentage_out_of_range_rejected" {
  command = plan

  variables {
    traffic_percentage_to_monitor = 0
  }

  expect_failures = [var.traffic_percentage_to_monitor]
}

run "invalid_status_rejected" {
  command = plan

  variables {
    status = "PAUSED"
  }

  expect_failures = [var.status]
}

run "invalid_environment_rejected" {
  command = plan

  variables {
    environment = "production"
  }

  expect_failures = [var.environment]
}
