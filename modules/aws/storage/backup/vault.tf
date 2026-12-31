resource "aws_backup_vault" "this" {
  count = var.existing_vault == null ? 1 : 0

  name          = local.new_vault_name
  kms_key_arn   = var.encryption == "customer_key" ? data.aws_kms_key.this[0].arn : null
  force_destroy = var.force_delete
  tags          = local.tags
}

resource "aws_backup_vault_policy" "this" {
  count = var.existing_vault == null && (var.stop_manual_deletion && !var.force_delete || length(var.accept_copies_from) > 0) ? 1 : 0

  backup_vault_name = aws_backup_vault.this[0].name
  policy            = jsonencode({ Version = "2012-10-17", Statement = local.vault_statements })
}

resource "aws_backup_vault_lock_configuration" "this" {
  count = var.lock == null ? 0 : 1

  backup_vault_name   = aws_backup_vault.this[0].name
  min_retention_days  = var.lock.min_days
  max_retention_days  = var.lock.max_days
  changeable_for_days = var.lock.mode == "compliance" ? var.lock.grace_days : null
}

resource "aws_backup_logically_air_gapped_vault" "this" {
  count = var.air_gapped_vault == null ? 0 : 1

  name               = length("${local.rendered_name}-air-gapped") > 50 ? "${substr("${local.rendered_name}-air-gapped", 0, 44)}-${substr(md5("${local.rendered_name}-air-gapped"), 0, 5)}" : "${local.rendered_name}-air-gapped"
  min_retention_days = var.air_gapped_vault.min_days
  max_retention_days = var.air_gapped_vault.max_days
  encryption_key_arn = one(var.air_gapped_vault.kms_key[*].arn)
  tags               = merge(local.tags, { Name = "${local.rendered_name}-air-gapped" })
}
