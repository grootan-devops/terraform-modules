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

data "aws_iam_policy_document" "assume" {
  statement {
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["ecs-tasks.amazonaws.com"]
    }
  }
}

# Stand-ins for the roles your stack already has.
resource "aws_iam_role" "this" {
  for_each = toset(["admin", "api", "batch", "reporting", "worker"])

  name               = "orders-prod-${each.key}"
  assume_role_policy = data.aws_iam_policy_document.assume.json
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "orders"
  environment = "prod"
  name        = "data"
  description = "Encrypts order events and order records."
  tags        = { Team = "payments" }

  # aws_kms_key. Everything here except multi_region is the default, shown for reference.
  key_usage                          = "ENCRYPT_DECRYPT"
  key_spec                           = "SYMMETRIC_DEFAULT"
  enabled                            = true
  multi_region                       = true
  rotation                           = { period_in_days = 365 }
  deletion_window_in_days            = 30
  bypass_policy_lockout_safety_check = false
  create_timeout                     = "2m"

  # aws_kms_alias. Omit for alias/orders-prod-data.
  alias = { name = "orders/prod/data" }

  # aws_kms_key_policy: ready-made statements for roles in this account.
  administrator_arns = [aws_iam_role.this["admin"].arn]
  key_user_arns      = { api = aws_iam_role.this["api"].arn }
  decrypt_only_arns  = { reporting = aws_iam_role.this["reporting"].arn }
  grant_user_arns    = { batch = aws_iam_role.this["batch"].arn }

  # aws_kms_key_policy: AWS services.
  service_principals = {
    sns = {
      service         = "sns.amazonaws.com"
      actions         = ["kms:GenerateDataKey", "kms:Decrypt"]
      source_accounts = [data.aws_caller_identity.current.account_id]
      source_arns     = ["arn:aws:sns:us-east-1:${data.aws_caller_identity.current.account_id}:orders-events"]
    }
  }

  # aws_kms_key_policy: anything else, one statement per map key.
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

  # aws_kms_replica_key, plus an alias in each Region.
  replicas = {
    dr = {
      region = "us-west-2"
      tags   = { Role = "failover" }

      # source_arns above names us-east-1, so this replica needs its own statement.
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

  # aws_kms_grant: the map key is the grant name, and the module supplies the key ID.
  grants = {
    worker = {
      grantee_principal = aws_iam_role.this["worker"].arn
      operations        = ["Encrypt", "Decrypt", "GenerateDataKey"]
      constraints = {
        encryption_context_equals = { Department = "Finance" }
      }
    }

    worker-dr = {
      replica            = "dr"
      grantee_principal  = aws_iam_role.this["worker"].arn
      operations         = ["Decrypt"]
      retiring_principal = aws_iam_role.this["admin"].arn
      constraints = {
        encryption_context_subset = { Department = "Finance" }
      }
    }
  }
}

output "id" {
  description = "Key ID."
  value       = module.kms.id
}

output "arn" {
  description = "Key ARN. Pass it to kms_key_arn of other modules."
  value       = module.kms.arn
}

output "alias" {
  description = "Alias name."
  value       = module.kms.alias
}
