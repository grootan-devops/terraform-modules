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
  analysts_group = "arn:aws:identitystore:::group/a1b2c3d4-5678-90ab-cdef-1234567890ab"
  table_bucket   = "arn:aws:s3tables:eu-west-1:111122223333:bucket/shop-prod-lake"
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "lake"
}

module "bucket" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/standard?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "lake"
  kms_key_arn = module.kms.arn
}

module "data_catalog" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/account-settings/data-catalog?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "catalog"
  kms_key_arn = module.kms.arn

  lake_formation = {
    admins                = ["arn:aws:iam::111122223333:role/terraform"]
    default_access        = "iam"
    cross_account_version = 4
  }
}

module "etl_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = "shop"
  environment      = "prod"
  name             = "etl"
  trusted_services = ["glue.amazonaws.com"]

  inline_policies = {
    ask-lake-formation = { json = module.data_access.user_policy_json }
  }
}

module "analyst_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application        = "shop"
  environment        = "prod"
  name               = "analysts"
  trusted_principals = { company = { account_ids = ["111122223333"] } }

  inline_policies = {
    ask-lake-formation = { json = module.data_access.user_policy_json }
  }
}

module "data_access" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/analytics/lake-formation?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "lake"
  tags        = { Team = "data" }

  locations = {
    files = {
      bucket_arn   = module.bucket.arn
      prefix       = "lake/"
      hybrid       = true
      write        = true
      kms_key_arns = [module.kms.arn]
      creators     = { etl = module.etl_role.arn }
    }
  }

  database_creators = { etl = module.etl_role.arn }

  location_role = {
    managed_policy_arns      = []
    permissions_boundary_arn = "arn:aws:iam::111122223333:policy/platform-boundary"
  }

  data_tags = {
    layer   = ["bronze", "silver", "gold"]
    privacy = ["open", "personal"]
  }

  tagged = {
    bronze          = { database = "shop_prod_bronze", tags = { layer = "bronze", privacy = "personal" } }
    gold            = { database = "shop_prod_gold", tags = { layer = "gold", privacy = "open" } }
    customer-emails = { database = "shop_prod_gold", table = "customers", columns = ["email"], tags = { privacy = "personal" } }
    lake-gold       = { database = "gold", table_bucket_arn = local.table_bucket, tags = { layer = "gold", privacy = "open" } }
  }

  grants = {
    company-gold = {
      to        = { analysts = local.analysts_group }
      data_tags = { layer = ["gold"], privacy = ["open"] }
      access    = "read"
    }

    etl-bronze = {
      to       = { etl = module.etl_role.arn }
      database = "shop_prod_bronze"
      access   = "create_tables"
      opt_in   = true
    }

    etl-bronze-tables = {
      to         = { etl = module.etl_role.arn }
      database   = "shop_prod_bronze"
      all_tables = true
      access     = "write"
      opt_in     = true
    }

    customers-without-email = {
      to              = { analysts = module.analyst_role.arn }
      database        = "shop_prod_gold"
      tables          = ["customers"]
      without_columns = ["email"]
      opt_in          = true
    }

    german-orders = {
      to       = { analysts = module.analyst_role.arn }
      database = "shop_prod_gold"
      tables   = ["orders"]
      columns  = ["id", "country", "total"]
      rows     = "country = 'DE'"
      opt_in   = true
    }

    lake-sales = {
      to               = { analysts = module.analyst_role.arn }
      database         = "gold"
      tables           = ["sales"]
      table_bucket_arn = local.table_bucket
      access           = "read"
    }

    partner = {
      to         = { partner = "444455556666" }
      database   = "shop_prod_partner"
      all_tables = true
      access     = "read"
      can_grant  = true
    }

    from-finance = {
      to         = { analysts = module.analyst_role.arn }
      database   = "finance_reports"
      tables     = ["budget"]
      account_id = "777788889999"
    }
  }

  depends_on = [module.data_catalog]
}
