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
  alias  = "frankfurt"
  region = "eu-central-1"
}

locals {
  account_id = "111122223333"
  region     = "us-east-1"
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "sessions"

  key_policy_statements = {
    cloudwatch-logs = {
      principals = { Service = ["logs.${local.region}.amazonaws.com"] }
      actions    = ["kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey", "kms:DescribeKey"]
      conditions = [{ test = "ArnLike", variable = "kms:EncryptionContext:aws:logs:arn", values = ["arn:aws:logs:${local.region}:${local.account_id}:log-group:/aws/ssm/platform-prod-account/*"] }]
    }
  }
}

module "session_files" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/standard?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "sessions"
  kms_key_arn = module.kms.arn
  retention   = { delete_after_days = 90 }
}

module "ssm_settings" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/account-settings/ssm?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "account"
  tags        = { Team = "platform" }
  encryption  = "customer_key"
  kms_key_arn = module.kms.arn

  public_document_sharing           = "block"
  parameter_store_default_tier      = "Intelligent-Tiering"
  parameter_store_higher_throughput = false
  automation_adaptive_concurrency   = true

  default_patch_baselines = { AMAZON_LINUX_2023 = "pb-0123456789abcdef0" }

  default_host_management = {
    managed_policy_arns      = ["arn:aws:iam::aws:policy/CloudWatchAgentServerPolicy"]
    permissions_boundary_arn = "arn:aws:iam::${local.account_id}:policy/servers"
  }

  session_manager = {
    idle_minutes = 15
    max_minutes  = 120
    run_as_user  = "ops"
    output       = { bucket_name = module.session_files.id, prefix = "sessions/", kms_key_arn = module.kms.arn }
  }

  session_access = {
    orders   = { Application = "shop" }
    database = { Application = "shop", Role = "database" }
  }

  session_logs    = { create = true, retention_in_days = 3 }
  automation_logs = { create = true, retention_in_days = 3 }
}

module "runbook_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = "platform"
  environment      = "prod"
  name             = "runbooks"
  trusted_services = ["ssm.amazonaws.com"]
  trust_conditions = { "ssm.amazonaws.com" = { source_accounts = [local.account_id] } }
  inline_policies  = { logs = { json = module.ssm_settings.automation_log_policy_json } }
}

module "orders_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application        = "platform"
  environment        = "prod"
  name               = "orders-sessions"
  trusted_principals = { account = { account_ids = [local.account_id], require_mfa = true } }
  inline_policies    = { sessions = { json = module.ssm_settings.session_user_policies_json["orders"] } }
}

module "ssm_settings_frankfurt" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/account-settings/ssm?ref=<version>"
  providers = { aws = aws.frankfurt }

  application = "platform"
  environment = "prod"
  name        = "account"
}
