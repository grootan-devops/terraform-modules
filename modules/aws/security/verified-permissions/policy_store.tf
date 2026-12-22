resource "aws_verifiedpermissions_policy_store" "this" {
  description         = var.policy_store.description
  deletion_protection = var.policy_store.deletion_protection ? "ENABLED" : "DISABLED"

  validation_settings {
    mode = var.policy_store.validation_mode
  }

  tags = local.tags
}

resource "aws_verifiedpermissions_schema" "this" {
  count = var.schema != null ? 1 : 0

  policy_store_id = aws_verifiedpermissions_policy_store.this.id

  definition {
    value = var.schema.cedar_json
  }
}
