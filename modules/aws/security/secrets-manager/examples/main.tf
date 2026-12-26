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
  region = local.region
}

provider "aws" {
  alias  = "ireland"
  region = "eu-west-1"
}

variable "database_password_is_set" {
  description = "false on the first apply. Store the value in the secret by hand, then set true to turn on the rotation."
  type        = bool
  default     = false
}

locals {
  account_id      = "111122223333"
  partner_account = "444455556666"
  organization_id = "o-a1b2c3d4e5"
  region          = "us-east-1"
  topic_arn       = "arn:aws:sns:${local.region}:${local.account_id}:shop-prod-secret-alerts"
  secret_context  = "arn:aws:secretsmanager:*:${local.account_id}:secret:shop-prod-*"

  key_policy_statements = {
    partner-reads = {
      principals = { AWS = ["arn:aws:iam::${local.partner_account}:role/billing"] }
      actions    = ["kms:Decrypt", "kms:DescribeKey"]
      conditions = [{ test = "ArnLike", variable = "kms:EncryptionContext:SecretARN", values = [local.secret_context] }]
    }

    organization-reads = {
      principals = { AWS = ["*"] }
      actions    = ["kms:Decrypt"]
      conditions = [
        { test = "StringEquals", variable = "aws:PrincipalOrgID", values = [local.organization_id] },
        { test = "ArnLike", variable = "kms:EncryptionContext:SecretARN", values = [local.secret_context] },
      ]
    }
  }
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application           = "shop"
  environment           = "prod"
  name                  = "secrets"
  key_policy_statements = local.key_policy_statements

  service_principals = {
    sns = {
      service            = "sns.amazonaws.com"
      actions            = ["kms:GenerateDataKey", "kms:Decrypt"]
      source_accounts    = [local.account_id]
      encryption_context = { "aws:sns:topicArn" = local.topic_arn }
    }

    events = {
      service            = "events.amazonaws.com"
      actions            = ["kms:GenerateDataKey", "kms:Decrypt"]
      encryption_context = { "aws:sns:topicArn" = local.topic_arn }
    }
  }
}

module "kms_ireland" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"
  providers = { aws = aws.ireland }

  application           = "shop"
  environment           = "prod"
  name                  = "secrets"
  key_policy_statements = local.key_policy_statements
}

module "alerts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "secret-alerts"
  kms_key_arn = module.kms.arn

  policy_statements = {
    EventBridge = {
      actions            = ["SNS:Publish"]
      service_principals = ["events.amazonaws.com"]
      conditions         = [{ test = "StringEquals", variable = "aws:SourceAccount", values = [local.account_id] }]
    }
  }
}

module "database_password" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/secrets-manager?ref=<version>"

  application             = "shop"
  environment             = "prod"
  name                    = "database"
  description             = "Login of the orders database."
  tags                    = { Team = "orders" }
  encryption              = "customer_key"
  kms_key_arn             = module.kms.arn
  recovery_window_in_days = 7

  reader_arns = {
    billing = "arn:aws:iam::${local.partner_account}:role/billing"
  }

  writer_arns = {
    on-call = "arn:aws:iam::${local.account_id}:role/on-call"
  }

  policy_statements = {
    OrganizationReads = {
      actions    = ["secretsmanager:GetSecretValue"]
      principals = [{ type = "AWS", identifiers = ["*"] }]
      conditions = [
        { test = "StringEquals", variable = "aws:PrincipalOrgID", values = [local.organization_id] },
        { test = "StringEquals", variable = "aws:PrincipalTag/Team", values = ["reporting"] },
      ]
    }

    OnlyOnCallDeletes = {
      effect     = "Deny"
      actions    = ["secretsmanager:DeleteSecret"]
      principals = [{ type = "AWS", identifiers = ["*"] }]
      conditions = [{
        test     = "ArnNotLike"
        variable = "aws:PrincipalArn"
        values = [
          "arn:aws:iam::${local.account_id}:role/on-call",
          "arn:aws:iam::${local.account_id}:role/terraform",
        ]
      }]
    }
  }

  replicas = {
    eu-west-1 = { kms_key_arn = module.kms_ireland.arn }
  }

  overwrite_replicas = false

  rotation = var.database_password_is_set ? {
    lambda_arn         = "arn:aws:lambda:${local.region}:${local.account_id}:function:rotate-orders-database"
    schedule           = "cron(0 2 ? * SUN *)"
    window_hours       = 3
    rotate_immediately = false
  } : null

  alerts = {
    problems = {
      sns_topic_arn = module.alerts.arn
      events        = ["deleted", "policy_changed", "replication_failed", "rotation_failed"]
      enabled       = true
    }

    changes = {
      sns_topic_arn = module.alerts.arn
      events        = ["value_changed"]
    }
  }
}

module "orders_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = "shop"
  environment      = "prod"
  name             = "orders"
  trusted_services = ["lambda.amazonaws.com"]

  inline_policies = {
    read-database-password = { json = module.database_password.reader_policy_json }
  }
}

module "rotation_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = "shop"
  environment      = "prod"
  name             = "rotate-orders-database"
  trusted_services = ["lambda.amazonaws.com"]

  inline_policies = {
    read  = { json = module.database_password.reader_policy_json }
    write = { json = module.database_password.writer_policy_json }

    rotate = {
      statements = {
        MoveLabels = {
          actions   = ["secretsmanager:UpdateSecretVersionStage"]
          resources = [module.database_password.arn]
        }

        MakePassword = {
          actions   = ["secretsmanager:GetRandomPassword"]
          resources = ["*"]
        }
      }
    }
  }
}

module "kafka_login" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/secrets-manager?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "kafka"
  secret_name = "AmazonMSK_shop-prod-kafka"
  kms_key_arn = module.kms.arn
}

module "chat_webhook" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/secrets-manager?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "chat-webhook"
  encryption  = "aws_key"
}

output "secret_arns" {
  description = "Store a value in each one after the first apply."
  value = {
    database = module.database_password.arn
    kafka    = module.kafka_login.arn
    chat     = module.chat_webhook.arn
  }
}
