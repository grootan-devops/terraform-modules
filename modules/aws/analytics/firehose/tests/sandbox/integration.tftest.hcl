# Sandbox account only; never run against a shared account. Creates and destroys real streams.
# Composition "ingest": Kinesis data stream arn -> stream_source.kinesis_stream.stream_arn -> S3 bucket arn.
#
# terraform test -test-directory=tests/sandbox \
#   -var kms_key_arn=<arn> -var bucket_arn=<arn> \
#   -var source_stream_arn=<arn> -var source_stream_kms_key_arn=<arn>
#
# Prerequisites in the provider's Region: a customer managed symmetric key with the README key policy
# statements K1, K2 and K4 (and K6 on the source stream's key), an S3 bucket with SSE-KMS, and a
# Kinesis data stream encrypted with source_stream_kms_key_arn.
#
# Checks that need a manual step in the same sandbox (spec open questions):
# O4  put a record with the bucket's S3 Bucket Key on and off; record whether the S3Kms
#     encryption-context condition matches in both cases.
# O5  CloudTrail AssumeRole event for the delivery role: record any aws:SourceAccount or
#     aws:SourceArn context Firehose sends.
# O7  CloudTrail CreateGrant event at stream create: record whether kms:GrantIsForAWSResource is set.
# O11 after a forced delivery failure, record which log stream (DestinationDelivery or
#     BackupDelivery) receives the error for each S3 block.
# O10 record DataFreshness and Success values under normal load to calibrate alarm thresholds.

variable "bucket_arn" {
  type = string
}

variable "source_stream_arn" {
  type = string
}

variable "source_stream_kms_key_arn" {
  type = string
}

variables {
  application = "itest"
  environment = "dev"
}

run "direct_put_s3" {
  variables {
    name = "fh-direct"
    destination = {
      extended_s3 = {
        s3 = {
          bucket_arn          = var.bucket_arn
          prefix              = "itest/direct/"
          error_output_prefix = "itest/errors/!{firehose:error-output-type}/"
          buffering_interval  = 60
          buffering_size      = 1
        }
      }
    }
    alarms = { create = true }
  }

  assert {
    condition     = output.name == "itest-dev-fh-direct"
    error_message = "The stream must be created with the rendered name."
  }

  assert {
    condition     = output.kms_key_arn == var.kms_key_arn
    error_message = "The stream must read back the caller's key."
  }

  assert {
    condition     = aws_kinesis_firehose_delivery_stream.this.server_side_encryption[0].key_type == "CUSTOMER_MANAGED_CMK"
    error_message = "Direct PUT must be encrypted with the caller's CMK after apply."
  }

  assert {
    condition     = output.producer_policy_json != null && length(output.alarm_arns) == 8
    error_message = "Direct PUT must export a producer policy and create the eight Direct PUT alarms."
  }
}

run "ingest_from_kinesis" {
  variables {
    name = "fh-ingest"
    stream_source = {
      kinesis_stream = {
        stream_arn  = var.source_stream_arn
        kms_key_arn = var.source_stream_kms_key_arn
      }
    }
    destination = {
      extended_s3 = {
        s3 = {
          bucket_arn          = var.bucket_arn
          prefix              = "itest/ingest/"
          error_output_prefix = "itest/errors/!{firehose:error-output-type}/"
          buffering_interval  = 60
          buffering_size      = 1
        }
      }
    }
  }

  assert {
    condition     = aws_kinesis_firehose_delivery_stream.this.kinesis_source_configuration[0].kinesis_stream_arn == var.source_stream_arn
    error_message = "The stream must read from the source Kinesis stream."
  }

  assert {
    condition     = length(aws_kinesis_firehose_delivery_stream.this.server_side_encryption) == 0 || !aws_kinesis_firehose_delivery_stream.this.server_side_encryption[0].enabled
    error_message = "A Kinesis-sourced stream must not have Firehose server-side encryption."
  }

  assert {
    condition     = output.producer_policy_json == null
    error_message = "A Kinesis-sourced stream exports no producer policy."
  }
}
