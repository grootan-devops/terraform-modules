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
  alias  = "dr"
  region = "us-west-2"

  assume_role {
    role_arn = "arn:aws:iam::444455556666:role/terraform"
  }
}

locals {
  replication_role_arn = "arn:aws:iam::111122223333:role/shop-prod-lake-s3tables-replication-us-east-1"
  partner_role_arn     = "arn:aws:iam::444455556666:role/partner-analytics"
  topic_arn            = "arn:aws:sns:us-east-1:111122223333:shop-prod-lake-alerts"
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "lake"

  key_policy_statements = {
    s3tables-maintenance = {
      principals = { Service = ["maintenance.s3tables.amazonaws.com"] }
      actions    = ["kms:Decrypt", "kms:GenerateDataKey"]
      conditions = [
        { test = "StringLike", variable = "kms:EncryptionContext:aws:s3:arn", values = ["arn:aws:s3tables:us-east-1:111122223333:bucket/shop-prod-lake/*"] },
      ]
    }

    s3tables-putrows = {
      principals = { Service = ["putrows.s3tables.amazonaws.com"] }
      actions    = ["kms:Decrypt", "kms:GenerateDataKey"]
      conditions = [
        { test = "StringLike", variable = "kms:EncryptionContext:aws:s3:arn", values = ["arn:aws:s3tables:us-east-1:111122223333:bucket/shop-prod-lake/table/*"] },
      ]
    }

    partner = {
      principals = { AWS = ["arn:aws:iam::444455556666:root"] }
      actions    = ["kms:Decrypt", "kms:GenerateDataKey"]
      conditions = [
        { test = "ArnEquals", variable = "aws:PrincipalArn", values = [local.partner_role_arn] },
      ]
    }

    topic = {
      principals = { Service = ["events.amazonaws.com", "sns.amazonaws.com"] }
      actions    = ["kms:Decrypt", "kms:GenerateDataKey"]
      conditions = [
        { test = "StringEquals", variable = "kms:EncryptionContext:aws:sns:topicArn", values = [local.topic_arn] },
      ]
    }

    alarms = {
      principals = { Service = ["cloudwatch.amazonaws.com"] }
      actions    = ["kms:Decrypt", "kms:GenerateDataKey"]
      conditions = [
        { test = "StringEquals", variable = "aws:SourceAccount", values = ["111122223333"] },
      ]
    }
  }
}

module "payments_kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "payments"

  key_policy_statements = {
    s3tables-maintenance = {
      principals = { Service = ["maintenance.s3tables.amazonaws.com"] }
      actions    = ["kms:Decrypt", "kms:GenerateDataKey"]
      conditions = [
        { test = "StringLike", variable = "kms:EncryptionContext:aws:s3:arn", values = ["arn:aws:s3tables:us-east-1:111122223333:bucket/shop-prod-lake/*"] },
      ]
    }
  }
}

module "dr_kms" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"
  providers = { aws = aws.dr }

  application = "shop"
  environment = "prod"
  name        = "lake-dr"

  key_policy_statements = {
    s3tables-maintenance = {
      principals = { Service = ["maintenance.s3tables.amazonaws.com"] }
      actions    = ["kms:Decrypt", "kms:GenerateDataKey"]
      conditions = [
        { test = "StringLike", variable = "kms:EncryptionContext:aws:s3:arn", values = ["arn:aws:s3tables:us-west-2:444455556666:bucket/shop-prod-lake-dr/*"] },
      ]
    }

    replication = {
      principals = { AWS = ["arn:aws:iam::111122223333:root"] }
      actions    = ["kms:Decrypt", "kms:Encrypt", "kms:GenerateDataKey"]
      conditions = [
        { test = "ArnEquals", variable = "aws:PrincipalArn", values = [local.replication_role_arn] },
      ]
    }
  }
}

module "alerts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "lake-alerts"
  kms_key_arn = module.kms.arn
  publishers  = { alarms = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:*" }

  policy_statements = {
    EventBridge = {
      actions            = ["SNS:Publish"]
      service_principals = ["events.amazonaws.com"]
      conditions         = [{ test = "StringEquals", variable = "aws:SourceAccount", values = ["111122223333"] }]
    }
  }
}

module "lake_dr" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/table?ref=<version>"
  providers = { aws = aws.dr }

  application = "shop"
  environment = "prod"
  name        = "lake-dr"
  kms_key_arn = module.dr_kms.arn

  replication_sources = {
    main = { role_arn = local.replication_role_arn }
  }
}

module "lake" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/table?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "lake"
  tags        = { Team = "data" }

  encryption    = "customer_key"
  kms_key_arn   = module.kms.arn
  force_destroy = false

  unreferenced_file_removal = {
    enabled           = true
    unreferenced_days = 3
    noncurrent_days   = 10
  }

  namespaces = {
    sales = {}
    web   = { name = "web_events" }
  }

  tables = {
    orders = {
      namespace = "sales"
      schema = [
        { name = "order_id", type = "long", required = true },
        { name = "placed_at", type = "timestamptz", required = true },
        { name = "total", type = "decimal(12,2)" },
      ]
      properties = { "write.parquet.compression-codec" = "zstd" }

      compaction          = { enabled = true, target_file_size_mb = 256 }
      snapshot_management = { enabled = true, min_snapshots_to_keep = 3, max_snapshot_age_hours = 168 }

      policy_statements = {
        Partner = {
          principals = [local.partner_role_arn]
          actions    = ["s3tables:GetTable", "s3tables:GetTableData", "s3tables:GetTableMetadataLocation"]
          conditions = [{ test = "StringEquals", variable = "aws:PrincipalAccount", values = ["444455556666"] }]
        }
      }

      tags = { Data = "orders" }
    }

    clicks = {
      namespace = "web"
      name      = "page_views"
      schema = [
        { name = "viewed_at", type = "timestamp", required = true },
        { name = "url", type = "string", required = true },
      ]
      putrows = true
    }

    payments = {
      namespace    = "sales"
      encryption   = "customer_key"
      kms_key_arn  = module.payments_kms.arn
      replicate_to = ["dr", "audit"]
    }
  }

  policy_statements = {
    PartnerBrowse = {
      principals = [local.partner_role_arn]
      actions    = ["s3tables:GetNamespace", "s3tables:GetTableBucket", "s3tables:ListNamespaces", "s3tables:ListTables"]
    }
  }

  replication = {
    destinations = {
      dr = {
        table_bucket_arn = module.lake_dr.arn
        kms_key_arn      = module.dr_kms.arn
        all_tables       = true
      }
      audit = {
        table_bucket_arn = "arn:aws:s3tables:us-east-1:111122223333:bucket/shop-prod-audit"
      }
    }
    managed_policy_arns      = ["arn:aws:iam::111122223333:policy/shop-prod-replication-extra"]
    permissions_boundary_arn = "arn:aws:iam::111122223333:policy/shop-prod-boundary"
  }

  alarms = {
    create        = true
    sns_topic_arn = module.alerts.arn
    thresholds    = { clicks_commit_blocked = 1 }
  }

  alerts = {
    changes = {
      sns_topic_arn = module.alerts.arn
    }
    commits = {
      sns_topic_arn = module.alerts.arn
      events        = ["UpdateTableMetadataLocation"]
      enabled       = false
    }
  }
}

module "returns" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/table?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "returns"

  existing_table_bucket = { arn = module.lake.arn }
  kms_key_arn           = module.kms.arn

  namespaces = { support = {} }

  tables = {
    returns = {
      namespace = module.lake.namespaces["sales"]
      schema = [
        { name = "return_id", type = "uuid", required = true },
        { name = "order_id", type = "long", required = true },
      ]
    }
    tickets = {
      namespace = "support"
    }
  }
}

module "reader_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = "shop"
  environment      = "prod"
  name             = "lake-reports"
  trusted_services = ["lambda.amazonaws.com"]

  inline_policies = {
    read-tables = { json = module.lake.reader_policy_json }
  }
}

module "writer_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = "shop"
  environment      = "prod"
  name             = "lake-etl"
  trusted_services = ["glue.amazonaws.com"]

  inline_policies = {
    write-tables = { json = module.lake.writer_policy_json }
  }
}
