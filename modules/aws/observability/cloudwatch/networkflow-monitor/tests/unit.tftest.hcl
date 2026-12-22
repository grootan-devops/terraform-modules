mock_provider "aws" {
  mock_resource "aws_networkflowmonitor_monitor" {
    defaults = {
      monitor_arn = "arn:aws:networkflowmonitor:us-east-1:111122223333:monitor/shop-dev-network"
    }
  }
}

variables {
  application = "shop"
  environment = "dev"
  name        = "network"
  scope_arn   = "arn:aws:ec2:us-east-1:111122223333:vpc/vpc-0123456789abcdef0"
}

run "defaults" {
  command = plan

  assert {
    condition     = aws_networkflowmonitor_monitor.this.monitor_name == "shop-dev-network"
    error_message = "The monitor name must be <application>-<environment>-<name>."
  }

  assert {
    condition     = aws_networkflowmonitor_monitor.this.scope_arn == var.scope_arn
    error_message = "scope_arn must pass through unchanged."
  }

  assert {
    condition     = length(aws_networkflowmonitor_monitor.this.local_resource) == 0
    error_message = "No local_resource blocks by default."
  }
}

run "subnet_scope_with_resources" {
  command = plan

  variables {
    scope_arn = "arn:aws:ec2:us-east-1:111122223333:subnet/subnet-0123456789abcdef0"
    local_resources = [
      { type = "AWS::EC2::Subnet", identifier = "arn:aws:ec2:us-east-1:111122223333:subnet/subnet-0123456789abcdef0" },
    ]
  }

  assert {
    condition     = length(aws_networkflowmonitor_monitor.this.local_resource) == 1
    error_message = "One local_resource block must render for one local resource."
  }
}

run "account_scope_rejected" {
  command = plan

  variables {
    scope_arn = "arn:aws:iam::111122223333:role/x"
  }

  expect_failures = [var.scope_arn]
}

run "resource_type_without_prefix_rejected" {
  command = plan

  variables {
    local_resources = [{ type = "Subnet", identifier = "arn:aws:ec2:us-east-1:111122223333:subnet/subnet-0123456789abcdef0" }]
  }

  expect_failures = [var.local_resources]
}
