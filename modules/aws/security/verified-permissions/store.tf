resource "aws_verifiedpermissions_policy_store" "this" {
  count = var.encryption == "aws_key" ? 1 : 0

  description         = var.description
  deletion_protection = var.deletion_protection ? "ENABLED" : "DISABLED"
  tags                = local.tags

  validation_settings {
    mode = var.validate_policies ? "STRICT" : "OFF"
  }
}

resource "terraform_data" "kms_key" {
  input = var.kms_key_arn
}

resource "aws_cloudcontrolapi_resource" "store" {
  count = var.encryption == "customer_key" ? 1 : 0

  type_name = "AWS::VerifiedPermissions::PolicyStore"

  desired_state = jsonencode({
    Description        = var.description == null ? "" : var.description
    DeletionProtection = { Mode = var.deletion_protection ? "ENABLED" : "DISABLED" }
    ValidationSettings = { Mode = var.validate_policies ? "STRICT" : "OFF" }
    EncryptionSettings = { KmsEncryptionSettings = { Key = data.aws_kms_key.this[0].arn } }
    Tags               = [for key, value in local.tags : { Key = key, Value = value }]
  })

  lifecycle {
    replace_triggered_by = [terraform_data.kms_key]
  }
}

resource "aws_verifiedpermissions_schema" "this" {
  count = var.schema_json != null ? 1 : 0

  policy_store_id = local.store_id

  definition {
    value = var.schema_json
  }
}
