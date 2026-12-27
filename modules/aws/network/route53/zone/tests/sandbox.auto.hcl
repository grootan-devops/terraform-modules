override_data {
  target = data.aws_kms_key.signing
  values = { arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111", key_spec = "ECC_NIST_P256", key_usage = "SIGN_VERIFY", enabled = true, key_state = "Enabled", key_manager = "CUSTOMER", multi_region = false, aws_account_id = "111122223333" }
}
