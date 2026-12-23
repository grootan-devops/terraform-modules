provider "aws" {}

variables {
  application = "cwacct-sbx"
  environment = "dev"
  name        = "test"

  log_storage_tier     = "INTELLIGENT_TIERING"
  telemetry_enrichment = true

  log_policies = {
    index = {
      type               = "FIELD_INDEX_POLICY"
      selection_criteria = "LogGroupNamePrefix=\"/cwacct-sbx/\""
      document           = jsonencode({ Fields = ["requestId"] })
    }
    transform = {
      type               = "TRANSFORMER_POLICY"
      selection_criteria = "LogGroupNamePrefix=\"/cwacct-sbx/\""
      document           = jsonencode([{ parseJSON = {} }])
    }
  }

  pipelines = {
    cwacct-sbx = {
      data_source = { name = "amazon_vpc", type = "flow" }
      processors  = jsonencode([{ ocsf = { version = "1.5", mapping_version = "1.5.0", schema = { vpc_flow = null } } }])
    }
  }

  alarms = { create = true }
}

run "settings" {
  assert {
    condition     = length(output.pipeline_arns) == 1
    error_message = "The pipeline must exist."
  }

  assert {
    condition     = join(",", keys(output.alarm_arns)) == "cwacct-sbx_errors,cwacct-sbx_warnings,transformation_errors"
    error_message = "AWS must accept the query of every alarm."
  }
}

run "setup_kms" {
  state_key = "kms"

  module {
    source = "../../../security/kms"
  }

  variables {
    deletion_window_in_days = 7

    key_policy_statements = {
      system-tables = {
        principals = { Service = ["systemtables.cloudwatch.amazonaws.com"] }
        actions    = ["kms:DescribeKey", "kms:GenerateDataKey", "kms:Decrypt"]
        conditions = [
          { test = "StringEquals", variable = "aws:SourceAccount", values = [split(":", run.settings.pipeline_arns["cwacct-sbx"])[4]] },
        ]
      }
      table-maintenance = {
        principals = { Service = ["maintenance.s3tables.amazonaws.com"] }
        actions    = ["kms:GenerateDataKey", "kms:Decrypt"]
        conditions = [
          {
            test     = "StringLike"
            variable = "kms:EncryptionContext:aws:s3:arn"
            values   = ["${replace(join(":", slice(split(":", run.settings.pipeline_arns["cwacct-sbx"]), 0, 5)), "observabilityadmin", "s3tables")}:bucket/aws-cloudwatch/*"]
          },
        ]
      }
    }
  }
}

run "s3_tables" {
  variables {
    kms_key_arn = run.setup_kms.arn
    s3_tables   = { create = true, sources = [{ name = "amazon_vpc", type = "flow" }] }
  }

  assert {
    condition     = endswith(output.s3_table_bucket_arn, "bucket/aws-cloudwatch") && length(aws_cloudwatch_log_s3_table_integration_source.this) == 1
    error_message = "The table bucket must exist and be connected to one source."
  }
}
