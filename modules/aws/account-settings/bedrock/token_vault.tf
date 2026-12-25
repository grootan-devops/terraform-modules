resource "aws_bedrockagentcore_token_vault_cmk" "this" {
  count = var.manage_token_vault_key ? 1 : 0

  token_vault_id = "default"

  kms_configuration {
    key_type    = var.encryption == "customer_key" ? "CustomerManagedKey" : "ServiceManagedKey"
    kms_key_arn = var.kms_key_arn
  }

  depends_on = [data.aws_kms_key.this]
}
