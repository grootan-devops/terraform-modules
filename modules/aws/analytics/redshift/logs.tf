module "log_group" {
  source   = "../../observability/cloudwatch/log-group"
  for_each = local.log_types

  application       = var.application
  environment       = var.environment
  name              = "${var.name}-redshift-${each.key}"
  tags              = var.tags
  log_group_name    = "/aws/redshift/${local.is_cluster ? "cluster/" : ""}${local.warehouse_name}/${each.key}"
  encryption        = var.encryption
  kms_key_arn       = var.kms_key_arn
  retention_in_days = var.logs.retention_days
}

resource "aws_redshift_logging" "this" {
  count = local.is_cluster && var.logs.create ? 1 : 0

  cluster_identifier   = aws_redshift_cluster.this[0].cluster_identifier
  log_destination_type = "cloudwatch"
  log_exports          = local.log_types

  depends_on = [module.log_group]
}
