resource "aws_ebs_default_kms_key" "this" {
  count = var.ebs_encryption_by_default == true && var.encryption == "customer_key" ? 1 : 0

  key_arn = var.kms_key_arn

  depends_on = [data.aws_kms_key.this]
}

resource "aws_ebs_encryption_by_default" "this" {
  count = var.ebs_encryption_by_default != null ? 1 : 0

  enabled = var.ebs_encryption_by_default

  depends_on = [aws_ebs_default_kms_key.this]
}

resource "aws_ebs_snapshot_block_public_access" "this" {
  count = var.ebs_snapshot_block_public_access != null ? 1 : 0

  state = var.ebs_snapshot_block_public_access
}
