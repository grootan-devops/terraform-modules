data "aws_caller_identity" "current" {}

data "aws_partition" "current" {}

data "aws_region" "current" {}

locals {
  account_id = data.aws_caller_identity.current.account_id
  partition  = data.aws_partition.current.partition
  region     = data.aws_region.current.region
  code       = "s3://${var.files.name}/code"
}

module "key" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application             = var.application
  environment             = var.environment
  name                    = "jobs"
  deletion_window_in_days = var.protect ? 30 : 7

  key_policy_statements = {
    logs = {
      principals = { Service = ["logs.${local.region}.${data.aws_partition.current.dns_suffix}"] }
      actions    = ["kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey", "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey"]
      conditions = [{
        test     = "ArnLike"
        variable = "kms:EncryptionContext:aws:logs:arn"
        values = [
          "arn:${local.partition}:logs:${local.region}:${local.account_id}:log-group:/aws/glue/${var.application}-${var.environment}-*",
          "arn:${local.partition}:logs:${local.region}:${local.account_id}:log-group:/aws/vendedlogs/step-functions/${var.application}-${var.environment}-*",
        ]
      }]
    }
  }

  service_principals = {
    log-delivery = {
      service            = "delivery.logs.amazonaws.com"
      actions            = ["kms:Decrypt"]
      encryption_context = { SourceArn = "arn:${local.partition}:logs:${local.region}:${local.account_id}:*" }
    }
  }
}

module "glue" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/analytics/glue?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "lake"
  kms_key_arn = module.key.arn

  jobs = {
    bronze = {
      description = "Reads new files of landing/ and adds the time of loading."
      script      = "${local.code}/bronze.py"
      bookmarks   = true
      workers     = var.jobs.workers
      flex        = var.jobs.flex
      access = {
        read_s3       = ["${var.files.arn}/landing/"]
        table_buckets = { lake = { arn = var.lake.arn, write = ["bronze"] } }
        kms_key_arns  = [var.data_key_arn]
      }
    }
    silver = {
      description = "Cleans the rows, removes copies and checks the quality."
      script      = "${local.code}/silver.py"
      arguments   = { "--quarantine" = "s3://${var.files.name}/quarantine/" }
      workers     = var.jobs.workers
      flex        = var.jobs.flex
      access = {
        write_s3      = ["${var.files.arn}/quarantine/"]
        table_buckets = { lake = { arn = var.lake.arn, read = ["bronze"], write = ["silver"] } }
        kms_key_arns  = [var.data_key_arn]
      }
    }
  }

  log_retention_in_days = var.log_retention_in_days
  alarms                = { create = var.alarms, sns_topic_arn = var.alarm_topic_arn }
  alerts                = { problems = { sns_topic_arn = var.alarm_topic_arn } }
}

module "pipeline" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/analytics/pipeline?ref=<version>"

  application  = var.application
  environment  = var.environment
  name         = "lake"
  kms_key_arn  = module.key.arn
  kms_key_arns = [var.data_key_arn]

  triggers = {
    nightly = { enabled = var.run_triggers, schedule = { expression = var.schedule.expression, timezone = var.schedule.timezone } }
  }

  stages = concat(
    [
      { name = "bronze", steps = { load = { glue_job = { name = module.glue.job_names["bronze"] }, retries = 1 } } },
      { name = "silver", steps = { clean = { glue_job = { name = module.glue.job_names["silver"] }, retries = 1 } } },
    ],
    length(var.gold_queries) == 0 ? [] : [
      { name = "gold", steps = { for label in keys(var.gold_queries) : label => { athena = { saved_query = label, catalog = "s3tablescatalog/${var.lake.name}" } } } },
    ],
    [
      { name = "failed", run_on = "failure", steps = { tell = { sns = { topic_arn = var.alarm_topic_arn, subject = "The data lake failed", message = "{% 'Stage ' & $error.stage & ': ' & $error.cause %}" } } } },
    ],
  )

  query = {
    create        = true
    encryption    = "aws_key"
    max_scan_gb   = var.max_scan_gb
    force_destroy = !var.protect
    access        = { table_buckets = { lake = { arn = var.lake.arn, namespaces = ["silver", "gold"], kms_key_arn = var.data_key_arn } } }
    saved_queries = { for label, query in var.gold_queries : label => { database = "gold", query = replace(query, "{lake}", "s3tablescatalog/${var.lake.name}") } }
  }

  execution_logs  = { create = true, level = "ERROR", retention_in_days = var.log_retention_in_days }
  tracing_enabled = var.tracing
  alarms          = { create = var.alarms, sns_topic_arn = var.alarm_topic_arn }
}
