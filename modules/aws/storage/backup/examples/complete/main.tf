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

# Every option the module offers. The key, the SNS topics and the destination vault in us-west-2
# are owned by other stacks (security/kms, integration/sns, a second instance of this module).
# Apply the topic policy that lets backup.amazonaws.com publish before this module.
module "backup" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/backup?ref=<version>"

  application = "orders"
  environment = "prod"
  name        = "backup"
  kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/0a1b2c3d-4e5f-4a6b-8c7d-9e0f1a2b3c4d"

  permissions_boundary_arn = "arn:aws:iam::111122223333:policy/platform-boundary"

  vault = {
    force_destroy = false
  }

  # Governance mode: an authorized principal can still remove the lock. Compliance mode needs
  # mode = "compliance", grace_period_days >= 3 and acknowledge_immutability = true.
  vault_lock = {
    create             = true
    min_retention_days = 7
    max_retention_days = 400
  }

  notifications = {
    create    = true
    topic_arn = "arn:aws:sns:us-east-1:111122223333:orders-prod-backup-events"
    events    = ["BACKUP_JOB_COMPLETED", "COPY_JOB_FAILED", "RESTORE_JOB_COMPLETED", "S3_BACKUP_OBJECT_FAILED"]
  }

  plan = {
    recovery_point_tags = { DataClass = "orders" }
    rules = {
      daily = {
        schedule          = "cron(0 5 ? * * *)"
        schedule_timezone = "Etc/UTC"
        start_window      = 60
        completion_window = 720
        lifecycle         = { delete_after = 35 }
        copy_actions = {
          dr = {
            destination_vault_arn = "arn:aws:backup:us-west-2:111122223333:backup-vault:orders-prod-backup"
            lifecycle             = { delete_after = 35 }
          }
        }
      }
      monthly = {
        schedule  = "cron(0 6 1 * ? *)"
        lifecycle = { delete_after = 365, cold_storage_after = 30 }
      }
      pitr = {
        schedule                 = "cron(0 4 ? * * *)"
        enable_continuous_backup = true
        lifecycle                = { delete_after = 14 }
      }
    }
  }

  selections = {
    tables = {
      resources     = ["arn:aws:dynamodb:us-east-1:111122223333:table/orders*"]
      not_resources = ["arn:aws:dynamodb:us-east-1:111122223333:table/orders-scratch"]
    }
    tagged = {
      resources = ["*"]
      conditions = {
        string_equals = [{ key = "aws:ResourceTag/backup", value = "orders-prod" }]
      }
    }
  }

  role = {
    s3 = true
  }

  restore_testing = {
    create                = true
    schedule              = "cron(0 8 ? * SUN *)"
    selection_window_days = 7
    selections = {
      tables = {
        protected_resource_type = "DynamoDB"
        protected_resource_arns = ["arn:aws:dynamodb:us-east-1:111122223333:table/orders"]
        validation_window_hours = 0
      }
    }
  }

  alarms = {
    create        = true
    sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:orders-prod-alerts"
    thresholds    = { backup_jobs_failed = 1 }
    disabled      = ["recovery_points_partial"]
  }

  tags = {
    Team = "payments"
  }
}

output "vault_arn" {
  value = module.backup.vault_arn
}

output "backup_plan_arn" {
  value = module.backup.backup_plan_arn
}

output "role_arn" {
  value = module.backup.role_arn
}

output "alarm_arns" {
  value = module.backup.alarm_arns
}
