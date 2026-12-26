data "aws_caller_identity" "current" {}

data "aws_partition" "current" {}

data "aws_region" "current" {}

locals {
  account_id = data.aws_caller_identity.current.account_id
  partition  = data.aws_partition.current.partition
  region     = data.aws_region.current.region
  base_name  = "${var.application}-${var.environment}"
}

module "key" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application             = var.application
  environment             = var.environment
  name                    = "app"
  deletion_window_in_days = var.protect ? 30 : 7

  service_principals = {
    schedules = {
      service         = "scheduler.amazonaws.com"
      actions         = ["kms:Decrypt", "kms:GenerateDataKey"]
      source_accounts = [local.account_id]
    }
    code = {
      service            = "lambda.amazonaws.com"
      actions            = ["kms:GenerateDataKey", "kms:Decrypt"]
      encryption_context = { "aws:lambda:FunctionArn" = "arn:${local.partition}:lambda:${local.region}:${local.account_id}:function:${local.base_name}-worker" }
    }
  }

  key_policy_statements = {
    logs = {
      principals = { Service = ["logs.${local.region}.${data.aws_partition.current.dns_suffix}"] }
      actions    = ["kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey", "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey"]
      conditions = [{
        test     = "ArnLike"
        variable = "kms:EncryptionContext:aws:logs:arn"
        values   = ["arn:${local.partition}:logs:${local.region}:${local.account_id}:log-group:/aws/lambda/${local.base_name}-*"]
      }]
    }
  }
}

module "worker" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/compute/lambda?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "worker"
  description = "Takes jobs from the queue."
  kms_key_arn = module.key.arn

  runtime     = var.worker.runtime
  memory_size = var.worker.memory_size
  timeout     = var.longest_job_seconds

  event_sources = {
    jobs = {
      type             = "sqs"
      arn              = var.jobs_queue.arn
      kms_key_arn      = var.data_key_arn
      enabled          = var.take_jobs
      batch_size       = 1
      max_concurrency  = var.worker.max_copies
      partial_failures = true
    }
  }

  environment_variables = merge(var.environment_variables, { RESULTS_BUCKET = var.results_bucket.name })
  inline_policies = {
    incoming = var.incoming_bucket.reader_policy_json
    results  = var.results_bucket.writer_policy_json
  }
  deployer = length(var.pipeline_role_arns) == 0 ? null : { principal_arns = var.pipeline_role_arns }

  logs    = { retention_in_days = var.log_retention_in_days }
  tracing = var.tracing
  alarms  = { create = var.alarms, sns_topic_arn = var.alarm_topic_arn }
}

module "schedules" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/eventbridge/scheduler?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "jobs"
  kms_key_arn = module.key.arn

  schedules = {
    for label, schedule in var.schedules : label => {
      expression = schedule.expression
      timezone   = schedule.timezone
      enabled    = var.run_schedules
      target     = { type = "sqs", arn = var.jobs_queue.arn, input = jsonencode({ job = label }), kms_key_arn = var.data_key_arn }
    }
  }

  alarms = { create = var.alarms && length(var.schedules) > 0, sns_topic_arn = var.alarm_topic_arn }
}
