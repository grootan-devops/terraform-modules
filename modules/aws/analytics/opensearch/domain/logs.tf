module "logs" {
  source   = "../../../observability/cloudwatch/log-group"
  for_each = local.logs

  application       = var.application
  environment       = var.environment
  name              = "${var.name}-opensearch-${replace(each.key, "_", "-")}"
  tags              = var.tags
  log_group_name    = "/aws/opensearch/${local.domain_name}/${replace(each.key, "_", "-")}"
  encryption        = var.encryption
  kms_key_arn       = var.kms_key_arn
  retention_in_days = var.logs.retention_in_days

  producers = {
    opensearch = {
      service         = "es.amazonaws.com"
      source_accounts = [local.account_id]
      source_arns     = [local.domain_arn]
    }
  }
}
