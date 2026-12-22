resource "aws_backup_vault" "this" {
  for_each = var.vault.create ? toset(["this"]) : toset([])

  name          = local.backup_name
  kms_key_arn   = data.aws_kms_key.this.arn
  force_destroy = var.vault.force_destroy

  tags = local.tags
}
