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
  account_id      = "111122223333"
  region          = "eu-central-1"
  organization_id = "o-a1b2c3d4e5"
  chat_unit_id    = "ou-ab12-cdefgh34"
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "assistant"

  service_principals = {
    alarms = {
      service         = "cloudwatch.amazonaws.com"
      actions         = ["kms:Decrypt", "kms:GenerateDataKey"]
      source_accounts = [local.account_id]
    }
  }

  key_policy_statements = {
    ChatUnitUsesGuardrail = {
      principals = { AWS = ["*"] }
      actions    = ["kms:Decrypt"]
      conditions = [
        { test = "StringEquals", variable = "aws:PrincipalOrgID", values = [local.organization_id] },
        { test = "ForAnyValue:StringLike", variable = "aws:PrincipalOrgPaths", values = ["${local.organization_id}/*/${local.chat_unit_id}/*"] },
      ]
    }
  }
}

module "alerts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "assistant-alerts"
  kms_key_arn = module.kms.arn

  publishers = {
    alarms = "arn:aws:cloudwatch:${local.region}:${local.account_id}:alarm:shop-prod-*"
  }
}

module "assistant" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/ai/bedrock?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "assistant"
  tags        = { Team = "shop" }
  encryption  = "customer_key"
  kms_key_arn = module.kms.arn

  guardrail = {
    name                   = "shop-prod-chat"
    description            = "Rules for the chat of the shop"
    blocked_input_message  = "Sorry, I cannot help with that. Ask me about your order or our products."
    blocked_output_message = "Sorry, I cannot show this answer."
    tier                   = "STANDARD"
    cross_region           = { profile = "eu.guardrail.v1:0", regions = ["eu-central-1", "eu-north-1", "eu-west-1", "eu-west-3"] }

    content_filters = {
      INSULTS       = { strength = "MEDIUM", output_strength = "HIGH" }
      MISCONDUCT    = { input = "detect", output = "block" }
      PROMPT_ATTACK = { strength = "HIGH" }
      SEXUAL        = { content = ["TEXT", "IMAGE"] }
      VIOLENCE      = { content = ["TEXT", "IMAGE"] }
    }

    denied_topics = {
      "Legal advice" = {
        definition = "Opinions about a contract, a dispute or the rights of a person."
        examples   = ["Can I sue the shop?", "Is this contract valid?"]
      }
    }

    blocked_words = { words = ["project falcon", "falcon"], input = "off", output = "block" }
    profanity     = { input = "detect", output = "block" }

    personal_data = {
      CREDIT_DEBIT_CARD_NUMBER = {}
      EMAIL                    = { input = "mask", output = "mask" }
      PASSWORD                 = { input = "block", output = "mask" }
    }

    patterns = {
      customer-number = { regex = "\\bCU-[0-9]{8}\\b", description = "Customer number of the shop", input = "off", output = "mask" }
    }

    grounding_check     = { grounding = 0.7, relevance = 0.6 }
    publish_version     = true
    version_description = "Reviewed by the shop team"
  }

  models = {
    chat = {
      model_arn   = "arn:aws:bedrock:${local.region}:${local.account_id}:inference-profile/eu.amazon.nova-2-lite-v1:0"
      description = "Answers in the chat"
      tags        = { CostCenter = "chat" }
    }

    search = {
      model_arn = "arn:aws:bedrock:${local.region}::foundation-model/amazon.titan-embed-text-v2:0"
    }
  }

  shared_with              = { organization_id = local.organization_id, unit_ids = [local.chat_unit_id] }
  share_guardrail_profiles = true

  alarms = {
    create        = true
    sns_topic_arn = module.alerts.arn
    disabled      = ["client_errors"]
    thresholds    = { interventions = 100, latency = 2000 }
  }
}

module "chat_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = "shop"
  environment      = "prod"
  name             = "chat"
  trusted_services = ["lambda.amazonaws.com"]

  inline_policies = {
    use-guardrail = { json = module.assistant.guardrail_policy_json }

    use-model = {
      json = jsonencode({
        Version = "2012-10-17"
        Statement = [{
          Effect   = "Allow"
          Action   = ["bedrock:InvokeModel", "bedrock:InvokeModelWithResponseStream"]
          Resource = module.assistant.model_invoke_arns["chat"]
        }]
      })
    }
  }
}

module "reports" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/ai/bedrock?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "reports"
  guardrail   = null

  models = {
    summary = { model_arn = "arn:aws:bedrock:${local.region}:${local.account_id}:inference-profile/eu.amazon.nova-2-lite-v1:0" }
  }
}

output "chat_settings" {
  description = "Give them to the app: the model ID and the guardrail for the Converse API."
  value = {
    model_id          = module.assistant.model_arns["chat"]
    guardrail_id      = module.assistant.id
    guardrail_version = module.assistant.guardrail_version
  }
}
