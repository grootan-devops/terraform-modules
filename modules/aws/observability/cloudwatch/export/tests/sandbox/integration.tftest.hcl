provider "aws" {}

variables {
  application = "export-sbx"
  environment = "dev"
  name        = "test"
}

run "setup_log_group" {
  state_key = "log_group"

  module {
    source = "../log-group"
  }

  variables {
    log_group_name    = "/aws/vendedlogs/export-sbx"
    encryption        = "aws_key"
    retention_in_days = 1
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
        principals = { Service = ["logs.${split(":", run.setup_log_group.arn)[3]}.amazonaws.com"] }
        actions = [
          "kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey",
          "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey",
        ]
        conditions = [
          { test = "ArnLike", variable = "kms:EncryptionContext:aws:logs:arn", values = ["arn:aws:logs:${split(":", run.setup_log_group.arn)[3]}:${split(":", run.setup_log_group.arn)[4]}:*"] },
        ]
      }
    }
  }
}

run "setup_bucket" {
  state_key = "bucket"

  module {
    source = "../../../storage/s3"
  }

  variables {
    kms_key_arn = run.setup_kms.arn
    bucket      = { force_destroy = true }
  }
}

run "setup_firehose" {
  state_key = "firehose"

  module {
    source = "../../../analytics/firehose"
  }

  variables {
    kms_key_arn = run.setup_kms.arn

    destination = {
      extended_s3 = {
        s3 = { bucket_arn = run.setup_bucket.arn }
      }
    }
  }
}

run "logs_and_metrics" {
  variables {
    log_sources = {
      queries = {
        resource_arn = "${join(":", slice(split(":", run.setup_log_group.arn), 0, 5))}:log-group:*"
        log_type     = "INSIGHTS_QUERY_LOGS"
      }
    }

    log_destinations = {
      logs = { arn = run.setup_log_group.arn, output_format = "json" }
    }

    log_deliveries = {
      queries = { source = "queries", destination = "logs" }
    }

    metric_streams = {
      main = {
        firehose_arn          = run.setup_firehose.arn
        firehose_kms_key_arn  = run.setup_kms.arn
        include               = { "AWS/SQS" = [], "AWS/EC2" = ["CPUUtilization"] }
        additional_statistics = [{ namespace = "AWS/EC2", metric_names = ["CPUUtilization"], statistics = ["p99", "tm90"] }]
      }
    }

    alarms = { create = true }
  }

  assert {
    condition     = output.log_source_names["queries"] == "export-sbx-dev-test-queries" && output.log_delivery_ids["queries"] != ""
    error_message = "The source and the delivery must exist."
  }

  assert {
    condition     = can(regex(":metric-stream/export-sbx-dev-test-main$", output.metric_stream_arns["main"])) && aws_cloudwatch_metric_stream.this["main"].state == "running"
    error_message = "CloudWatch must accept the role, the filters and the statistics, and start the stream."
  }

  assert {
    condition     = keys(output.alarm_arns) == tolist(["main_publish_errors"])
    error_message = "The alarm must exist."
  }
}

run "opentelemetry" {
  variables {
    metric_streams = {
      main = {
        firehose_arn         = run.setup_firehose.arn
        firehose_kms_key_arn = run.setup_kms.arn
        output_format        = "opentelemetry1.0"
        exclude              = { "AWS/SQS" = [] }
      }
    }
  }

  assert {
    condition     = aws_cloudwatch_metric_stream.this["main"].output_format == "opentelemetry1.0" && aws_cloudwatch_metric_stream.this["main"].state == "running"
    error_message = "CloudWatch must change the format and the filters of the same stream."
  }

  assert {
    condition     = length(output.log_delivery_ids) == 0
    error_message = "The log delivery must go."
  }
}
