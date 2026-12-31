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

provider "aws" {
  alias  = "production"
  region = "us-east-1"

  assume_role {
    role_arn = "arn:aws:iam::444455556666:role/terraform"
  }
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "security"
  environment = "prod"
  name        = "alerts"

  key_policy_statements = {
    logs = {
      principals = { Service = ["logs.us-east-1.amazonaws.com"] }
      actions = [
        "kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey",
        "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey",
      ]
      conditions = [
        { test = "ArnLike", variable = "kms:EncryptionContext:aws:logs:arn", values = ["arn:aws:logs:us-east-1:111122223333:log-group:/aws/vendedlogs/security-hub/security-prod-hub/findings"] },
      ]
    }
  }

  service_principals = {
    events = {
      service            = "events.amazonaws.com"
      actions            = ["kms:Decrypt", "kms:GenerateDataKey"]
      encryption_context = { "aws:sns:topicArn" = "arn:aws:sns:us-east-1:111122223333:security-prod-findings" }
    }
  }
}

module "alerts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "security"
  environment = "prod"
  name        = "findings"
  kms_key_arn = module.kms.arn

  policy_statements = {
    EventBridge = {
      actions            = ["SNS:Publish"]
      service_principals = ["events.amazonaws.com"]
      conditions         = [{ test = "StringEquals", variable = "aws:SourceAccount", values = ["111122223333"] }]
    }
  }
}

module "security_hub" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/security-hub?ref=<version>"

  application = "security"
  environment = "prod"
  name        = "hub"
  tags        = { Team = "security" }

  enabled     = true
  plan        = "free"
  aggregation = { mode = "SPECIFIED_REGIONS", regions = ["eu-west-1"] }

  automation_rules = {
    guardduty-low = {
      description = "Hides low GuardDuty findings."
      order       = 1
      enabled     = true
      update      = { status_id = 3, comment = "Low findings are accepted." }
      criteria_json = jsonencode({
        CompositeOperator = "AND"
        CompositeFilters = [{
          Operator = "AND"
          StringFilters = [
            { FieldName = "metadata.product.name", Filter = { Comparison = "EQUALS", Value = "GuardDuty" } },
            { FieldName = "severity", Filter = { Comparison = "EQUALS", Value = "Low" } },
          ]
        }]
      })
    }

    critical-ticket = {
      description          = "Opens a ticket for critical findings."
      order                = 2
      ticket_connector_arn = "arn:aws:securityhub:us-east-1:111122223333:connectorv2/a1b2c3d4-5678-90ab-cdef-111122223333"
      criteria_json = jsonencode({
        CompositeOperator = "AND"
        CompositeFilters = [{
          StringFilters = [{ FieldName = "severity", Filter = { Comparison = "EQUALS", Value = "Critical" } }]
        }]
      })
    }
  }

  alerts = {
    critical = {
      sns_topic_arn = module.alerts.arn
    }

    payments = {
      sns_topic_arn = module.alerts.arn
      severities    = ["High", "Critical"]
      account_ids   = ["444455556666"]
      products      = ["GuardDuty"]
      enabled       = true
    }
  }

  finding_logs = { create = true, retention_in_days = 30 }
  encryption   = "customer_key"
  kms_key_arn  = module.kms.arn
}

output "arn" {
  description = "ARN of Security Hub."
  value       = module.security_hub.arn
}

output "alert_rule_arns" {
  description = "ARN of the EventBridge rule of each alert."
  value       = module.security_hub.alert_rule_arns
}

module "security_hub_production" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/security-hub?ref=<version>"
  providers = { aws = aws.production }

  application = "security"
  environment = "prod"
  name        = "hub"

  plan             = "essentials"
  network_scanning = true
}
