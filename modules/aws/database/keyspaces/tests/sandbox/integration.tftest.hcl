# Sandbox integration test. Creates a real keyspace and tables (on-demand, PITR on) that cost money
# while they exist. Run only in a disposable sandbox account, never in CI by default:
#
#   terraform test -test-directory=tests/sandbox \
#     -var 'sandbox_region=<region>' \
#     -var 'sandbox_kms_key_arn=<key ARN>' \
#     -var 'sandbox_alarm_topic_arn=<SNS topic ARN>'
#
# A plain `terraform test` reads only tests/*.tftest.hcl and never runs this file.
#
# Before the run: create a symmetric key with security/kms in sandbox_region whose key policy gives
# the applying role KP1 from the module README (key-user actions plus kms:CreateGrant, scoped with
# kms:ViaService = cassandra.*.amazonaws.com).
#
# Facts to record from this run:
#   KMS    run "create" succeeds with KP1 only: no service principal statement is needed.
#   PITR   aws keyspaces get-table --keyspace-name <keyspace> --table-name events:
#          pointInTimeRecovery.status ENABLED, encryptionSpecification.type CUSTOMER_MANAGED_KMS_KEY.
#   Policy As a role with only reader_policy_json, cqlsh SELECT on events succeeds and INSERT fails;
#          with writer_policy_json, INSERT succeeds.
#   Alarms aws cloudwatch list-metrics --namespace AWS/Cassandra --dimensions Name=TableName,Value=events
#          after a few reads and writes: record the Operation values seen.
#   Drift  After "create", terraform plan of the same configuration shows no changes.
#   Column run "add_column" plans an in-place update; removing a column (not run) plans a replacement.

provider "aws" {
  region = var.sandbox_region
}

variables {
  application = "kssbx"
  environment = "dev"
  name        = "itest"
  kms_key_arn = var.sandbox_kms_key_arn
  tables = {
    events = {
      columns = {
        tenant_id  = "text"
        event_time = "timestamp"
        event_id   = "uuid"
        payload    = "text"
        tenant_cfg = "text"
      }
      partition_keys  = ["tenant_id"]
      clustering_keys = [{ name = "event_time", order_by = "DESC" }, { name = "event_id" }]
      static_columns  = ["tenant_cfg"]
      comment         = "Sandbox events"
      ttl             = { custom_enabled = true, default_seconds = 3600 }
    }
  }
  alarms = {
    create        = true
    sns_topic_arn = var.sandbox_alarm_topic_arn
  }
}

run "create" {
  command = apply

  assert {
    condition     = aws_keyspaces_keyspace.this.name == "kssbx_dev_itest"
    error_message = "The keyspace name is <application>_<environment>_<name>."
  }

  assert {
    condition     = startswith(output.table_arns["events"], "arn:") && strcontains(output.table_arns["events"], "/keyspace/kssbx_dev_itest/table/events")
    error_message = "table_arns holds the real table ARN."
  }

  assert {
    condition     = one(aws_keyspaces_table.this["events"].encryption_specification).kms_key_identifier == var.kms_key_arn
    error_message = "The table is encrypted with the caller's key."
  }

  assert {
    condition     = one(aws_keyspaces_table.this["events"].point_in_time_recovery).status == "ENABLED"
    error_message = "PITR is on."
  }

  assert {
    condition     = length(output.alarm_arns) == 4
    error_message = "Four alarms exist for the one table."
  }

  assert {
    condition     = jsondecode(output.writer_policy_json).Version == "2012-10-17"
    error_message = "The writer policy JSON is a valid policy document."
  }
}

run "add_column" {
  command = plan

  variables {
    tables = {
      events = {
        columns = {
          tenant_id  = "text"
          event_time = "timestamp"
          event_id   = "uuid"
          payload    = "text"
          tenant_cfg = "text"
          source     = "text"
        }
        partition_keys  = ["tenant_id"]
        clustering_keys = [{ name = "event_time", order_by = "DESC" }, { name = "event_id" }]
        static_columns  = ["tenant_cfg"]
        comment         = "Sandbox events"
        ttl             = { custom_enabled = true, default_seconds = 3600 }
      }
    }
  }

  assert {
    condition     = aws_keyspaces_table.this["events"].arn == run.create.table_arns["events"]
    error_message = "Adding a column updates the table in place (same ARN)."
  }
}
