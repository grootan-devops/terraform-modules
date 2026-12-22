mock_provider "aws" {}

variables {
  application = "orders"
  environment = "dev"
  name        = "telemetry"
}

run "evaluation_and_vpc_rule" {
  command = plan

  variables {
    evaluation = {
      create = true
    }
    rules = {
      vpc-flow-logs = {
        telemetry_type         = "Logs"
        resource_type          = "AWS::EC2::VPC"
        telemetry_source_types = ["VPC_FLOW_LOGS"]
        all_regions            = true
        allow_field_updates    = true
        destination = {
          destination_type    = "cloud-watch-logs"
          destination_pattern = "/aws/vpcflowlogs/<resourceId>"
          retention_in_days   = 30
        }
      }
    }
  }

  assert {
    condition     = length(aws_observabilityadmin_telemetry_evaluation.this) == 1
    error_message = "Telemetry evaluation must be created when evaluation.create is true."
  }

  assert {
    condition     = aws_observabilityadmin_telemetry_rule.this["vpc-flow-logs"].rule_name == "orders-dev-telemetry-vpc-flow-logs"
    error_message = "Rule name must be <application>-<environment>-<name>-<key>."
  }

  assert {
    condition     = aws_observabilityadmin_telemetry_rule.this["vpc-flow-logs"].tags["ManagedBy"] == "Terraform"
    error_message = "Governance tag ManagedBy must be Terraform."
  }
}

run "evaluation_off_by_default" {
  command = plan

  variables {
    rules = {
      metrics = {
        telemetry_type = "Metrics"
        resource_type  = "AWS::EKS::Cluster"
        regions        = ["us-east-1"]
      }
    }
  }

  assert {
    condition     = length(aws_observabilityadmin_telemetry_evaluation.this) == 0
    error_message = "Telemetry evaluation must not be created by default."
  }
}

run "rejects_bad_telemetry_type" {
  command = plan

  variables {
    rules = {
      bad = {
        telemetry_type = "Events"
      }
    }
  }

  expect_failures = [var.rules]
}

run "rejects_field_updates_on_non_vpc" {
  command = plan

  variables {
    rules = {
      eks = {
        telemetry_type      = "Logs"
        resource_type       = "AWS::EKS::Cluster"
        allow_field_updates = true
      }
    }
  }

  expect_failures = [var.rules]
}

run "rejects_all_regions_with_regions" {
  command = plan

  variables {
    rules = {
      both = {
        telemetry_type = "Metrics"
        all_regions    = true
        regions        = ["us-east-1"]
      }
    }
  }

  expect_failures = [var.rules]
}

run "rejects_evaluation_all_regions_with_regions" {
  command = plan

  variables {
    evaluation = {
      create      = true
      all_regions = true
      regions     = ["us-west-2"]
    }
  }

  expect_failures = [var.evaluation]
}

run "rejects_long_rendered_name" {
  command = plan

  variables {
    application = "a-very-long-application-name-for-testing"
    environment = "staging"
    name        = "a-very-long-component-name-for-the-telemetry-module"
  }

  expect_failures = [var.name]
}

run "rejects_invalid_name_characters" {
  command = plan

  variables {
    name = "bad name"
  }

  expect_failures = [var.name]
}
