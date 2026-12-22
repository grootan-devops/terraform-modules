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

# Run in the management account. Targets and vault names are placeholders.
module "backup_policy" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/org/backup-policy?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "workloads"
  description = "Daily and weekly recovery points for tagged workloads."

  tags = {
    CostCenter = "platform"
    Owner      = "platform-team"
  }

  targets = {
    workloads = "ou-abcd-11111111"
  }

  plans = {
    tagged = {
      regions          = ["us-east-1", "eu-west-1"]
      backup_role_name = "AWSBackupDefaultServiceRole"
      rules = {
        daily = {
          schedule_expression             = "cron(0 5 ? * * *)"
          target_vault_name               = "shop-prod-vault"
          delete_after_days               = 35
          move_to_cold_storage_after_days = 7
        }
        weekly = {
          schedule_expression       = "cron(0 6 ? * SUN *)"
          target_vault_name         = "shop-prod-vault"
          start_window_minutes      = 120
          completion_window_minutes = 480
          delete_after_days         = 365
        }
      }
      tag_selections = {
        backup-tagged = {
          tag_key    = "backup"
          tag_values = ["daily", "weekly"]
        }
      }
    }
  }
}

output "backup_policy_arn" {
  value = module.backup_policy.policy_arn
}
