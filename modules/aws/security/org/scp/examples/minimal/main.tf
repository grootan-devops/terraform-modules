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

# Run in the management account. The OU ID is a placeholder.
module "scp" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/org/scp?ref=<version>"

  application = "shop"
  environment = "dev"
  name        = "log-protection"

  targets = {
    workloads = "ou-abcd-11111111"
  }

  statements = {
    DenyFlowLogDeletion = {
      actions = ["ec2:DeleteFlowLogs", "logs:DeleteLogGroup"]
    }
  }
}

output "scp_arn" {
  value = module.scp.policy_arn
}
