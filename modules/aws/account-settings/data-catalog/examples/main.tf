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

locals {
  account_id = "111122223333"
  topic_arn  = "arn:aws:sns:eu-west-1:111122223333:platform-prod-catalog"
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "catalog"

  service_principals = {
    events = {
      service            = "events.amazonaws.com"
      actions            = ["kms:GenerateDataKey", "kms:Decrypt"]
      encryption_context = { "aws:sns:topicArn" = local.topic_arn }
    }
  }
}

module "password_key" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "connection-passwords"
}

module "data_admin" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application        = "platform"
  environment        = "prod"
  name               = "data-admin"
  trusted_principals = { account = { account_ids = [local.account_id], require_mfa = true } }
}

module "alerts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "catalog"
  kms_key_arn = module.kms.arn

  policy_statements = {
    EventBridge = {
      actions            = ["SNS:Publish"]
      service_principals = ["events.amazonaws.com"]
      conditions         = [{ test = "StringEquals", variable = "aws:SourceAccount", values = [local.account_id] }]
    }
  }
}

module "data_catalog" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/account-settings/data-catalog?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "catalog"
  tags        = { Team = "data" }

  encryption   = "customer_key"
  kms_key_arn  = module.kms.arn
  password_key = { arn = module.password_key.arn }

  encryption_role = {
    create                   = true
    managed_policy_arns      = []
    permissions_boundary_arn = "arn:aws:iam::111122223333:policy/platform-boundary"
  }

  lake_formation = {
    admins                    = [module.data_admin.arn, "arn:aws:iam::111122223333:role/terraform"]
    read_only_admins          = ["arn:aws:iam::111122223333:role/auditor"]
    default_access            = "lake_formation"
    cross_account_version     = 4
    full_table_access_engines = false
    log_query_roles           = true
    trusted_account_ids       = ["444455556666"]

    data_filtering = {
      account_ids        = [local.account_id]
      session_tag_values = ["Amazon EMR"]
    }
  }

  identity_center = { instance_arn = "arn:aws:sso:::instance/ssoins-1234567890abcdef" }

  catalog_access = {
    reports = { principal_arns = ["arn:aws:iam::444455556666:root"], databases = ["gold_*"] }
    partner = { principal_arns = ["arn:aws:iam::777788889999:role/loader"], databases = ["partner"], write = true }
  }

  zero_etl = {
    orders = {
      source_arns   = ["arn:aws:dynamodb:eu-west-1:111122223333:table/shop-prod-orders"]
      table_buckets = ["shop-prod-lake"]
    }
    sales = {
      source_arns = ["arn:aws:glue:eu-west-1:111122223333:connection/salesforce"]
      databases   = ["shop_prod_lake_landing"]
    }
  }

  alerts = {
    security = {
      sns_topic_arn = module.alerts.arn
      events        = ["encryption", "lake_formation", "sharing"]
      enabled       = true
    }
  }
}
