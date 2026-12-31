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
  code      = "s3://shop-prod-code/lake"
  files     = "s3://${module.files.name}"
  topic_arn = "arn:aws:sns:eu-west-1:111122223333:shop-prod-lake"
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "lake"

  key_policy_statements = {
    logs = {
      principals = { Service = ["logs.eu-west-1.amazonaws.com"] }
      actions    = ["kms:Decrypt", "kms:DescribeKey", "kms:Encrypt", "kms:GenerateDataKey", "kms:GenerateDataKeyWithoutPlaintext", "kms:ReEncryptFrom", "kms:ReEncryptTo"]
      conditions = [
        { test = "ArnLike", variable = "kms:EncryptionContext:aws:logs:arn", values = ["arn:aws:logs:eu-west-1:111122223333:log-group:/aws/glue/shop-prod-lake/*"] },
      ]
    }

    s3tables-maintenance = {
      principals = { Service = ["maintenance.s3tables.amazonaws.com"] }
      actions    = ["kms:Decrypt", "kms:GenerateDataKey"]
      conditions = [
        { test = "StringLike", variable = "kms:EncryptionContext:aws:s3:arn", values = ["arn:aws:s3tables:eu-west-1:111122223333:bucket/shop-prod-lake/*"] },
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

module "orders" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/dynamodb?ref=<version>"

  application   = "shop"
  environment   = "prod"
  name          = "orders"
  kms_key_arn   = module.kms.arn
  partition_key = { name = "id" }

  policy_statements = {
    GlueZeroEtl = {
      actions    = ["dynamodb:DescribeExport", "dynamodb:DescribeTable", "dynamodb:ExportTableToPointInTime"]
      principals = [{ type = "Service", identifiers = ["glue.amazonaws.com"] }]
      conditions = [
        { test = "StringEquals", variable = "aws:SourceAccount", values = ["111122223333"] },
        { test = "ArnLike", variable = "aws:SourceArn", values = ["arn:aws:glue:eu-west-1:111122223333:integration:*"] },
      ]
    }
  }
}

module "catalog" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/account-settings/data-catalog?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "catalog"
  kms_key_arn = module.kms.arn

  zero_etl = {
    orders = { source_arns = [module.orders.arn], table_buckets = [module.lake.name] }
    crm    = { source_arns = ["arn:aws:glue:eu-west-1:111122223333:connection/salesforce"], databases = ["shop_prod_lake_crm"] }
  }
}

module "files" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/standard?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "lake-files"
  kms_key_arn = module.kms.arn
}

module "lake" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/table?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "lake"
  kms_key_arn = module.kms.arn

  namespaces = {
    bronze = {}
    silver = {}
    gold   = {}
  }
}

module "s3_account" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/account-settings/s3?ref=<version>"

  application       = "platform"
  environment       = "prod"
  name              = "s3"
  s3_tables_catalog = { create = true }
}

module "alerts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "lake"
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

module "glue" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/analytics/glue?ref=<version>"

  application           = "shop"
  environment           = "prod"
  name                  = "lake"
  tags                  = { Team = "data" }
  encryption            = "customer_key"
  kms_key_arn           = module.kms.arn
  log_retention_in_days = 30

  databases = {
    landing = { description = "Files as they arrived", location = "${local.files}/landing/" }
    crm     = { description = "Copy of Salesforce", location = "${local.files}/crm/" }
  }

  linked_databases = {
    sales = { account_id = "444455556666", database = "sales_gold" }
  }

  tables = {
    orders = {
      database       = "landing"
      name           = "orders_json"
      description    = "Orders of the shop, one folder for each day"
      format         = "json"
      location       = "${local.files}/landing/orders/"
      columns        = [{ name = "id", type = "string", comment = "Number of the order" }, { name = "total", type = "decimal(12,2)" }]
      partition_keys = [{ name = "day", type = "string" }]
      properties = {
        "projection.enabled"    = "true"
        "projection.day.type"   = "date"
        "projection.day.format" = "yyyy-MM-dd"
        "projection.day.range"  = "2026-01-01,NOW"
      }
      serde_parameters = { "ignore.malformed.json" = "true" }
    }

    audit = {
      database     = "landing"
      location     = "${local.files}/audit/"
      columns      = [{ name = "job", type = "string", required = true }, { name = "ended_at", type = "timestamptz" }]
      partition_by = [{ column = "ended_at", transform = "month" }]
      sort_by      = [{ column = "job", direction = "asc", nulls = "last" }]
      key_columns  = ["job"]
      properties   = { "write.parquet.compression-codec" = "zstd" }
      kms_key      = { arn = module.kms.arn }

      optimize = {
        enabled        = true
        snapshot_days  = 7
        keep_snapshots = 3
        orphan_days    = 7
        every_hours    = 48
        compaction     = { strategy = "sort", min_files = 50, min_deletes = 10 }
      }
    }
  }

  optimizer_role = {
    managed_policy_arns      = []
    permissions_boundary_arn = "arn:aws:iam::111122223333:policy/platform-boundary"
  }

  connections = {
    shop-db = {
      type        = "JDBC"
      description = "The database of the shop"
      url         = "jdbc:postgresql://shop.cluster-abc.eu-west-1.rds.amazonaws.com:5432/shop"
      secret      = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:shop-prod-db-a1b2c3" }
      network = {
        subnet_id          = "subnet-0123456789abcdef0"
        availability_zone  = "eu-west-1a"
        security_group_ids = ["sg-0123456789abcdef0"]
      }
    }

    files-network = {
      type = "NETWORK"
      network = {
        subnet_id          = "subnet-0123456789abcdef0"
        availability_zone  = "eu-west-1a"
        security_group_ids = ["sg-0123456789abcdef0"]
      }
    }

    warehouse = {
      type       = "SNOWFLAKE"
      secret     = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:shop-prod-snowflake-a1b2c3" }
      properties = { sfUrl = "example.snowflakecomputing.com" }
    }
  }

  crawlers = {
    shop-db = {
      database         = "landing"
      description      = "Tables of the shop database"
      schedule         = "cron(0 1 * * ? *)"
      table_prefix     = "shop_"
      on_change        = "update"
      on_delete        = "log"
      new_folders_only = false
      jdbc             = [{ connection = "shop-db", path = "shop/public/%", exclude = ["tmp_*"], metadata = ["COMMENTS"] }]
    }

    partner-files = {
      database = "landing"
      s3       = [{ path = "${local.files}/landing/partner/", exclude = ["**.tmp"], sample_size = 10 }]
    }
  }

  jobs = {
    bronze = {
      description     = "Reads the landed files and the database, adds the load date"
      script          = "${local.code}/bronze.py"
      bookmarks       = true
      timeout_minutes = 60
      connections     = ["shop-db"]
      temp_folder     = "${local.files}/temp/bronze/"

      access = {
        read_s3        = ["${module.files.arn}/landing/"]
        read_databases = ["landing", "sales"]
        table_buckets  = { lake = { arn = module.lake.arn, write = ["bronze"] } }
      }
    }

    silver = {
      description        = "Cleans, removes duplicates and checks the quality. Bad rows go to quarantine"
      script             = "${local.code}/silver.py"
      workers            = 10
      retries            = 1
      late_after_minutes = 45
      python_modules     = ["pandera==0.27.0"]
      python_files       = ["${local.code}/shared.zip"]

      arguments = {
        "--quarantine" = "${local.files}/quarantine/"
        "--rules"      = "shop-prod-lake-orders"
      }

      fixed_arguments = { "--environment" = "prod" }

      access = {
        write_s3      = ["${module.files.arn}/quarantine/"]
        table_buckets = { lake = { arn = module.lake.arn, read = ["bronze"], write = ["silver"] } }
      }

      managed_policy_arns      = []
      permissions_boundary_arn = "arn:aws:iam::111122223333:policy/platform-boundary"
    }

    gold = {
      description     = "Joins and sums up for the business"
      script          = "${local.code}/gold.py"
      flex            = true
      queue           = true
      workers         = 5
      worker_type     = "G.1X"
      glue_version    = "6.1"
      auto_scaling    = true
      concurrent_runs = 1
      table_format    = "iceberg"
      spark_conf      = { "spark.sql.shuffle.partitions" = "50" }
      spark_ui_folder = "${local.files}/spark/"

      access = {
        table_buckets = { lake = { arn = module.lake.arn, read = ["silver"], write = ["gold"] } }
      }
    }

    clicks = {
      description        = "Live clicks into bronze"
      type               = "streaming"
      script             = "${local.code}/clicks.py"
      worker_type        = "G.025X"
      workers            = 2
      maintenance_window = "Sun:3"
      jars               = ["${local.code}/connector.jar"]

      access = {
        stream_arns   = ["arn:aws:kinesis:eu-west-1:111122223333:stream/shop-prod-clicks"]
        write_s3      = ["${module.files.arn}/checkpoints/clicks/"]
        table_buckets = { lake = { arn = module.lake.arn, write = ["bronze"] } }

        statements = {
          TellTheShop = {
            actions   = ["events:PutEvents"]
            resources = ["arn:aws:events:eu-west-1:111122223333:event-bus/shop"]
          }
        }
      }
    }
  }

  zero_etl = {
    lake = {
      table_bucket = { arn = module.lake.arn }
      sources      = { orders = { dynamodb_table = { arn = module.orders.arn }, description = "Orders of the shop", every_minutes = 60 } }
    }

    crm = {
      database                 = "crm"
      network_connection       = "files-network"
      kms_key_arns             = [module.kms.arn]
      managed_policy_arns      = []
      permissions_boundary_arn = "arn:aws:iam::111122223333:policy/platform-boundary"

      sources = {
        accounts = { connection = "salesforce", data_filter = "include: Account", every_minutes = 240 }
        history  = { connection = "salesforce", data_filter = "include: Order", once = true }
      }
    }
  }

  zero_etl_source_role = {
    managed_policy_arns      = ["arn:aws:iam::111122223333:policy/read-salesforce-secret"]
    permissions_boundary_arn = "arn:aws:iam::111122223333:policy/platform-boundary"
  }

  quality_rules = {
    orders = {
      description = "Rules for clean orders"
      rules       = "Rules = [ IsComplete \"id\", IsUnique \"id\", ColumnValues \"total\" >= 0 ]"
    }

    landed = {
      rules = "Rules = [ RowCount > 0 ]"
      table = { database = "landing", name = "orders_json" }
    }
  }

  workflows = {
    nightly = { description = "Bronze, silver and gold", concurrent_runs = 1, properties = { source = "shop" } }
  }

  triggers = {
    start  = { workflow = "nightly", schedule = "cron(0 2 * * ? *)", jobs = ["bronze"] }
    silver = { workflow = "nightly", after = { jobs = ["bronze"] }, jobs = ["silver"] }
    gold   = { workflow = "nightly", after = { jobs = ["silver"] }, jobs = ["gold"], arguments = { "--full" = "false" } }
  }

  schemas = {
    click = {
      format        = "JSON"
      compatibility = "BACKWARD"
      description   = "One click in the shop"
      definition    = jsonencode({ "$schema" = "http://json-schema.org/draft-07/schema#", type = "object", properties = { url = { type = "string" } } })
    }
  }

  alarms = {
    create        = true
    sns_topic_arn = module.alerts.arn
    disabled      = ["gold_failed"]
    thresholds    = { silver_memory = 85, clicks_batch_time = 60000 }
  }

  alerts = {
    data-team = {
      sns_topic_arn = module.alerts.arn
      events        = ["job_failed", "job_timeout", "job_late", "crawler_failed", "quality_failed"]
      enabled       = true
    }
  }

  depends_on = [module.catalog]
}
