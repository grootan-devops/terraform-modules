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

locals {
  account_id        = "111122223333"
  reporting_account = "444455556666"
  region            = "us-east-1"
  topic_arn         = "arn:aws:sns:${local.region}:${local.account_id}:shop-prod-parameter-alerts"
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "parameters"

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

module "alerts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "parameter-alerts"
  kms_key_arn = module.kms.arn

  policy_statements = {
    EventBridge = {
      actions            = ["SNS:Publish"]
      service_principals = ["events.amazonaws.com"]
      conditions         = [{ test = "StringEquals", variable = "aws:SourceAccount", values = [local.account_id] }]
    }
  }
}

module "api_settings" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/ssm/parameter-store?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "api"
  tags        = { Team = "orders" }

  parameters = {
    log-level = {
      value           = "info"
      description     = "Log level of the API."
      allowed_pattern = "^(debug|info|warn|error)$"
    }

    "database/host" = { value = "orders.cluster-example.us-east-1.rds.amazonaws.com", data_type = "hostname" }
    "database/port" = { value = "5432", data_type = "integer" }
    payment-methods = { values = ["card", "invoice", "voucher"] }
    server-image    = { value = "ami-0123456789abcdef0", data_type = "aws:ec2:image" }

    price-rules = {
      value     = jsonencode({ currency = "EUR", discounts = { summer = 10 } })
      data_type = "json"
      tier      = "Advanced"
    }

    summer-campaign = {
      value = "beach"
      tier  = "Intelligent-Tiering"

      policies = {
        expires_at                = "2035-09-30T22:00:00Z"
        notify_before_expiry      = ["15 days", "12 hours"]
        notify_when_unchanged_for = ["90 days"]
      }
    }
  }

  secrets = {
    payment-key = { description = "Key of the payment provider. Stored by hand." }
    licence     = { tier = "Advanced" }
    chat        = { description = "Webhook of the chat, for Automation runbooks.", data_type = "aws:ssm:integration" }
  }

  encryption  = "customer_key"
  kms_key_arn = module.kms.arn

  alerts = {
    team = { sns_topic_arn = module.alerts.arn }

    secrets = {
      sns_topic_arn = module.alerts.arn
      events        = ["changed", "deleted", "labelled"]
      keys          = ["payment-key", "licence"]
      enabled       = true
    }
  }
}

module "api_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = "shop"
  environment      = "prod"
  name             = "api"
  trusted_services = ["ecs-tasks.amazonaws.com"]
  inline_policies  = { read-settings = { json = module.api_settings.reader_policy_json } }
}

module "on_call_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application        = "shop"
  environment        = "prod"
  name               = "store-secrets"
  trusted_principals = { account = { account_ids = [local.account_id], require_mfa = true } }
  inline_policies    = { store-secrets = { json = module.api_settings.secret_writer_policy_json } }
}

module "share" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/ram?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "parameters"

  shares = {
    price-rules = {
      resource_arns = [module.api_settings.arns["price-rules"]]
      share_with    = [local.reporting_account]
    }
  }
}

module "batch_settings" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/ssm/parameter-store?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "batch"
  encryption  = "aws_key"
  secrets     = { mail-token = {} }
}
