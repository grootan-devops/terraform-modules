module "log_group" {
  source   = "../../observability/cloudwatch/log-group"
  for_each = var.logs.create ? { central = "", local = ".local" } : {}

  application       = var.application
  environment       = var.environment
  name              = "${var.name}-lambda-web"
  tags              = var.tags
  log_group_name    = "${local.log_group_name}${each.value}"
  encryption        = var.encryption
  kms_key_arn       = var.kms_key_arn
  retention_in_days = var.logs.retention_in_days
}

resource "aws_cloudwatch_log_group" "other_region" {
  for_each = var.logs.create ? local.other_regions : []

  region            = each.key
  name              = "${local.log_group_name}.local"
  retention_in_days = var.logs.retention_in_days
  kms_key_id        = var.kms_key_arn == null ? null : replace(var.kms_key_arn, ":${local.region}:", ":${each.key}:")
  tags              = merge(local.tags, { Name = "${local.log_group_name}.local" })
}
