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
  region = "eu-west-1"
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "registry"
  service_principals = {
    events = {
      service            = "events.amazonaws.com"
      actions            = ["kms:GenerateDataKey", "kms:Decrypt"]
      encryption_context = { "aws:sns:topicArn" = "arn:aws:sns:eu-west-1:111122223333:platform-prod-registry-alerts" }
    }
  }
}

module "alerts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "registry-alerts"
  kms_key_arn = module.kms.arn

  policy_statements = {
    EventBridge = {
      actions            = ["SNS:Publish"]
      service_principals = ["events.amazonaws.com"]
      conditions         = [{ test = "StringEquals", variable = "aws:SourceAccount", values = ["111122223333"] }]
    }
  }
}

module "ecr_settings" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/account-settings/ecr?ref=<version>"

  application     = "platform"
  environment     = "prod"
  name            = "registry"
  tags            = { Team = "platform" }
  blob_mounting   = true
  ignore_pulls_by = { scanner = "arn:aws:iam::111122223333:role/image-scanner" }

  scanning = {
    type            = "ENHANCED"
    scan_on_push    = ["*"]
    continuous_scan = ["shop-prod-*"]
  }

  replication = {
    spare   = { regions = ["us-east-1"], prefixes = ["shop-prod-"] }
    partner = { accounts = { "444455556666" = ["eu-west-1"] }, prefixes = ["base/"] }
  }

  replicate_from = {
    "555566667777" = { prefixes = ["tools/"] }
  }

  registry_statements = {
    PullThroughCache = {
      principal_arns = ["arn:aws:iam::111122223333:role/shop-prod-nodes"]
      actions        = ["ecr:BatchImportUpstreamImage", "ecr:CreateRepository"]
      prefixes       = ["docker-hub/"]
    }
  }

  signing = {
    shop  = { repositories = ["shop-prod-*"], valid_months = 24, other_accounts = ["444455556666"] }
    tools = { profile = { arn = "arn:aws:signer:eu-west-1:555566667777:/signing-profiles/platform_tools" }, repositories = ["tools/*"] }
  }

  alerts = {
    cache  = { sns_topic_arn = module.alerts.arn, events = ["cache_failed"] }
    copies = { sns_topic_arn = module.alerts.arn, events = ["image_replicated"], enabled = false }
  }
}

module "pipeline_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = "shop"
  environment      = "prod"
  name             = "image-pipeline"
  trusted_services = ["codebuild.amazonaws.com"]
  inline_policies  = { sign = { json = module.ecr_settings.signing_policy_json["shop"] } }
}
