# Sandbox integration test. Written, not run by the unit gate. It applies real resources.
#
# Run in a sandbox account only:
#   terraform test -test-directory=tests/sandbox \
#     -var 'sandbox_source_bucket_arn=<source table bucket ARN in this Region>' \
#     -var 'sandbox_source_kms_key_arn=<source bucket key ARN>' \
#     -var 'sandbox_table_arn=<a table in the source bucket>' \
#     -var 'sandbox_destination_bucket_arn=<destination table bucket ARN, same account>' \
#     -var 'sandbox_destination_kms_key_arn=<destination bucket key ARN, destination Region>'
#
# The buckets and table are created beforehand with storage/s3tables and storage/s3tables-table.
# Both key policies carry KP1 to KP3 from the module README.
#
# Facts this file checks (sandbox-pending items in the README):
#   - The role trusted by replication.s3tables.amazonaws.com, with no source condition, is accepted.
#   - Bucket-level and table-level configurations apply with the generated role policy.
#
# Checked by hand in the same sandbox:
#   - GetTableReplicationStatus reaches a replicated state for the table (kms:ViaService and
#     encryption-context conditions in the role policy are accepted).
#   - Turn on replication metrics for the destination with the CLI and confirm the
#     replication_failed alarm leaves INSUFFICIENT_DATA; then apply a change and record whether
#     the provider turns the metrics off again.

variables {
  application             = "sbx"
  environment             = "dev"
  name                    = "s3t-repl-it"
  kms_key_arn             = var.sandbox_source_kms_key_arn
  source_table_bucket_arn = var.sandbox_source_bucket_arn
  destinations = {
    dr = {
      table_bucket_arn = var.sandbox_destination_bucket_arn
      kms_key_arn      = var.sandbox_destination_kms_key_arn
    }
  }
}

run "bucket_and_table_replication" {
  command = apply

  variables {
    bucket_replication = {
      create       = true
      destinations = ["dr"]
    }
    table_replications = {
      it = {
        table_arn    = var.sandbox_table_arn
        destinations = ["dr"]
      }
    }
    alarms = {
      create = true
    }
  }

  assert {
    condition     = aws_s3tables_table_bucket_replication.this["this"].role == output.role_arn
    error_message = "The bucket replication must use the module's role."
  }

  assert {
    condition     = aws_s3tables_table_replication.this["it"].version_token != ""
    error_message = "The table replication must be created."
  }
}
