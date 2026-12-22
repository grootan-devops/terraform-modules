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

# Run in the management account. The OU ID is a placeholder. The vault must exist in each member account.
module "backup_policy" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/org/backup-policy?ref=<version>"

  application = "shop"
  environment = "dev"
  name        = "daily"

  targets = {
    workloads = "ou-abcd-11111111"
  }

  plans = {
    daily = {
      regions = ["us-east-1"]
      rules = {
        daily = {
          schedule_expression = "cron(0 5 ? * * *)"
        }
      }
      tag_selections = {
        backup-tagged = {
          tag_key    = "backup"
          tag_values = ["daily"]
        }
      }
    }
  }
}

output "backup_policy_arn" {
  value = module.backup_policy.policy_arn
}
