data "aws_caller_identity" "current" {}

data "aws_partition" "current" {}

data "aws_region" "current" {}

locals {
  account_id = data.aws_caller_identity.current.account_id
  partition  = data.aws_partition.current.partition
  region     = data.aws_region.current.region
  base_name  = "${var.application}-${var.environment}"
  deployer   = length(var.pipeline_role_arns) == 0 ? null : { principal_arns = var.pipeline_role_arns }
}

module "key" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application             = var.application
  environment             = var.environment
  name                    = "app"
  deletion_window_in_days = var.protect ? 30 : 7

  service_principals = {
    for name in keys(var.functions) : name => {
      service            = "lambda.amazonaws.com"
      actions            = ["kms:GenerateDataKey", "kms:Decrypt"]
      encryption_context = { "aws:lambda:FunctionArn" = "arn:${local.partition}:lambda:${local.region}:${local.account_id}:function:${local.base_name}-${name}" }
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
          "arn:${local.partition}:logs:${local.region}:${local.account_id}:log-group:/aws/lambda/${local.base_name}-*",
          "arn:${local.partition}:logs:${local.region}:${local.account_id}:log-group:/aws/lambda-microvms/${local.base_name}-*",
        ]
      }]
    }
  }
}

# One small computer for each mail. It has no rights, and its security group has no way out.
module "checker" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/compute/lambda-microvm?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "checker"
  description = "Opens mails and attachments that nobody trusts."
  kms_key_arn = module.key.arn

  code    = { bucket = var.releases_bucket_name, key = var.checker_code, kms_key_arn = var.data_key_arn }
  network = { subnet_ids = var.subnet_ids, security_group_ids = [var.checker_security_group_id] }
  logs    = { create = true, retention_in_days = var.log_retention_in_days }
}

# It never opens a mail itself: it only carries bytes to the checker and back. It runs outside of the network, to reach the checker.
module "opener" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/compute/lambda?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "opener"
  description = "Lets the checker open each new mail, and keeps what is clean."
  kms_key_arn = module.key.arn

  runtime     = var.runtime
  memory_size = var.functions["opener"].memory_size
  timeout     = var.longest_run_seconds

  event_sources = {
    mails = {
      type             = "sqs"
      arn              = var.queues["mails"].arn
      kms_key_arn      = var.data_key_arn
      enabled          = var.take_jobs
      batch_size       = 1
      max_concurrency  = var.functions["opener"].max_copies
      partial_failures = true
    }
  }

  environment_variables = {
    CHECKER_RUN_PARAMETERS = module.checker.run_parameters
    DOCUMENTS_BUCKET       = var.documents_bucket.name
  }
  inline_policies = {
    mails     = var.mails_reader_policy_json
    documents = var.documents_bucket.writer_policy_json
    checker   = module.checker.runner_policy_json
  }
  deployer = local.deployer

  logs    = { retention_in_days = var.log_retention_in_days }
  tracing = var.tracing
  alarms  = { create = var.alarms, sns_topic_arn = var.alarm_topic_arn }
}

module "splitter" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/compute/lambda?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "splitter"
  description = "Makes a picture of each page of a document."
  kms_key_arn = module.key.arn

  runtime     = var.runtime
  memory_size = var.functions["splitter"].memory_size
  timeout     = var.longest_run_seconds

  event_sources = {
    documents = {
      type             = "sqs"
      arn              = var.queues["documents"].arn
      kms_key_arn      = var.data_key_arn
      enabled          = var.take_jobs
      batch_size       = 1
      max_concurrency  = var.functions["splitter"].max_copies
      partial_failures = true
    }
  }

  network = { subnet_ids = var.subnet_ids, security_group_ids = [var.functions_security_group_id] }
  file_system = {
    arn                = var.file_access_point_arns["checked"]
    path               = "/mnt/checked"
    read_only          = true
    bucket_arn         = var.documents_bucket.arn
    bucket_kms_key_arn = var.data_key_arn
  }

  environment_variables = {
    CHECKED_FOLDER  = "/mnt/checked"
    SCRATCH_BUCKET  = var.scratch_bucket.name
    PAGES_QUEUE_URL = var.queues["pages"].url
  }
  inline_policies = {
    scratch = var.scratch_bucket.writer_policy_json
    pages   = var.queues["pages"].producer_policy_json
  }
  deployer = local.deployer

  logs    = { retention_in_days = var.log_retention_in_days }
  tracing = var.tracing
  alarms  = { create = var.alarms, sns_topic_arn = var.alarm_topic_arn }
}

module "reader" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/compute/lambda?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "reader"
  description = "Reads the text of one page."
  kms_key_arn = module.key.arn

  runtime     = var.runtime
  memory_size = var.functions["reader"].memory_size
  timeout     = var.longest_run_seconds

  event_sources = {
    pages = {
      type             = "sqs"
      arn              = var.queues["pages"].arn
      kms_key_arn      = var.data_key_arn
      enabled          = var.take_jobs
      batch_size       = 1
      max_concurrency  = var.functions["reader"].max_copies
      partial_failures = true
    }
  }

  network = { subnet_ids = var.subnet_ids, security_group_ids = [var.functions_security_group_id] }
  file_system = {
    arn  = var.file_access_point_arns["results"]
    path = "/mnt/results"
  }

  environment_variables = {
    RESULTS_FOLDER = "/mnt/results"
    SCRATCH_BUCKET = var.scratch_bucket.name
  }
  inline_policies = {
    scratch = var.scratch_bucket.reader_policy_json
  }
  deployer = local.deployer

  logs    = { retention_in_days = var.log_retention_in_days }
  tracing = var.tracing
  alarms  = { create = var.alarms, sns_topic_arn = var.alarm_topic_arn }
}
