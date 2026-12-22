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

# Run in the management account. Targets are placeholders.
module "scp" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/org/scp?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "guardrails"
  description = "Protects logging and organization membership for workload accounts."

  tags = {
    CostCenter = "platform"
    Owner      = "platform-team"
  }

  targets = {
    workloads = "ou-abcd-11111111"
    sandbox   = "111122223333"
  }

  statements = {
    DenyFlowLogDeletion = {
      actions = ["ec2:DeleteFlowLogs", "logs:DeleteLogGroup", "logs:DeleteLogStream"]
    }
    DenyLeaveOrganization = {
      actions = ["organizations:LeaveOrganization"]
    }
    DenyOutsideAllowedRegions = {
      not_actions = [
        "iam:*",
        "organizations:*",
        "route53:*",
        "cloudfront:*",
        "support:*",
        "budgets:*",
        "sts:*",
      ]
      conditions = {
        StringNotEquals = {
          "aws:RequestedRegion" = ["eu-west-1", "us-east-1"]
        }
      }
    }
  }
}

output "scp_arn" {
  value = module.scp.policy_arn
}
