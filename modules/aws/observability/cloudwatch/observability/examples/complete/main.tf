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

variable "evaluation_regions" {
  description = "Regions where telemetry evaluation runs, in addition to the provider region."
  type        = set(string)
  default     = ["us-west-2"]
}

# Evaluation is enabled once per account. The VPC rule runs in every Region and
# allows drift remediation of its flow logs. The EKS rule runs only in the
# Regions in its own regions list.
module "observability" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/observability/cloudwatch/observability?ref=<version>"

  application = "orders"
  environment = "prod"
  name        = "telemetry"

  tags = {
    Owner = "platform"
  }

  evaluation = {
    create  = true
    regions = var.evaluation_regions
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
        retention_in_days   = 365
      }
    }
    eks-audit-logs = {
      telemetry_type         = "Logs"
      resource_type          = "AWS::EKS::Cluster"
      telemetry_source_types = ["EKS_AUDIT_LOGS"]
      regions                = ["us-east-1", "us-west-2"]
      destination = {
        destination_type    = "cloud-watch-logs"
        destination_pattern = "/aws/eks/<resourceId>/audit"
        retention_in_days   = 90
      }
    }
  }
}

output "rule_names" {
  value = module.observability.rule_names
}

output "evaluation_status" {
  value = module.observability.evaluation_status
}
