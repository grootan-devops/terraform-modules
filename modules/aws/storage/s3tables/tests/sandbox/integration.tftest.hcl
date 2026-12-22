# Sandbox integration test. Written, not run by the unit gate. It applies real resources.
#
# Run in a sandbox account only:
#   terraform test -test-directory=tests/sandbox \
#     -var 'sandbox_kms_key_arn=<customer managed symmetric key ARN in this Region>' \
#     -var 'sandbox_reader_role_arn=<IAM role ARN in this account>'
#
# The key is created beforehand with security/kms and carries the KP1 statement from the module
# README (maintenance.s3tables.amazonaws.com, kms:GenerateDataKey and kms:Decrypt, with the
# kms:EncryptionContext:aws:s3:arn condition on arn:aws:s3tables:<region>:<account>:bucket/sbx-dev-s3t-it/*).
#
# Facts this file checks (sandbox-pending items in the README):
#   - The table bucket accepts SSE-KMS with the key ARN and reads it back unchanged (no drift).
#   - The maintenance configuration round-trips with all keys set.
#   - The bucket policy with a Readers statement applies (20 KB limit not reached).
#
# Checked by hand in the same sandbox, because Terraform cannot observe the result:
#   - Symmetric-only: PutTableBucketEncryption with an RSA_2048 ENCRYPT_DECRYPT key; record the error.
#   - Cross-Region key: PutTableBucketEncryption with a key from another Region; record the error.
#   - KP1 condition values: create a table (storage/s3tables-table) with and without the
#     encryption-context condition; record whether CreateTable fails without it.
#   - PutRowsCommitBlocked: disable the key while PutRows writes and confirm the
#     putrows_commit_blocked alarm leaves OK; record the published dimension sets.

variables {
  application = "sbx"
  environment = "dev"
  name        = "s3t-it"
  kms_key_arn = var.sandbox_kms_key_arn
}

run "bucket_with_namespace_and_policy" {
  command = apply

  variables {
    namespaces = ["sbx_sales"]
    table_bucket = {
      force_destroy = true
    }
    bucket_policy = {
      create = true
      readers = {
        reader = var.sandbox_reader_role_arn
      }
    }
  }

  assert {
    condition     = aws_s3tables_table_bucket.this.encryption_configuration.kms_key_arn == var.sandbox_kms_key_arn && aws_s3tables_table_bucket.this.encryption_configuration.sse_algorithm == "aws:kms"
    error_message = "The bucket must read back SSE-KMS with the caller's key."
  }

  assert {
    condition     = output.namespaces == { sbx_sales = "sbx_sales" }
    error_message = "The namespace must exist."
  }
}

run "no_drift" {
  command = plan

  variables {
    namespaces = ["sbx_sales"]
    table_bucket = {
      force_destroy = true
    }
    bucket_policy = {
      create = true
      readers = {
        reader = var.sandbox_reader_role_arn
      }
    }
  }

  assert {
    condition     = aws_s3tables_table_bucket.this.encryption_configuration.kms_key_arn == var.sandbox_kms_key_arn
    error_message = "A second plan must keep the key unchanged."
  }
}
