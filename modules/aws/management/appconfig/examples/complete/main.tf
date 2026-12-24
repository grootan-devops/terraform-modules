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

variable "partner_login_version" {
  description = "Version ID of the secret partner-login. null until you stored its value, so nothing is deployed before."
  type        = string
  default     = null
}

variable "prices_version" {
  description = "Version ID of the file prices.json. null until you uploaded it, so nothing is deployed before."
  type        = string
  default     = null
}

locals {
  account_id      = "111122223333"
  region          = "us-east-1"
  topic_arn       = "arn:aws:sns:${local.region}:${local.account_id}:shop-prod-settings-alerts"
  alarm_prefix    = "arn:aws:cloudwatch:${local.region}:${local.account_id}:alarm"
  function_prefix = "arn:aws:lambda:${local.region}:${local.account_id}:function"
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "settings"

  service_principals = {
    events = {
      service            = "events.amazonaws.com"
      actions            = ["kms:GenerateDataKey", "kms:Decrypt"]
      encryption_context = { "aws:sns:topicArn" = local.topic_arn }
    }

    appconfig = {
      service            = "appconfig.amazonaws.com"
      actions            = ["kms:GenerateDataKey", "kms:Decrypt"]
      encryption_context = { "aws:sns:topicArn" = local.topic_arn }
    }
  }
}

module "source_kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "settings-sources"
}

module "alerts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "settings-alerts"
  kms_key_arn = module.kms.arn

  policy_statements = {
    Deployments = {
      actions            = ["SNS:Publish"]
      service_principals = ["appconfig.amazonaws.com", "events.amazonaws.com"]
      conditions         = [{ test = "StringEquals", variable = "aws:SourceAccount", values = [local.account_id] }]
    }
  }
}

module "partner_login" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/secrets-manager?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "partner-login"
  kms_key_arn = module.source_kms.arn
}

module "settings" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/management/appconfig?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "settings"
  description = "Feature flags and settings of the shop."
  tags        = { Team = "orders" }
  encryption  = "customer_key"
  kms_key_arn = module.kms.arn

  old_kms_key_arns = ["arn:aws:kms:${local.region}:${local.account_id}:key/1a2b3c4d-1a2b-4c3d-8e4f-1a2b3c4d5e6f"]

  environments = {
    web = {
      description = "The website."
      rollback_alarm_arns = [
        "${local.alarm_prefix}:shop-prod-web-errors",
        "${local.alarm_prefix}:shop-prod-web-latency",
      ]
    }

    workers = {}
  }

  strategies = {
    careful = {
      description      = "20 percent every 2 minutes, then 10 minutes to look."
      duration_minutes = 10
      growth_type      = "LINEAR"
      growth_percent   = 20
      bake_minutes     = 10
    }
  }

  profiles = {
    limits = {
      description = "Limits of the basket."
      type        = "freeform"

      hosted = {
        content       = jsonencode({ max_items = 50, currencies = ["EUR", "USD"] })
        content_type  = "application/json"
        version_label = "2026-12-a"
      }

      json_schema = jsonencode({
        "$schema"  = "http://json-schema.org/draft-04/schema#"
        type       = "object"
        required   = ["max_items"]
        properties = { max_items = { type = "integer", minimum = 1 }, currencies = { type = "array" } }
      })

      validator_function = { arn = "${local.function_prefix}:check-settings:live" }

      deploy_to = {
        web     = { strategy = "careful" }
        workers = { strategy = "AppConfig.AllAtOnce" }
      }
    }

    flags = {
      description = "Flags that the product team changes in the console."
      type        = "feature_flags"

      hosted = {
        content = jsonencode({
          version = "1"
          flags   = { new-checkout = { name = "New checkout" } }
          values  = { new-checkout = { enabled = false } }
        })
        changed_by_hand = true
      }

      deploy_to = {
        web = {}
      }
    }

    prices = {
      s3        = { bucket_arn = "arn:aws:s3:::shop-prod-settings", key = "prices.json" }
      deploy_to = { for environment in ["web"] : environment => { strategy = "careful", version = var.prices_version } if var.prices_version != null }
    }

    opening-hours = {
      parameter = { arn = "arn:aws:ssm:${local.region}:${local.account_id}:parameter/shop/prod/opening-hours" }
      deploy_to = { workers = { version = "1" } }
    }

    partner-login = {
      secret    = { arn = module.partner_login.arn }
      deploy_to = { for environment in ["workers"] : environment => { version = var.partner_login_version } if var.partner_login_version != null }
    }
  }

  extensions = {
    backup = {
      description = "Saves each new version in a bucket and tells the team when it is live."
      functions   = { PRE_START_DEPLOYMENT = "${local.function_prefix}:save-settings" }
      notify      = { ON_DEPLOYMENT_COMPLETE = module.alerts.arn }
      parameters  = { bucket = "shop-prod-settings-backup" }
      attach_to   = ["environment/web", "profile/limits"]
    }

    jobs = {
      arn        = "arn:aws:appconfig:${local.region}::extension/AWS.AppConfig.DeploymentNotificationsToSns/1"
      parameters = { topicArn = module.alerts.arn }
      attach_to  = ["environment/workers"]
    }
  }

  roles = {
    retrieval = {
      kms_key_arns             = [module.source_kms.arn]
      managed_policy_arns      = ["arn:aws:iam::${local.account_id}:policy/read-more-settings"]
      permissions_boundary_arn = "arn:aws:iam::${local.account_id}:policy/workload-boundary"
    }

    monitor   = { role = { arn = "arn:aws:iam::${local.account_id}:role/appconfig-alarms" } }
    extension = { permissions_boundary_arn = "arn:aws:iam::${local.account_id}:policy/workload-boundary" }
  }

  alerts = {
    rollbacks = {
      sns_topic_arn = module.alerts.arn
      events        = ["rolled_back"]
      enabled       = true
    }

    web = {
      sns_topic_arn = module.alerts.arn
      events        = ["completed", "started"]
      environments  = ["web"]
    }
  }
}

module "web_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = "shop"
  environment      = "prod"
  name             = "web"
  trusted_services = ["ecs-tasks.amazonaws.com"]

  inline_policies = {
    read-settings = { json = module.settings.reader_policy_json["web"] }
  }
}

output "ids" {
  description = "For the AppConfig agent and the AWS CLI. Names work too."
  value = {
    application  = module.settings.id
    environments = module.settings.environment_ids
    profiles     = module.settings.profile_ids
  }
}
