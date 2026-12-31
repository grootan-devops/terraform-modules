data "aws_caller_identity" "current" {}

data "aws_partition" "current" {}

data "aws_region" "current" {}

locals {
  account_id = data.aws_caller_identity.current.account_id
  partition  = data.aws_partition.current.partition
  region     = data.aws_region.current.region
  base_name  = "${var.application}-${var.environment}"
  code       = "s3://${var.files_bucket.name}/code/glue"
  catalog    = "s3tablescatalog/${var.lake.name}"
  logs       = { retention_in_days = var.log_retention_in_days }
  alarms     = { create = var.alarms, sns_topic_arn = var.alarm_topic_arn }

  # Lake Formation says who sees which table, for people and programs alike. See the grants below.
  gold = { table_buckets = { lake = { arn = var.lake.arn, namespaces = ["gold"] } }, lake_formation = true }
}

module "key" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application             = var.application
  environment             = var.environment
  name                    = "reports"
  deletion_window_in_days = var.protect ? 30 : 7

  service_principals = {
    athena = {
      service         = "encryption.athena.amazonaws.com"
      actions         = ["kms:Decrypt", "kms:DescribeKey", "kms:GenerateDataKey"]
      source_accounts = [local.account_id]
      source_arns     = ["arn:${local.partition}:athena:${local.region}:${local.account_id}:workgroup/${local.base_name}-*"]
    }
    log-delivery = {
      service            = "delivery.logs.amazonaws.com"
      actions            = ["kms:Decrypt"]
      encryption_context = { SourceArn = "arn:${local.partition}:logs:${local.region}:${local.account_id}:*" }
    }
  }

  key_policy_statements = {
    logs = {
      principals = { Service = ["logs.${local.region}.${data.aws_partition.current.dns_suffix}"] }
      actions    = ["kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey", "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey"]
      conditions = [{
        test     = "ArnLike"
        variable = "kms:EncryptionContext:aws:logs:arn"
        values = [
          "arn:${local.partition}:logs:${local.region}:${local.account_id}:log-group:/aws/glue/${local.base_name}-*",
          "arn:${local.partition}:logs:${local.region}:${local.account_id}:log-group:/aws/lambda/${local.base_name}-*",
          "arn:${local.partition}:logs:${local.region}:${local.account_id}:log-group:/aws/redshift/${local.base_name}-*",
          "arn:${local.partition}:logs:${local.region}:${local.account_id}:log-group:/aws/vendedlogs/step-functions/${local.base_name}-*",
        ]
      }]
    }

    code = {
      principals = { Service = ["lambda.amazonaws.com"] }
      actions    = ["kms:GenerateDataKey", "kms:Decrypt"]
      conditions = [{
        test     = "ArnLike"
        variable = "kms:EncryptionContext:aws:lambda:FunctionArn"
        values   = ["arn:${local.partition}:lambda:${local.region}:${local.account_id}:function:${local.base_name}-*"]
      }]
    }
  }
}

module "jobs" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/analytics/glue?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "shop"
  kms_key_arn = module.key.arn

  jobs = {
    bronze = {
      description = "Reads new events and clicks of landing/ and adds the time of loading."
      script      = "${local.code}/bronze.py"
      arguments   = { "--landing" = "s3://${var.files_bucket.name}/landing/" }
      bookmarks   = true
      workers     = var.jobs.workers
      flex        = var.jobs.flex
      access = {
        read_s3        = ["${var.files_bucket.arn}/landing/"]
        table_buckets  = { lake = { arn = var.lake.arn, write = ["bronze"] } }
        kms_key_arns   = [var.data_key_arn]
        lake_formation = true
      }
    }
    silver = {
      description = "Makes clean rows of orders and clicks, and puts wrong ones aside."
      script      = "${local.code}/silver.py"
      arguments   = { "--quarantine" = "s3://${var.files_bucket.name}/quarantine/" }
      workers     = var.jobs.workers
      flex        = var.jobs.flex
      access = {
        write_s3       = ["${var.files_bucket.arn}/quarantine/"]
        table_buckets  = { lake = { arn = var.lake.arn, read = ["bronze"], write = ["silver"] } }
        kms_key_arns   = [var.data_key_arn]
        lake_formation = true
      }
    }
  }

  log_retention_in_days = var.log_retention_in_days
  alarms                = local.alarms
  alerts                = { problems = { sns_topic_arn = var.alarm_topic_arn } }
}

module "shop_queries" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/analytics/athena?ref=<version>"

  application   = var.application
  environment   = var.environment
  name          = "shop"
  kms_key_arn   = module.key.arn
  max_scan_gb   = 1
  force_destroy = !var.protect
  access        = local.gold
}

module "best_sellers" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/compute/lambda?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "best-sellers"
  description = "Brings the best sellers of yesterday to the home page."
  kms_key_arn = module.key.arn
  runtime     = var.functions.runtime
  memory_size = var.functions.memory_size
  timeout     = 300

  environment_variables = {
    WORKGROUP          = module.shop_queries.name
    CATALOG            = local.catalog
    BEST_SELLERS_TABLE = var.tables["best-sellers"].name
  }
  inline_policies = {
    query = module.shop_queries.user_policy_json
    table = var.tables["best-sellers"].writer_policy_json
  }

  deployer = length(var.pipeline_role_arns) == 0 ? null : { principal_arns = var.pipeline_role_arns }
  logs     = local.logs
  tracing  = var.tracing
  alarms   = local.alarms
}

module "nightly" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/analytics/pipeline?ref=<version>"

  application  = var.application
  environment  = var.environment
  name         = "nightly"
  kms_key_arn  = module.key.arn
  kms_key_arns = [var.alarm_key_arn]

  triggers = { night = { enabled = var.code_released, schedule = { expression = var.report_schedule, timezone = var.timezone } } }

  stages = [
    { name = "bronze", steps = { load = { glue_job = { name = module.jobs.job_names["bronze"] }, retries = 1 } } },
    { name = "silver", steps = { clean = { glue_job = { name = module.jobs.job_names["silver"] }, retries = 1 } } },
    { name = "gold", steps = { for label in keys(var.gold_queries) : label => { athena = { saved_query = label, catalog = local.catalog } } } },
    { name = "shop", steps = { best_sellers = { lambda = { arn = module.best_sellers.alias_arn }, retries = 2 } } },
    { name = "failed", run_on = "failure", steps = { tell = { sns = { topic_arn = var.alarm_topic_arn, subject = "The reports failed", message = "{% 'Stage ' & $error.stage & ': ' & $error.cause %}" } } } },
  ]

  # Athena writes into S3 Tables only with a workgroup that uses a key of AWS for its own results.
  query = {
    create        = true
    encryption    = "aws_key"
    max_scan_gb   = var.max_scan_gb
    force_destroy = !var.protect
    access        = { table_buckets = { lake = { arn = var.lake.arn, namespaces = ["silver", "gold"] } }, lake_formation = true }
    saved_queries = { for label, query in var.gold_queries : label => { database = "gold", query = replace(query, "{lake}", local.catalog) } }
  }

  execution_logs  = { create = true, level = "ERROR", retention_in_days = var.log_retention_in_days }
  tracing_enabled = var.tracing
  alarms          = local.alarms
}

module "analyst_queries" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/analytics/athena?ref=<version>"

  application   = var.application
  environment   = var.environment
  name          = "analysts"
  kms_key_arn   = module.key.arn
  max_scan_gb   = var.max_scan_gb
  force_destroy = !var.protect
  access        = { table_buckets = { lake = { arn = var.lake.arn, namespaces = ["silver", "gold"] } }, lake_formation = true }
  alarms        = local.alarms
}

module "analysts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"
  count  = length(var.analyst_role_arns) == 0 ? 0 : 1

  application        = var.application
  environment        = var.environment
  name               = "analysts-${local.region}"
  description        = "For people who ask questions about sales. They see no names and no mail addresses."
  trusted_principals = { company = { arns = values(var.analyst_role_arns) } }

  inline_policies = merge(
    { query = { json = module.analyst_queries.user_policy_json } },
    { for warehouse in module.finance : "finance" => { json = warehouse.client_policy_json } },
  )
}

module "data_access" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/analytics/lake-formation?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "lake"

  grants = merge(
    {
      bronze-new-tables = { to = { job = module.jobs.job_role_arns["bronze"] }, database = "bronze", table_bucket_arn = var.lake.arn, access = "create_tables" }
      bronze-load       = { to = { job = module.jobs.job_role_arns["bronze"] }, database = "bronze", all_tables = true, table_bucket_arn = var.lake.arn, access = "write" }
      silver-read       = { to = { job = module.jobs.job_role_arns["silver"] }, database = "bronze", all_tables = true, table_bucket_arn = var.lake.arn }
      silver-write      = { to = { job = module.jobs.job_role_arns["silver"] }, database = "silver", all_tables = true, table_bucket_arn = var.lake.arn, access = "write" }
      gold-read         = { to = { pipeline = module.nightly.role_arn }, database = "silver", all_tables = true, table_bucket_arn = var.lake.arn }
      gold-write        = { to = { pipeline = module.nightly.role_arn }, database = "gold", all_tables = true, table_bucket_arn = var.lake.arn, access = "write" }
      shop              = { to = { best-sellers = module.best_sellers.role_arn }, database = "gold", tables = ["best_sellers"], table_bucket_arn = var.lake.arn }
    },
    { for warehouse in module.finance : "finance" => { to = { warehouse = warehouse.data_role_arn }, database = "gold", all_tables = true, table_bucket_arn = var.lake.arn } },
    { for role in module.analysts : "analysts-gold" => { to = { analysts = role.arn }, database = "gold", all_tables = true, table_bucket_arn = var.lake.arn } },
    { for role in module.analysts : "analysts-orders" => { to = { analysts = role.arn }, database = "silver", tables = ["orders"], without_columns = var.personal_columns, table_bucket_arn = var.lake.arn } },
  )
}

module "finance" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/analytics/redshift?ref=<version>"
  count  = var.finance.create ? 1 : 0

  application        = var.application
  environment        = var.environment
  name               = "finance"
  kms_key_arn        = module.key.arn
  master_user        = { name = "dbadmin", secret_arn = var.secret_arns["finance"] }
  serverless         = { base_capacity = var.finance.base_capacity, max_capacity = var.finance.max_capacity }
  usage_limits       = { day = { type = "compute", amount = var.finance.unit_hours_per_day, period = "daily", action = "stop" } }
  subnet_ids         = var.subnet_ids["app"]
  security_group_ids = [var.security_group_ids["reports"]]
  data_access        = { table_buckets = { lake = { arn = var.lake.arn, read = ["gold"] } }, kms_key_arns = [var.data_key_arn], lake_formation = true }
  backup             = var.backup
  logs               = { create = true, types = ["connectionlog", "userlog"], retention_days = var.log_retention_in_days }
  alarms             = local.alarms
}
