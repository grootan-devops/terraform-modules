data "aws_caller_identity" "current" {}

data "aws_partition" "current" {}

data "aws_region" "current" {}

locals {
  account_id = data.aws_caller_identity.current.account_id
  partition  = data.aws_partition.current.partition
  region     = data.aws_region.current.region
}

module "key" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application             = var.application
  environment             = var.environment
  name                    = "data"
  deletion_window_in_days = var.protect_data ? 30 : 7

  service_principals = {
    new_files = {
      service         = "s3.amazonaws.com"
      actions         = ["kms:GenerateDataKey", "kms:Decrypt"]
      source_accounts = [local.account_id]
    }
  }

  key_policy_statements = {
    log_delivery = {
      principals = { Service = ["delivery.logs.amazonaws.com"] }
      actions    = ["kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey", "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey"]
      conditions = [
        { test = "StringEquals", variable = "aws:SourceAccount", values = [local.account_id] },
        { test = "ArnLike", variable = "aws:SourceArn", values = ["arn:${local.partition}:logs:${local.region}:${local.account_id}:delivery-source:*"] },
      ]
    }
  }
}

# Whole mails, as they came in. Treat each one as dangerous.
module "mails" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/standard?ref=<version>"

  application   = var.application
  environment   = var.environment
  name          = "mails"
  kms_key_arn   = module.key.arn
  force_destroy = !var.protect_data
  retention     = { delete_after_days = var.mail_days, delete_old_versions_after_days = 1 }
  notifications = { queues = { mails = { arn = module.mails_queue.ready_arn } } }
}

module "mails_queue" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sqs?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "mails"
  kms_key_arn = module.key.arn
  producers   = { mails = module.mails.arn }

  visibility_timeout_seconds = 6 * var.longest_run_seconds

  alarms = { create = var.alarms, sns_topic_arn = var.alarm_topic_arn }
}

# checked/ has what the checker let through, results/ what the functions read in it.
module "documents" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/standard?ref=<version>"

  application   = var.application
  environment   = var.environment
  name          = "documents"
  kms_key_arn   = module.key.arn
  force_destroy = !var.protect_data
  retention     = { delete_old_versions_after_days = var.old_file_versions_days }

  # The file system hears of new objects through EventBridge.
  notifications = {
    eventbridge = true
    queues      = { checked = { arn = module.documents_queue.ready_arn, prefix = "checked/" } }
  }
}

module "documents_queue" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sqs?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "documents"
  kms_key_arn = module.key.arn
  producers   = { documents = module.documents.arn }

  visibility_timeout_seconds = 6 * var.longest_run_seconds
  delay_seconds              = 30 # The file system sees a new object a little later than the queue.

  alarms = { create = var.alarms, sns_topic_arn = var.alarm_topic_arn }
}

module "pages_queue" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sqs?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "pages"
  kms_key_arn = module.key.arn

  visibility_timeout_seconds = 6 * var.longest_run_seconds

  alarms = { create = var.alarms, sns_topic_arn = var.alarm_topic_arn }
}

module "files" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/files?ref=<version>"

  application        = var.application
  environment        = var.environment
  name               = "documents"
  bucket_arn         = module.documents.ready.arn
  kms_key_arn        = module.key.arn
  subnets            = var.subnet_ids_by_zone
  security_group_ids = [var.files_security_group_id]
  cache              = { unused_days = var.file_cache_days }

  access_points = {
    checked = {}
    results = {}
  }

  alarms = { create = var.alarms, sns_topic_arn = var.alarm_topic_arn }
}

# Pictures of single pages. The splitter can make them again, so one zone and one day are enough.
module "scratch" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/express?ref=<version>"

  application   = var.application
  environment   = var.environment
  name          = "scratch"
  zone_id       = var.scratch_zone_id
  kms_key_arn   = module.key.arn
  force_destroy = true
  retention     = { delete_after_days = 1, abort_uploads_after_days = 1 }
  alarms        = { create = var.alarms, sns_topic_arn = var.alarm_topic_arn }
}

# The code of the checker, which Lambda builds into an image.
module "releases" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/standard?ref=<version>"

  application   = var.application
  environment   = var.environment
  name          = "releases"
  kms_key_arn   = module.key.arn
  force_destroy = !var.protect_data
  retention     = { delete_old_versions_after_days = var.old_file_versions_days }
}

# The long-term place for logs. It stays when the mail layer goes.
module "logs" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/standard?ref=<version>"

  application   = var.application
  environment   = var.environment
  name          = "logs"
  kms_key_arn   = module.key.arn
  force_destroy = !var.protect_data
  retention     = { delete_after_days = var.log_archive_days }
  log_delivery  = ["cloudwatch_delivery"]
}
