terraform {
  required_version = ">= 1.11.0"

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

variable "kms_key_arn" {
  description = "ARN of a customer managed symmetric key in us-east-1 with the key policy statements from the module README (KP1, KP2 for each exported log type, KP3 and KP4 as needed)."
  type        = string
}

variable "private_subnet_ids" {
  description = "Private subnet IDs in three AZs of one VPC, keyed by a stable label."
  type        = map(string)
}

variable "database_security_group_id" {
  description = "Caller-owned security group that allows PostgreSQL (5432) from the application only."
  type        = string
}

variable "alarm_topic_arn" {
  description = "SNS topic for alarm and OK notifications. Its policy allows cloudwatch.amazonaws.com to publish."
  type        = string
}

variable "permissions_boundary_arn" {
  description = "Permissions boundary for the Enhanced Monitoring role."
  type        = string
}

variable "s3_import_role_arn" {
  description = "Caller-owned role in this account that trusts rds.amazonaws.com and can read the import bucket."
  type        = string
}

# Production-shaped PostgreSQL: Serverless v2 from 2 to 64 ACUs on I/O-Optimized storage, a writer
# and two readers over three AZs, 35-day backups, fixed windows, Database Insights standard with
# 31 days of Performance Insights, every PostgreSQL log type for 365 days, IAM database users,
# extra parameters, an S3 import role and alarms.
module "aurora" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/rds/aurora?ref=<version>"

  # aws.secondary serves global secondaries only; without them it maps to the default provider.
  providers = {
    aws           = aws
    aws.secondary = aws
  }

  application = "orders"
  environment = "prod"
  name        = "ledger"
  kms_key_arn = var.kms_key_arn
  tags        = { CostCentre = "cc-1234", DataClass = "confidential" }

  network = {
    subnets            = var.private_subnet_ids
    security_group_ids = [var.database_security_group_id]
  }

  database = {
    engine         = "aurora-postgresql"
    engine_version = "16.4"
    database_name  = "ledger"
  }

  master_user = { username = "ledgeradmin" }

  capacity = {
    instance_class = "db.serverless"
    serverless     = { min_acu = 2, max_acu = 64 }
    storage_type   = "aurora-iopt1"
  }

  ha = { multi_az = true, reader_count = 2, reader_promotion_tier = 1 }

  backup = {
    retention_days   = 35
    preferred_window = "02:00-03:00"
  }

  maintenance = {
    preferred_window = "sun:04:00-sun:05:00"
  }

  monitoring = {
    enhanced = { interval_seconds = 30 }
    insights = { retention_days = 31 }
  }

  logging = {
    exports           = ["instance", "postgresql", "iam-db-auth-error"]
    retention_in_days = 365
  }

  access = { iam_db_users = ["ledger_app", "ledger_reporting"] }

  parameters = {
    "log_min_duration_statement" = { value = "1000", apply_method = "immediate" }
    "shared_preload_libraries"   = { value = "pg_stat_statements" }
  }

  associated_roles = {
    s3_import = { role_arn = var.s3_import_role_arn, feature_name = "s3Import" }
  }

  permissions_boundary_arn = var.permissions_boundary_arn

  alarms = {
    create        = true
    sns_topic_arn = var.alarm_topic_arn
    thresholds    = { cpu_utilization = 75, acu_utilization = 85 }
  }
}

output "endpoint" {
  description = "Writer endpoint."
  value       = module.aurora.endpoint
}

output "reader_endpoint" {
  description = "Reader endpoint."
  value       = module.aurora.reader_endpoint
}

output "consumer_policy_json" {
  description = "Attach to the application role: secret read and rds-db:connect for the IAM users."
  value       = module.aurora.consumer_policy_json
}

output "alarm_arns" {
  description = "Alarm ARNs by key."
  value       = module.aurora.alarm_arns
}
