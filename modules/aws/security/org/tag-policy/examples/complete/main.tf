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
# The four governance keys and the two caller keys are examples. The module adds no keys.
module "tag_policy" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/org/tag-policy?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "governance-keys"
  description = "Tag keys and values for workload accounts."

  targets = {
    workloads = "ou-abcd-11111111"
  }

  tag_keys = {
    Application = {}
    Environment = {
      allowed_values = ["dev", "staging", "prod"]
      # Blocks create and update of EC2 instances that lack a valid Environment tag.
      enforced_for = ["ec2:instance"]
    }
    Name = {}
    ManagedBy = {
      allowed_values = ["Terraform"]
    }
    CostCenter = {}
    Owner      = {}
  }
}

output "tag_policy_arn" {
  value = module.tag_policy.policy_arn
}
