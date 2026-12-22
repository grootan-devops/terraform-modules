terraform {
  required_version = ">= 1.17.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.75.0"
    }
  }
}

provider "aws" {
  region = "us-east-1"
}

# Turns on telemetry evaluation in this account and one VPC flow log rule that
# sends logs to CloudWatch Logs. Evaluation is created here because it is a
# per-account singleton; set create = false in stacks that only add rules.
module "observability" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/observability/cloudwatch/observability?ref=<version>"

  application = "orders"
  environment = "dev"
  name        = "network"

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

output "rule_names" {
  value = module.observability.rule_names
}
