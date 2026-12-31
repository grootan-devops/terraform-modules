resource "aws_kms_alias" "this" {
  name          = var.alias.name_prefix == null ? "alias/${local.alias_name}" : null
  name_prefix   = var.alias.name_prefix != null ? "alias/${var.alias.name_prefix}" : null
  target_key_id = aws_kms_key.this.key_id
}
