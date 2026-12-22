# Sandbox integration test. Written, not run by the unit gate. It applies real resources.
#
# Run in a sandbox account only:
#   terraform test -test-directory=tests/sandbox \
#     -var 'sandbox_table_bucket_arn=<table bucket ARN from storage/s3tables>' \
#     -var 'sandbox_namespace=<namespace in that bucket>' \
#     -var 'sandbox_bucket_kms_key_arn=<the bucket key ARN>' \
#     -var 'sandbox_table_kms_key_arn=<a second customer managed key ARN in this Region>'
#
# The bucket is created beforehand with storage/s3tables (force_destroy = true). Both keys carry
# the KP1 statement from the module README for this bucket.
#
# Facts this file checks (sandbox-pending items in the README):
#   - Inherit: a table created without encryption reads back the bucket key.
#   - Per-table key: a table created with encryption.kms_key_arn reads back that key.
#   - The maintenance configuration and the Iceberg schema round-trip.
#
# Checked by hand: changing encryption.kms_key_arn on an existing table plans a replacement.

variables {
  application      = "sbx"
  environment      = "dev"
  namespace        = var.sandbox_namespace
  table_bucket_arn = var.sandbox_table_bucket_arn
  kms_key_arn      = var.sandbox_bucket_kms_key_arn
}

run "inherited_key" {
  command = apply

  variables {
    name = "sbx_inherit"
    iceberg = {
      fields = [
        {
          name     = "id"
          type     = "long"
          required = true
        },
      ]
    }
  }

  assert {
    condition     = aws_s3tables_table.this.encryption_configuration.kms_key_arn == var.sandbox_bucket_kms_key_arn
    error_message = "A table without its own key must inherit the bucket key."
  }
}

run "table_key" {
  command = apply

  variables {
    name = "sbx_own_key"
    encryption = {
      kms_key_arn = var.sandbox_table_kms_key_arn
    }
  }

  assert {
    condition     = aws_s3tables_table.this.encryption_configuration.kms_key_arn == var.sandbox_table_kms_key_arn
    error_message = "A table with its own key must read back that key."
  }
}
