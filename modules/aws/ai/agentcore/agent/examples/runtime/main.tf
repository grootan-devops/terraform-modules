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
  region = "eu-central-1"
}

locals {
  account_id = "111122223333"
  region     = "eu-central-1"
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "reports"
}

module "crm_key" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/secrets-manager?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "crm-api-key"
  description = "JSON with the field api_key. Write the value by hand."
  kms_key_arn = module.kms.arn
}

module "reports_agent" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/ai/agentcore/agent?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "reports"
  kms_key_arn = module.kms.arn
  type        = "runtime"

  runtime = {
    image_uri       = "${local.account_id}.dkr.ecr.${local.region}.amazonaws.com/shop-reports:1.4.0"
    protocol        = "a2a"
    request_headers = ["X-Amzn-Bedrock-AgentCore-Runtime-Custom-Tenant"]
  }

  model                 = { id = "eu.anthropic.claude-sonnet-5-5" }
  memory                = { strategies = { facts = { type = "semantic" } } }
  code_interpreter      = {}
  gateways              = { tools = { arn = "arn:aws:bedrock-agentcore:${local.region}:${local.account_id}:gateway/shop-prod-tools-a1b2c3d4e5" } }
  api_keys              = { crm = { secret_arn = module.crm_key.arn, kms_key_arn = module.kms.arn } }
  environment_variables = { LOG_LEVEL = "info" }
  endpoints             = { live = { version = 1 } }
  shared_with           = { portal = { role_arn = "arn:aws:iam::444455556666:role/partner-prod-portal" } }
}

module "scheduler_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = "shop"
  environment      = "prod"
  name             = "nightly-reports"
  trusted_services = ["lambda.amazonaws.com"]
  inline_policies  = { ask-agent = { json = module.reports_agent.invoke_policy_json } }
}
