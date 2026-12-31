provider "aws" {}

variables {
  application    = "loggroup-sbx"
  environment    = "dev"
  name           = "test"
  log_group_name = "/loggroup-sbx/test"
}

run "aws_key" {
  variables {
    encryption     = "aws_key"
    log_group_name = "/loggroup-sbx/aws-key"
  }

  assert {
    condition     = output.kms_key_arn == null || output.kms_key_arn == ""
    error_message = "A log group must work without a key."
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
      logs = {
        principals = { Service = ["logs.${split(":", run.aws_key.arn)[3]}.amazonaws.com"] }
        actions = [
          "kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey",
          "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey",
        ]
        conditions = [
          { test = "ArnLike", variable = "kms:EncryptionContext:aws:logs:arn", values = ["arn:aws:logs:${split(":", run.aws_key.arn)[3]}:${split(":", run.aws_key.arn)[4]}:*"] },
        ]
      }

      anomaly-detector = {
        principals = { Service = ["logs.${split(":", run.aws_key.arn)[3]}.amazonaws.com"] }
        actions = [
          "kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey",
          "kms:GenerateDataKeyWithoutPlaintext",
        ]
        conditions = [
          { test = "StringEquals", variable = "aws:SourceAccount", values = [split(":", run.aws_key.arn)[4]] },
          { test = "StringLike", variable = "kms:EncryptionContext:aws-crypto-ec:aws:logs:arn", values = ["arn:aws:logs:${split(":", run.aws_key.arn)[3]}:${split(":", run.aws_key.arn)[4]}:anomaly-detector:*"] },
          { test = "ArnLike", variable = "aws:SourceArn", values = ["arn:aws:logs:${split(":", run.aws_key.arn)[3]}:${split(":", run.aws_key.arn)[4]}:anomaly-detector:*"] },
        ]
      }
    }
  }
}

run "setup_bucket" {
  state_key = "bucket"

  module {
    source = "../../../storage/s3/standard"
  }

  variables {
    kms_key_arn   = run.setup_kms.arn
    force_destroy = true
  }
}

run "every_feature" {
  state_key = "every_feature"

  variables {
    kms_key_arn = run.setup_kms.arn
    log_streams = ["test"]

    producers = {
      delivery = {
        service         = "delivery.logs.amazonaws.com"
        source_accounts = [split(":", run.setup_kms.arn)[4]]
      }
    }

    transformer = [
      { parse_json = {} },
      { rename_keys = [{ key = "lvl", rename_to = "level" }] },
      { type_converter = [{ key = "duration", type = "integer" }] },
    ]

    metric_filters = {
      errors = {
        pattern                   = "{ $.level = \"ERROR\" }"
        metric_name               = "Errors"
        metric_namespace          = "LogGroupSandbox"
        metric_value              = "1"
        apply_on_transformed_logs = true
      }
    }

    data_protection  = { create = true, data_identifiers = ["arn:aws:dataprotection::aws:data-identifier/EmailAddress"] }
    index_policy     = { create = true, fields = { requestId = {} } }
    anomaly_detector = { create = true }
    saved_queries    = { errors = "fields @message | filter level = 'ERROR'" }

    scheduled_queries = {
      daily = {
        query          = "stats count(*) by level"
        schedule       = "cron(0 7 * * ? *)"
        timezone       = "Europe/Berlin"
        window_minutes = 60
        s3             = { bucket_arn = run.setup_bucket.arn, path = "daily/", kms_key_arn = run.setup_kms.arn }
      }

      sql = {
        query          = "SELECT count(*) FROM `/loggroup-sbx/test`"
        language       = "SQL"
        schedule       = "cron(0 8 * * ? *)"
        window_minutes = 60
        enabled        = false
      }
    }

    alarms = {
      create     = true
      thresholds = { errors_count = 1, incoming_bytes = 1000000, incoming_events = 1 }
    }
  }

  assert {
    condition     = output.kms_key_arn == run.setup_kms.arn && output.anomaly_detector_arn != null && length(output.scheduled_query_arns) == 2 && output.metric_filter_names["errors"] == "loggroup-sbx-dev-test-errors"
    error_message = "AWS must accept the key and every feature."
  }

  assert {
    condition     = join(",", keys(output.alarm_arns)) == "anomalies,errors_count,incoming_bytes,incoming_events,transformation_errors"
    error_message = "AWS must accept the query of every alarm."
  }
}
