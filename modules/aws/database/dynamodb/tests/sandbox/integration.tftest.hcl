# Sandbox integration test. Creates a real table (PITR, Contributor Insights, a Kinesis destination)
# that costs money while it exists. Run only in a disposable sandbox account, never in CI by default:
#
#   terraform test -test-directory=tests/sandbox \
#     -var 'sandbox_region=<region>' \
#     -var 'sandbox_account_id=<12-digit account>' \
#     -var 'sandbox_kms_key_arn=<key ARN>' \
#     -var 'sandbox_reader_role_arn=<role ARN>' \
#     -var 'sandbox_writer_role_arn=<role ARN>' \
#     -var 'sandbox_kinesis_stream_arn=<stream ARN>'
#
# A plain `terraform test` reads only tests/*.tftest.hcl and never runs this file.
#
# Before the run: create the key with security/kms in sandbox_region with KP3 and KP4 only
# (decrypt_only_arns = the reader and writer roles) and give the applying role KP1 through its IAM
# policy; create the reader role, the writer role (kms:Decrypt only, through the key policy) and an
# unencrypted or same-account Kinesis data stream.
#
# Facts to record from this run (spec open questions):
#   O4/O5  run "create_table" succeeds with KP1 and KP3/KP4 only: no statement for
#          dynamodb.amazonaws.com is needed for a customer managed key.
#   O6     After "create_table": as the reader role, aws dynamodb get-item and query succeed; as the
#          writer role (kms:Decrypt only), put-item succeeds. If put-item is denied, add
#          kms:GenerateDataKey to KP4 and record it in the README.
#   O6     A Lambda role with the compute/lambda event-source policy and no KMS action reads the
#          stream (deploy tests/compositions/dynamodb-lambda in the sandbox).
#   O7     As the writer role, transact-write-items with one Put: record whether the resource
#          policy needs another action name.
#   O13    Repeat "create_table" with a multi-Region (mrk-) key.
#   O15    aws cloudwatch list-metrics --namespace AWS/DynamoDB --dimensions Name=TableName,Value=<table>
#          after "kinesis_enabled": record the DelegatedOperation value of the Kinesis metrics.
#   PITR   aws dynamodb describe-continuous-backups --table-name <table>: PointInTimeRecoveryStatus
#          ENABLED and RecoveryPeriodInDays 7.
#   Drift  After "create_table", terraform plan of the same configuration shows no changes.
#   Delete While deletion_protection = true, terraform destroy fails; run "unprotect" lifts it so the
#          test teardown can delete the table.
#   KMS    A key swap (another key ARN) plans as an in-place update; do not apply it here.

provider "aws" {
  region = var.sandbox_region
}

variables {
  application = "ddbsbx"
  environment = "dev"
  name        = "itest"
  kms_key_arn = var.sandbox_kms_key_arn
  key = {
    hash  = { name = "pk", type = "S" }
    range = { name = "sk", type = "S" }
  }
  global_secondary_indexes = {
    by_status = {
      hash_keys  = [{ name = "status", type = "S" }]
      range_keys = [{ name = "created_at", type = "N" }]
    }
  }
  local_secondary_indexes = {
    by_updated = { range_key = { name = "updated_at", type = "N" }, projection_type = "KEYS_ONLY" }
  }
  table                = { pitr_recovery_days = 7 }
  stream               = { enabled = true }
  ttl                  = { attribute_name = "expires_at" }
  contributor_insights = { enabled = true, gsi_names = ["by_status"] }
  reader_role_arns     = { reader = var.sandbox_reader_role_arn }
  writer_role_arns     = { writer = var.sandbox_writer_role_arn }
}

run "create_table" {
  assert {
    condition     = output.arn == "arn:aws:dynamodb:${var.sandbox_region}:${var.sandbox_account_id}:table/ddbsbx-dev-itest" && output.name == "ddbsbx-dev-itest"
    error_message = "The table ARN matches the naming formula the policy and index ARNs use."
  }

  assert {
    condition     = aws_dynamodb_table.this.server_side_encryption[0].enabled && aws_dynamodb_table.this.server_side_encryption[0].kms_key_arn == var.sandbox_kms_key_arn && output.kms_key_arn == var.sandbox_kms_key_arn
    error_message = "The table is encrypted with the caller's key."
  }

  assert {
    condition     = aws_dynamodb_table.this.point_in_time_recovery[0].enabled && aws_dynamodb_table.this.point_in_time_recovery[0].recovery_period_in_days == 7
    error_message = "PITR is on with a 7-day window."
  }

  assert {
    condition     = output.stream_arn != null && startswith(output.stream_arn, "${output.arn}/stream/")
    error_message = "The stream is on and stream_arn is under the table ARN."
  }

  assert {
    condition     = length(aws_dynamodb_resource_policy.this) == 1 && aws_dynamodb_resource_policy.this[0].revision_id != ""
    error_message = "AWS accepted the table resource policy (Block Public Access passed)."
  }

  assert {
    condition     = output.index_arns["by_status"] == "${output.arn}/index/by_status" && output.index_arns["by_updated"] == "${output.arn}/index/by_updated"
    error_message = "index_arns matches the index ARN form AWS uses."
  }

  assert {
    condition     = length(aws_dynamodb_contributor_insights.this) == 2 && aws_dynamodb_table.this.ttl[0].enabled
    error_message = "Contributor Insights runs on the table and by_status; TTL is on."
  }
}

# L1: another account's role is rejected at plan, before AWS sees the policy.
run "cross_account_rejected" {
  command = plan

  variables {
    writer_role_arns = { partner = "arn:aws:iam::000000000000:role/partner" }
  }

  expect_failures = [aws_dynamodb_resource_policy.this]
}

# First use also creates the DynamoDB Kinesis service-linked role (needs iam:CreateServiceLinkedRole).
run "kinesis_enabled" {
  variables {
    kinesis = { enabled = true, stream_arn = var.sandbox_kinesis_stream_arn }
  }

  assert {
    condition     = length(aws_dynamodb_kinesis_streaming_destination.this) == 1 && aws_dynamodb_kinesis_streaming_destination.this[0].table_name == "ddbsbx-dev-itest"
    error_message = "The Kinesis streaming destination is enabled."
  }
}

# Destination disabled, TTL turned off with its attribute name, table class changed in place.
run "kinesis_disabled_class_changed" {
  variables {
    ttl   = { attribute_name = "expires_at", enabled = false }
    table = { pitr_recovery_days = 7, table_class = "STANDARD_INFREQUENT_ACCESS" }
  }

  assert {
    condition     = length(aws_dynamodb_kinesis_streaming_destination.this) == 0 && aws_dynamodb_table.this.table_class == "STANDARD_INFREQUENT_ACCESS" && !aws_dynamodb_table.this.ttl[0].enabled
    error_message = "The destination is disabled, TTL is off and the table class changed."
  }
}

# Last run: deletion protection off so the test teardown can delete the table (R6).
run "unprotect" {
  variables {
    ttl   = { attribute_name = "expires_at", enabled = false }
    table = { pitr_recovery_days = 7, table_class = "STANDARD_INFREQUENT_ACCESS", deletion_protection = false }
  }

  assert {
    condition     = aws_dynamodb_table.this.deletion_protection_enabled == false
    error_message = "Deletion protection is lifted before teardown."
  }
}
