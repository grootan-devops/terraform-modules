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
  alias  = "ireland"
  region = "eu-west-1"
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "ai-account"

  service_principals = {
    bedrock = {
      service         = "bedrock.amazonaws.com"
      actions         = ["kms:GenerateDataKey"]
      source_accounts = ["111122223333"]
      source_arns     = ["arn:aws:bedrock:us-east-1:111122223333:*"]
    }

    alarms = {
      service         = "cloudwatch.amazonaws.com"
      actions         = ["kms:Decrypt", "kms:GenerateDataKey"]
      source_accounts = ["111122223333"]
    }
  }

  key_policy_statements = {
    logs = {
      principals = { Service = ["logs.us-east-1.amazonaws.com"] }
      actions = [
        "kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey",
        "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey",
      ]
      conditions = [
        { test = "ArnLike", variable = "kms:EncryptionContext:aws:logs:arn", values = ["arn:aws:logs:us-east-1:111122223333:*"] },
      ]
    }

    token-vault = {
      principals = { AWS = ["*"] }
      actions    = ["kms:Encrypt", "kms:Decrypt", "kms:GenerateDataKeyWithoutPlaintext"]
      conditions = [
        { test = "StringEquals", variable = "kms:CallerAccount", values = ["111122223333"] },
        { test = "StringLike", variable = "kms:ViaService", values = ["bedrock-agentcore-identity.*.amazonaws.com"] },
        {
          test     = "ArnLike"
          variable = "kms:EncryptionContext:aws-crypto-ec:aws:bedrock-agentcore-identity:token-vault-arn"
          values   = ["arn:aws:bedrock-agentcore:us-east-1:111122223333:token-vault/default"]
        },
      ]
    }

    token-vault-describe = {
      principals = { AWS = ["*"] }
      actions    = ["kms:DescribeKey"]
      conditions = [
        { test = "StringEquals", variable = "kms:CallerAccount", values = ["111122223333"] },
        { test = "StringLike", variable = "kms:ViaService", values = ["bedrock-agentcore-identity.*.amazonaws.com"] },
      ]
    }
  }
}

module "alerts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "ai-alerts"
  kms_key_arn = module.kms.arn
  publishers  = { alarms = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:*" }
}

module "log_bucket" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/standard?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "ai-logs"
  kms_key_arn = module.kms.arn
  retention   = { delete_after_days = 30 }

  policy_statements = {
    BedrockLogs = {
      actions = ["s3:PutObject"]
      resource_suffixes = [
        "/calls/AWSLogs/111122223333/BedrockModelInvocationLogs/*",
        "/large/AWSLogs/111122223333/BedrockModelInvocationLogs/*",
      ]
      principals = [{ type = "Service", identifiers = ["bedrock.amazonaws.com"] }]
      conditions = [
        { test = "StringEquals", variable = "aws:SourceAccount", values = ["111122223333"] },
        { test = "ArnLike", variable = "aws:SourceArn", values = ["arn:aws:bedrock:us-east-1:111122223333:*"] },
      ]
    }
  }
}

module "bedrock_account_settings" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/account-settings/bedrock?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "ai"
  tags        = { Team = "platform" }

  encryption             = "customer_key"
  kms_key_arn            = module.kms.arn
  manage_token_vault_key = true

  use_case = {
    company_name    = "Example Corp"
    company_website = "https://www.example.com"
    intended_users  = "both"
    industry        = "Other"
    other_industry  = "Museums"
    description     = "Answers for visitors, and summaries of documents for our staff."
  }

  model_agreements = {
    "anthropic.claude-haiku-4-5-20251001-v1:0" = { accept_terms = true }
  }

  invocation_logs = {
    create            = true
    types             = ["text", "image"]
    cloudwatch        = true
    retention_in_days = 7
    large_data_bucket = { name = module.log_bucket.ready.name, prefix = "large" }
    s3_bucket         = { name = module.log_bucket.ready.name, prefix = "calls" }
  }

  managed_policy_arns      = ["arn:aws:iam::111122223333:policy/platform-logs"]
  permissions_boundary_arn = "arn:aws:iam::111122223333:policy/platform-boundary"

  enforced_guardrail = {
    arn             = "arn:aws:bedrock:us-east-1:111122223333:guardrail/a1b2c3d4e5"
    version         = "1"
    system_prompts  = "SELECTIVE"
    messages        = "COMPREHENSIVE"
    included_models = []
    excluded_models = ["amazon.titan-embed-text-v2:0"]
  }

  alarms = {
    create        = true
    sns_topic_arn = module.alerts.arn
    disabled      = ["large_data_delivery"]
    thresholds    = { s3_delivery = 5 }
  }
}

module "ireland_logs_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = "platform"
  environment      = "prod"
  name             = "ai-logs-ireland"
  trusted_services = ["bedrock.amazonaws.com"]

  trust_conditions = {
    "bedrock.amazonaws.com" = {
      source_accounts = ["111122223333"]
      source_arns     = ["arn:aws:bedrock:eu-west-1:111122223333:*"]
    }
  }

  inline_policies = {
    write-logs = {
      statements = {
        WriteLogs = {
          actions   = ["logs:CreateLogStream", "logs:PutLogEvents"]
          resources = ["arn:aws:logs:eu-west-1:111122223333:log-group:/aws/bedrock/platform-prod-ai/model-invocations:log-stream:aws/bedrock/modelinvocations"]
        }
      }
    }
  }
}

module "bedrock_account_settings_ireland" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/account-settings/bedrock?ref=<version>"
  providers = { aws = aws.ireland }

  application     = "platform"
  environment     = "prod"
  name            = "ai"
  encryption      = "aws_key"
  invocation_logs = { create = true }
  role            = { arn = module.ireland_logs_role.arn }
}
