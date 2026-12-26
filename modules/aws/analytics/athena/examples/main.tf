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

  application = "shop"
  environment = "prod"
  name        = "analytics"

  service_principals = {
    athena = {
      service         = "encryption.athena.amazonaws.com"
      actions         = ["kms:Decrypt", "kms:DescribeKey", "kms:GenerateDataKey"]
      source_accounts = ["111122223333"]
      source_arns     = ["arn:aws:athena:eu-west-1:111122223333:workgroup/shop-prod-*"]
    }
    alarms = {
      service         = "cloudwatch.amazonaws.com"
      actions         = ["kms:Decrypt", "kms:GenerateDataKey"]
      source_accounts = ["111122223333"]
    }
  }

  key_policy_statements = {
    s3tables-maintenance = {
      principals = { Service = ["maintenance.s3tables.amazonaws.com"] }
      actions    = ["kms:Decrypt", "kms:GenerateDataKey"]
      conditions = [
        { test = "StringLike", variable = "kms:EncryptionContext:aws:s3:arn", values = ["arn:aws:s3tables:eu-west-1:111122223333:bucket/shop-prod-lake/*"] },
      ]
    }

    alerts-topic = {
      principals = { Service = ["events.amazonaws.com"] }
      actions    = ["kms:Decrypt", "kms:GenerateDataKey"]
      conditions = [
        { test = "StringEquals", variable = "kms:EncryptionContext:aws:sns:topicArn", values = ["arn:aws:sns:eu-west-1:111122223333:shop-prod-analytics"] },
      ]
    }
  }
}

module "lake" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/table?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "lake"
  kms_key_arn = module.kms.arn
  namespaces  = { gold = {} }
}

module "results" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/standard?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "query-results"
  kms_key_arn = module.kms.arn
  versioning  = false
  retention   = { delete_after_days = 30 }
}

module "alerts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "analytics"
  kms_key_arn = module.kms.arn
  publishers  = { alarms = "arn:aws:cloudwatch:eu-west-1:111122223333:alarm:*" }

  policy_statements = {
    EventBridge = {
      actions            = ["SNS:Publish"]
      service_principals = ["events.amazonaws.com"]
      conditions         = [{ test = "StringEquals", variable = "aws:SourceAccount", values = ["111122223333"] }]
    }
  }
}

module "analyst_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application        = "shop"
  environment        = "prod"
  name               = "analyst"
  trusted_principals = { people = { arns = ["arn:aws:iam::111122223333:role/people"] } }
  inline_policies    = { query = { json = module.athena.user_policy_json } }
}

module "pipeline_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = "shop"
  environment      = "prod"
  name             = "pipeline"
  trusted_services = ["states.amazonaws.com"]
  trust_conditions = { "states.amazonaws.com" = { source_accounts = ["111122223333"] } }
  inline_policies  = { query = { json = module.athena.writer_policy_json } }
}

module "studio_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = "shop"
  environment      = "prod"
  name             = "athena-studio"
  trusted_services = ["athena.amazonaws.com"]
}

module "athena" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/analytics/athena?ref=<version>"

  application    = "shop"
  environment    = "prod"
  name           = "analysts"
  tags           = { Team = "data" }
  enabled        = true
  force_destroy  = false
  encryption     = "customer_key"
  kms_key_arn    = module.kms.arn
  max_scan_gb    = 50
  engine_version = "AUTO"
  requester_pays = false

  saved_queries = {
    "daily sales" = {
      database    = "sales"
      query       = "SELECT day, sum(amount) AS amount FROM orders GROUP BY day ORDER BY day DESC LIMIT 30"
      description = "Sales of the last 30 days."
    }
  }

  prepared_statements = {
    orders_of_customer = {
      query       = "SELECT * FROM sales.orders WHERE customer_id = ?"
      description = "All orders of one customer."
    }
  }

  data_catalogs = {
    lake    = { glue_catalog_id = "111122223333:s3tablescatalog/shop-prod-lake", description = "Short name of the table bucket." }
    partner = { glue_catalog_id = "444455556666" }
    crm     = { function_arn = "arn:aws:lambda:eu-west-1:111122223333:function:athena-crm" }
  }

  access = {
    databases = {
      sales   = { name = "sales", tables = ["orders", "stg_*"] }
      partner = { name = "prices", account_id = "444455556666" }
    }
    table_buckets = {
      lake = { arn = module.lake.arn, namespaces = ["gold"], kms_key_arn = module.kms.arn }
    }
    buckets = {
      sales = { arn = "arn:aws:s3:::shop-prod-sales", prefix = "orders/", kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/1e5c4d8f-9a2b-4c3d-8e4f-6a7b8c9d0e1f" }
    }
  }

  capacity = { dpus = 24, other_workgroups = ["shop-prod-reports"] }

  alarms = {
    create        = true
    sns_topic_arn = module.alerts.arn
    disabled      = ["queue_seconds"]
    thresholds    = { failed_queries = 20, scanned_gb = 1000 }
  }

  alerts = {
    stopped = { sns_topic_arn = module.alerts.arn, events = ["cancelled"], enabled = true }
  }
}

module "athena_studio" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/analytics/athena?ref=<version>"

  application    = "shop"
  environment    = "prod"
  name           = "studio"
  encryption     = "aws_key"
  engine_version = "Athena engine version 3"

  results = {
    bucket_arn = module.results.ready.arn
    prefix     = "studio/"
    account_id = "111122223333"
  }

  identity_center = {
    instance_arn  = "arn:aws:sso:::instance/ssoins-1234567890abcdef"
    role          = { arn = module.studio_role.arn }
    access_grants = true
  }

  access = {
    table_buckets  = { lake = { arn = module.lake.arn } }
    lake_formation = true
  }
}
