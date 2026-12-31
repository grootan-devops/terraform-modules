data "aws_caller_identity" "current" {}

data "aws_partition" "current" {}

data "aws_region" "current" {}

locals {
  account_id = data.aws_caller_identity.current.account_id
  partition  = data.aws_partition.current.partition
  region     = data.aws_region.current.region
  log_groups = "/aws/vendedlogs/ses/${var.application}-${var.environment}-inbox"

  # messages has each mail that was taken, policy each one that was refused and why.
  records = { messages = "APPLICATION_LOGS", policy = "TRAFFIC_POLICY_DEBUG_LOGS" }
}

module "key" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application             = var.application
  environment             = var.environment
  name                    = "mail"
  deletion_window_in_days = var.protect ? 30 : 7

  key_policy_statements = {
    logs = {
      principals = { Service = ["logs.${local.region}.${data.aws_partition.current.dns_suffix}"] }
      actions    = ["kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey", "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey"]
      conditions = [{
        test     = "ArnLike"
        variable = "kms:EncryptionContext:aws:logs:arn"
        values   = ["arn:${local.partition}:logs:${local.region}:${local.account_id}:log-group:${local.log_groups}/*"]
      }]
    }
  }
}

module "inbox" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/ses/receiving?ref=<version>"

  application        = var.application
  environment        = var.environment
  name               = "inbox"
  kms_key_arn        = module.key.arn
  connection         = { type = "open" } # mail from the internet
  allowed_recipients = [for mailbox in var.mailboxes : "${mailbox}@${var.domain_name}"]

  rules = [
    {
      name       = "drop-forged"
      conditions = [{ property = "SPF", values = ["FAIL"] }, { property = "DKIM", values = ["FAIL"] }]
      actions    = [{ drop = true }]
    },
    {
      name = "store"
      actions = [
        { s3 = { bucket_arn = var.mails_bucket_arn, encrypted_bucket = { kms_key_arn = var.data_key_arn } }, on_failure = "drop" },
        { drop = true },
      ]
    },
  ]

  # The other two types go through module.export, to two places.
  mail_logs = { create = true, types = ["rules"], retention_in_days = var.log_retention_in_days }
  alarms    = { create = var.alarms, sns_topic_arn = var.alarm_topic_arn }
}

module "search" {
  source   = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/observability/cloudwatch/log-group?ref=<version>"
  for_each = local.records

  application       = var.application
  environment       = var.environment
  name              = "inbox-${each.key}"
  log_group_name    = "${local.log_groups}/${each.key}"
  retention_in_days = var.log_retention_in_days
  kms_key_arn       = module.key.arn

  producers = {
    delivery = {
      service         = "delivery.logs.amazonaws.com"
      source_accounts = [local.account_id]
      source_arns     = ["arn:${local.partition}:logs:${local.region}:${local.account_id}:*"]
    }
  }
}

# Each log goes to a log group for some days, where you search, and to the logs bucket for a long time.
module "export" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/observability/cloudwatch/export?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "inbox"

  log_sources = { for label, type in local.records : label => { resource_arn = module.inbox.arn, log_type = type } }

  log_destinations = merge(
    { for label in keys(local.records) : "${label}-search" => { arn = module.search[label].arn, output_format = "json" } },
    { for label in keys(local.records) : "${label}-archive" => { arn = "${var.logs_bucket_arn}/inbox/${label}", output_format = "json" } },
  )

  log_deliveries = merge(
    { for label in keys(local.records) : "${label}-search" => { source = label, destination = "${label}-search" } },
    { for label in keys(local.records) : "${label}-archive" => { source = label, destination = "${label}-archive", s3 = { suffix_path = "{yyyy}/{MM}/{dd}" } } },
  )

  depends_on = [module.search]
}

# From the MX record on, mail of the world arrives here.
module "address" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/route53/zone?ref=<version>"
  providers = { aws = aws, aws.us_east_1 = aws.us_east_1 }

  application   = var.application
  environment   = var.environment
  name          = "inbox"
  type          = "public"
  domain_name   = var.hosted_zone.name
  existing_zone = { id = var.hosted_zone.id }

  records = {
    for key, record in module.inbox.dns_records : key => {
      description = "Mail for the document inbox"
      name        = record.name
      type        = record.type
      ttl         = record.ttl
      values      = record.records
    } if var.receive_mail
  }
}
