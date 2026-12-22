terraform {
  required_version = ">= 1.9.0"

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

variable "private_subnet_ids" {
  description = "Private subnet IDs in one VPC, one per AZ, at least two AZs."
  type        = list(string)
}

variable "database_security_group_id" {
  description = "Security group (sg-...) that admits only the application and proxy security groups on 5432."
  type        = string
}

variable "alarm_topic_arn" {
  description = "SNS topic ARN that receives alarm notifications (integration/sns with a cloudwatch publisher)."
  type        = string
}

variable "terraform_role_arn" {
  description = "IAM role ARN that runs Terraform; it needs key use and grants for RDS and Secrets Manager (KP1)."
  type        = string
}

variable "secret_reader_role_arns" {
  description = "Roles that read the master user secret (application, RDS Proxy), keyed by a stable label (KP3)."
  type        = map(string)
  default     = {}
}

variable "permissions_boundary_arn" {
  description = "Permissions boundary policy ARN for the Enhanced Monitoring role, or null."
  type        = string
  default     = null
}

data "aws_caller_identity" "current" {}

locals {
  application = "orders"
  environment = "prod"
  name        = "ledger"

  # The rendered name is 18 characters, so the DB identifier equals it (no hash suffix).
  identifier = "${local.application}-${local.environment}-${local.name}"
  log_types  = ["postgresql", "upgrade", "iam-db-auth-error"]
}

# One key for storage, the managed master secret, Performance Insights and the log groups.
# KP1: the Terraform role as key user and grant user. KP2: CloudWatch Logs, one statement per log
# group, scoped by the log group ARN encryption context. KP3: secret readers, decrypt only.
module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  providers = {
    aws         = aws
    aws.replica = aws
  }

  application = local.application
  environment = local.environment
  name        = "${local.name}-db"

  key_user_arns     = { terraform = var.terraform_role_arn }
  grant_user_arns   = { terraform = var.terraform_role_arn }
  decrypt_only_arns = var.secret_reader_role_arns

  service_principals = {
    for type in local.log_types : "logs${replace(type, "-", "")}" => {
      service = "logs.us-east-1.amazonaws.com"
      actions = [
        "kms:Encrypt",
        "kms:Decrypt",
        "kms:ReEncryptFrom",
        "kms:ReEncryptTo",
        "kms:GenerateDataKey",
        "kms:GenerateDataKeyWithoutPlaintext",
        "kms:DescribeKey",
      ]
      encryption_context = {
        "aws:logs:arn" = "arn:aws:logs:us-east-1:${data.aws_caller_identity.current.account_id}:log-group:/aws/rds/instance/${local.identifier}/${type}"
      }
    }
  }
}

module "postgres" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/rds/postgres?ref=<version>"

  application              = local.application
  environment              = local.environment
  name                     = local.name
  kms_key_arn              = module.kms.arn
  permissions_boundary_arn = var.permissions_boundary_arn

  tags = {
    CostCentre = "payments"
  }

  network = {
    subnet_ids         = var.private_subnet_ids
    security_group_ids = [var.database_security_group_id]
  }

  ha = {
    multi_az = true
  }

  database = {
    instance_class     = "db.r7g.large"
    engine_version     = "17"
    master_username    = "ledger_admin"
    db_name            = "ledger"
    iam_authentication = true
    parameters = {
      log_min_duration_statement = { value = "1000", apply_method = "immediate" }
      shared_preload_libraries   = { value = "pg_stat_statements" }
    }
  }

  storage = {
    type          = "gp3"
    allocated     = 400
    max_allocated = 1000
    iops          = 12000
    throughput    = 500
  }

  backup = {
    retention_in_days = 14
    window            = "03:00-04:00"
  }

  maintenance = {
    window = "sun:05:00-sun:06:00"
  }

  logging = {
    exports           = local.log_types
    retention_in_days = 365
  }

  monitoring = {
    enhanced_interval                      = 30
    performance_insights_retention_in_days = 465
    database_insights_mode                 = "advanced"
  }

  alarms = {
    create        = true
    sns_topic_arn = var.alarm_topic_arn
    thresholds = {
      database_connections = 800
      cpu_utilization      = 80
    }
  }
}

output "endpoint" {
  description = "Connection endpoint (address:port)."
  value       = module.postgres.endpoint
}

output "master_user_secret_arn" {
  description = "Secret with the RDS-managed master credentials; feeds database/rds/proxy secret_arns."
  value       = module.postgres.master_user_secret_arn
}

output "dbi_resource_id" {
  description = "DbiResourceId for rds-db:connect IAM policies."
  value       = module.postgres.id
}

output "alarm_arns" {
  description = "Alarm key to ARN."
  value       = module.postgres.alarm_arns
}
