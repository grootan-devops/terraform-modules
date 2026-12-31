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

data "aws_caller_identity" "current" {}

module "role" {
  source   = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"
  for_each = toset(["admin", "api", "batch", "reporting", "worker"])

  application      = "orders"
  environment      = "prod"
  name             = each.key
  trusted_services = ["ecs-tasks.amazonaws.com"]
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "orders"
  environment = "prod"
  name        = "data"
  description = "Encrypts order events and order records."
  tags        = { Team = "payments" }

  key_usage                          = "ENCRYPT_DECRYPT"
  key_spec                           = "SYMMETRIC_DEFAULT"
  enabled                            = true
  multi_region                       = true
  rotation                           = { period_in_days = 365 }
  deletion_window_in_days            = 30
  bypass_policy_lockout_safety_check = false
  create_timeout                     = "2m"

  alias = { name = "orders/prod/data" }

  administrator_arns = [module.role["admin"].arn]
  key_user_arns      = { api = module.role["api"].arn }
  decrypt_only_arns  = { reporting = module.role["reporting"].arn }
  grant_user_arns    = { batch = module.role["batch"].arn }

  service_principals = {
    sns = {
      service         = "sns.amazonaws.com"
      actions         = ["kms:GenerateDataKey", "kms:Decrypt"]
      source_accounts = [data.aws_caller_identity.current.account_id]
      source_arns     = ["arn:aws:sns:us-east-1:${data.aws_caller_identity.current.account_id}:orders-events"]
    }

    alarms = {
      service         = "cloudwatch.amazonaws.com"
      actions         = ["kms:GenerateDataKey", "kms:Decrypt"]
      source_accounts = [data.aws_caller_identity.current.account_id]
    }
  }

  aws_services = {
    alerts = {
      services   = ["events"]
      conditions = [{ test = "StringEquals", variable = "kms:EncryptionContext:aws:sns:topicArn", values = ["arn:aws:sns:us-east-1:${data.aws_caller_identity.current.account_id}:orders-prod-key-alerts"] }]
    }

    logs = {
      services   = ["logs"]
      conditions = [{ test = "ArnLike", variable = "kms:EncryptionContext:aws:logs:arn", values = ["arn:aws:logs:*:${data.aws_caller_identity.current.account_id}:log-group:*"] }]
    }

    files-and-schedules = {
      services         = ["s3", "scheduler.amazonaws.com"]
      actions          = ["kms:Decrypt", "kms:GenerateDataKey*"]
      resources        = ["*"]
      conditions       = [{ test = "StringEquals", variable = "aws:SourceAccount", values = [data.aws_caller_identity.current.account_id] }]
      include_replicas = false
    }
  }

  key_policy_statements = {
    org-decrypt = {
      principals = { AWS = ["*"] }
      actions    = ["kms:Decrypt", "kms:DescribeKey"]
      conditions = [
        { test = "StringEquals", variable = "aws:PrincipalOrgID", values = ["o-a1b2c3d4e5"] },
        { test = "StringEquals", variable = "kms:EncryptionContext:Department", values = ["Finance"] },
      ]
    }

    deny-lockout-bypass = {
      effect     = "Deny"
      principals = { AWS = ["*"] }
      actions    = ["kms:PutKeyPolicy"]
      conditions = [{ test = "Bool", variable = "kms:BypassPolicyLockoutSafetyCheck", values = ["true"] }]
    }
  }

  replicas = {
    dr = {
      region = "us-west-2"
      tags   = { Role = "failover" }

      service_principals = {
        sns = {
          service         = "sns.amazonaws.com"
          actions         = ["kms:GenerateDataKey", "kms:Decrypt"]
          source_accounts = [data.aws_caller_identity.current.account_id]
          source_arns     = ["arn:aws:sns:us-west-2:${data.aws_caller_identity.current.account_id}:orders-events"]
        }
      }
    }
  }

  grants = {
    worker = {
      grantee_principal = module.role["worker"].arn
      operations        = ["Encrypt", "Decrypt", "GenerateDataKey"]
      constraints = {
        encryption_context_equals = { Department = "Finance" }
      }
    }

    worker-dr = {
      replica            = "dr"
      grantee_principal  = module.role["worker"].arn
      operations         = ["Decrypt"]
      retiring_principal = module.role["admin"].arn
      constraints = {
        encryption_context_subset = { Department = "Finance" }
      }
    }
  }

  alarms = {
    create        = true
    sns_topic_arn = module.alerts.arn
    disabled      = []
    thresholds    = { requests = 100000 }
  }
}

module "alerts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "orders"
  environment = "prod"
  name        = "key-alerts"
  kms_key_arn = module.kms.arn
  publishers  = { alarms = "arn:aws:cloudwatch:us-east-1:${data.aws_caller_identity.current.account_id}:alarm:*" }
}

output "id" {
  description = "Key ID."
  value       = module.kms.id
}

output "arn" {
  description = "Key ARN. Pass it to kms_key_arn of other modules."
  value       = module.kms.arn
}

output "alarm_arns" {
  description = "ARN of the alarm on requests."
  value       = module.kms.alarm_arns
}

output "alias" {
  description = "Alias name."
  value       = module.kms.alias
}

module "external_key" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "orders"
  environment = "prod"
  name        = "external"
  description = "Key material stays in the key manager of the company."

  custom_key_store_id = "cks-1234567890abcdef0"
  xks_key_id          = "bb8562717f809024"
}
