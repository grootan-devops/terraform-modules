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
module "tag_policy" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/org/tag-policy?ref=<version>"

  application = "shop"
  environment = "dev"
  name        = "environment-values"

  targets = {
    workloads = "ou-abcd-11111111"
  }

  tag_keys = {
    Environment = {
      allowed_values = ["dev", "staging", "prod"]
    }
  }
}

output "tag_policy_arn" {
  value = module.tag_policy.policy_arn
}
