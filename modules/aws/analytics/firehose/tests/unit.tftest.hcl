# Every run uses the mock provider; nothing reaches AWS. Account 111122223333, Region eu-west-1.
# Plan runs assert on values known at plan (names, blocks, policy JSON built in locals). Apply runs
# read values the provider computes (ARNs), which the mock fills from the defaults below.

variables {
  application = "orders"
  environment = "dev"
  name        = "events"
  kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
  destination = {
    extended_s3 = {
      s3 = { bucket_arn = "arn:aws:s3:::orders-dev-landing" }
    }
  }
}

mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = {
      account_id = "111122223333"
      arn        = "arn:aws:iam::111122223333:role/terraform"
    }
  }

  mock_data "aws_partition" {
    defaults = {
      partition  = "aws"
      dns_suffix = "amazonaws.com"
    }
  }

  mock_data "aws_region" {
    defaults = {
      region = "eu-west-1"
    }
  }

  mock_data "aws_kms_key" {
    defaults = {
      arn            = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
      multi_region   = false
    }
  }

  mock_resource "aws_kinesis_firehose_delivery_stream" {
    defaults = {
      id  = "arn:aws:firehose:eu-west-1:111122223333:deliverystream/orders-dev-events"
      arn = "arn:aws:firehose:eu-west-1:111122223333:deliverystream/orders-dev-events"
    }
  }

  mock_resource "aws_iam_role" {
    defaults = {
      arn       = "arn:aws:iam::111122223333:role/orders-dev-events-delivery"
      unique_id = "AROAEXAMPLEEXAMPLE001"
    }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = {
      arn = "arn:aws:logs:eu-west-1:111122223333:log-group:/aws/kinesisfirehose/orders-dev-events"
    }
  }

  mock_resource "aws_cloudwatch_log_stream" {
    defaults = {
      arn = "arn:aws:logs:eu-west-1:111122223333:log-group:/aws/kinesisfirehose/orders-dev-events:log-stream:DestinationDelivery"
    }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = {
      arn = "arn:aws:cloudwatch:eu-west-1:111122223333:alarm:orders-dev-events"
    }
  }
}

# ---------------------------------------------------------------------------------------------
# Baseline B1 to B9
# ---------------------------------------------------------------------------------------------

run "b1_defaults_and_rendered_name" {
  command = plan

  assert {
    condition     = aws_kinesis_firehose_delivery_stream.this.name == "orders-dev-events"
    error_message = "The stream name must be <application>-<environment>-<name>."
  }

  assert {
    condition     = aws_kinesis_firehose_delivery_stream.this.destination == "extended_s3"
    error_message = "The destination type must follow the one destination object set."
  }

  assert {
    condition = alltrue([
      aws_kinesis_firehose_delivery_stream.this.extended_s3_configuration[0].buffering_size == 5,
      aws_kinesis_firehose_delivery_stream.this.extended_s3_configuration[0].buffering_interval == 300,
      aws_kinesis_firehose_delivery_stream.this.extended_s3_configuration[0].compression_format == "UNCOMPRESSED",
      aws_kinesis_firehose_delivery_stream.this.extended_s3_configuration[0].custom_time_zone == "UTC",
      aws_kinesis_firehose_delivery_stream.this.extended_s3_configuration[0].s3_backup_mode == "Disabled",
      length(aws_kinesis_firehose_delivery_stream.this.extended_s3_configuration[0].processing_configuration) == 0,
      length(aws_kinesis_firehose_delivery_stream.this.extended_s3_configuration[0].dynamic_partitioning_configuration) == 0,
    ])
    error_message = "extended_s3 defaults must be 5 MB, 300 s, UNCOMPRESSED, UTC, backup Disabled, no processing and no dynamic partitioning."
  }

  assert {
    condition = alltrue([
      aws_kinesis_firehose_delivery_stream.this.extended_s3_configuration[0].cloudwatch_logging_options[0].enabled,
      aws_kinesis_firehose_delivery_stream.this.extended_s3_configuration[0].cloudwatch_logging_options[0].log_group_name == "/aws/kinesisfirehose/orders-dev-events",
      aws_kinesis_firehose_delivery_stream.this.extended_s3_configuration[0].cloudwatch_logging_options[0].log_stream_name == "DestinationDelivery",
    ])
    error_message = "Error logging must always be on, to /aws/kinesisfirehose/<stream> stream DestinationDelivery."
  }

  assert {
    condition     = local.log_group_name == "/aws/kinesisfirehose/orders-dev-events" && var.logging.retention_in_days == 7
    error_message = "The error log group must be /aws/kinesisfirehose/<stream> with 7-day retention by default."
  }

  assert {
    condition     = length(local.alarms) == 0
    error_message = "Alarms must be off by default."
  }

  assert {
    condition     = local.producer_policy_json != null
    error_message = "A Direct PUT stream must expose producer_policy_json."
  }
}

run "b2_caller_tags_kept" {
  command = plan

  variables {
    tags = { CostCentre = "1234", Team = "data" }
  }

  assert {
    condition     = aws_kinesis_firehose_delivery_stream.this.tags["CostCentre"] == "1234" && aws_kinesis_firehose_delivery_stream.this.tags["Team"] == "data"
    error_message = "Caller tags must reach the stream."
  }

  assert {
    condition     = length(aws_kinesis_firehose_delivery_stream.this.tags) == 6
    error_message = "The stream must carry the two caller tags and the four governance tags."
  }
}

run "b3_governance_tags_win" {
  command = plan

  variables {
    tags = { Name = "spoof", ManagedBy = "hand", Application = "other", Environment = "other" }
  }

  assert {
    condition = aws_kinesis_firehose_delivery_stream.this.tags == tomap({
      Application = "orders"
      Environment = "dev"
      Name        = "orders-dev-events"
      ManagedBy   = "Terraform"
    })
    error_message = "Governance tags must override caller tags with the same key."
  }
}

run "b4_environment_is_a_label" {
  command = plan

  variables {
    environment = "prod"
  }

  assert {
    condition = alltrue([
      aws_kinesis_firehose_delivery_stream.this.name == "orders-prod-events",
      aws_kinesis_firehose_delivery_stream.this.tags["Environment"] == "prod",
      aws_kinesis_firehose_delivery_stream.this.extended_s3_configuration[0].buffering_size == 5,
      aws_kinesis_firehose_delivery_stream.this.extended_s3_configuration[0].buffering_interval == 300,
      var.logging.retention_in_days == 7,
      length(local.alarms) == 0,
    ])
    error_message = "prod must change only the name and the Environment tag; every default stays the same."
  }
}

run "b4_environment_rejected" {
  command = plan

  variables {
    environment = "production"
  }

  expect_failures = [var.environment]
}

run "b5_name_length_64_allowed" {
  command = plan

  variables {
    application = "a"
    environment = "staging"
    name        = join("", [for index in range(54) : "n"])
  }

  assert {
    condition     = length(aws_kinesis_firehose_delivery_stream.this.name) == 64
    error_message = "A 64-character stream name must be accepted."
  }
}

run "b5_name_length_65_rejected" {
  command = plan

  variables {
    application = "a"
    environment = "staging"
    name        = join("", [for index in range(55) : "n"])
  }

  expect_failures = [var.name]
}

run "b5_name_length_with_waf_prefix_rejected" {
  command = plan

  variables {
    application     = "orders"
    environment     = "dev"
    name            = join("", [for index in range(43) : "n"])
    waf_logs_prefix = true
  }

  expect_failures = [var.name]
}

run "b5_name_pattern_rejected" {
  command = plan

  variables {
    name = "events/stream"
  }

  expect_failures = [var.name]
}

run "b5_application_pattern_rejected" {
  command = plan

  variables {
    application = "orders app"
  }

  expect_failures = [var.application]
}

run "b6_key_contract" {
  command = plan

  variables {
    destination = {
      extended_s3 = {
        s3             = { bucket_arn = "arn:aws:s3:::orders-dev-landing" }
        s3_backup_mode = "Enabled"
        s3_backup      = { bucket_arn = "arn:aws:s3:::orders-dev-backup" }
      }
    }
  }

  assert {
    condition = alltrue([
      aws_kinesis_firehose_delivery_stream.this.server_side_encryption[0].enabled,
      aws_kinesis_firehose_delivery_stream.this.server_side_encryption[0].key_type == "CUSTOMER_MANAGED_CMK",
      aws_kinesis_firehose_delivery_stream.this.server_side_encryption[0].key_arn == var.kms_key_arn,
    ])
    error_message = "Direct PUT must encrypt the stream with the caller's CMK."
  }

  assert {
    condition = alltrue([
      aws_kinesis_firehose_delivery_stream.this.extended_s3_configuration[0].kms_key_arn == var.kms_key_arn,
      aws_kinesis_firehose_delivery_stream.this.extended_s3_configuration[0].s3_backup_configuration[0].kms_key_arn == var.kms_key_arn,
    ])
    error_message = "Every S3 block must set kms_key_arn to the caller's key."
  }

  assert {
    condition     = aws_kinesis_firehose_delivery_stream.this.extended_s3_configuration[0].s3_backup_configuration[0].cloudwatch_logging_options[0].log_stream_name == "BackupDelivery"
    error_message = "The S3 backup block must log to BackupDelivery."
  }

  assert {
    condition     = data.aws_kms_key.this.key_id == var.kms_key_arn
    error_message = "The inline key check must read the caller's key."
  }
}

run "b6_kms_key_output_read_back" {
  assert {
    condition     = output.kms_key_arn == var.kms_key_arn
    error_message = "kms_key_arn output must be the caller's key, read back."
  }

  assert {
    condition = alltrue([
      output.id == "arn:aws:firehose:eu-west-1:111122223333:deliverystream/orders-dev-events",
      output.arn == "arn:aws:firehose:eu-west-1:111122223333:deliverystream/orders-dev-events",
      output.name == "orders-dev-events",
      output.role_arn == "arn:aws:iam::111122223333:role/orders-dev-events-delivery",
      output.log_group_name == "/aws/kinesisfirehose/orders-dev-events",
      output.log_group_arn == "arn:aws:logs:eu-west-1:111122223333:log-group:/aws/kinesisfirehose/orders-dev-events",
      output.alarm_arns == {},
    ])
    error_message = "Baseline outputs must be set from the stream, role and log group."
  }
}

run "b6_key_alias_rejected" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:alias/orders"
  }

  expect_failures = [var.kms_key_arn]
}

run "b6_key_id_rejected" {
  command = plan

  variables {
    kms_key_arn = "0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
  }

  expect_failures = [var.kms_key_arn]
}

# kms_key_arn = null is rejected by nullable = false before any validation runs ("required
# variable may not be set to null"). Terraform reports that as a hard error, not a checkable
# failure, so expect_failures cannot catch it and a null run would abort this file. The empty
# string is the checkable form of a missing key.
run "kms_key_empty" {
  command = plan

  variables {
    kms_key_arn = ""
  }

  expect_failures = [var.kms_key_arn]
}

# The firehose key check (data.tf) does not read the Region; the log-group child's key check does,
# with the same kms_key_arn. expect_failures cannot name a data source inside a child module
# ("You cannot expect failures from module.log_group.data"), so this run plans the child directly
# with the log group inputs firehose passes and a key ARN in another Region.
run "log_group_key_other_region_rejected" {
  command = plan

  module {
    source = "../../observability/cloudwatch/log-group"
  }

  variables {
    log_group_name = "/aws/kinesisfirehose/orders-dev-events"
    kms_key_arn    = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
    log_streams    = ["DestinationDelivery", "BackupDelivery"]
  }

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "b6_key_disabled_rejected" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      key_state      = "Disabled"
      enabled        = false
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "b6_key_aws_managed_rejected" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "AWS"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "b6_key_rsa_rejected" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "RSA_2048"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "b6_key_wrong_usage_rejected" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "GENERATE_VERIFY_MAC"
      aws_account_id = "111122223333"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "b6_key_other_account_rejected" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "000000000000"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "b7_integration_contract_wildcards" {
  command = plan

  variables {
    destination = {
      opensearch = {
        domain_arn = "arn:aws:es:eu-west-1:111122223333:domain/orders-search"
        index_name = "events"
        s3         = { bucket_arn = "arn:aws:s3:::orders-dev-failed", cross_account = true }
      }
    }
    network = {
      subnet_ids         = ["subnet-0a1b2c3d4e5f60718", "subnet-1a2b3c4d"]
      security_group_ids = ["sg-0a1b2c3d4e5f60718"]
    }
    processing = {
      lambda = { function_arn = "arn:aws:lambda:eu-west-1:111122223333:function:orders-dev-transform:3" }
    }
  }

  assert {
    condition = alltrue(flatten([
      for statement in jsondecode(local.delivery_policy_json).Statement : [
        for resource in statement.Resource : !strcontains(resource, "*") || contains(["S3Object", "S3ObjectAcl", "VpcDelivery"], statement.Sid)
      ]
    ]))
    error_message = "Only the S3 object statements and the VPC delivery statement may use a wildcard resource."
  }

  assert {
    condition = alltrue(flatten([
      for statement in jsondecode(local.delivery_policy_json).Statement : [for action in statement.Action : !strcontains(action, "*")]
    ]))
    error_message = "No delivery role action may use a wildcard."
  }

  assert {
    condition     = jsondecode(local.delivery_policy_json).Version == "2012-10-17"
    error_message = "The delivery policy must set Version 2012-10-17."
  }

  assert {
    condition = [for statement in jsondecode(local.delivery_policy_json).Statement : statement.Resource if statement.Sid == "VpcDelivery"][0] == ["*"] && [
      for statement in jsondecode(local.delivery_policy_json).Statement : statement.Resource if statement.Sid == "S3ObjectAcl"
    ][0] == ["arn:aws:s3:::orders-dev-failed/*"]
    error_message = "VPC delivery must use * (AWS requirement) and the cross-account ACL statement only bucket/*."
  }
}

run "b8_alarms_on" {
  variables {
    alarms = {
      create        = true
      sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:alerts"
    }
  }

  assert {
    condition = sort(keys(local.alarms)) == sort([
      "delivery_data_freshness", "delivery_success", "throttled_records", "kms_key_access_denied", "kms_key_disabled",
      "kms_key_invalid_state", "kms_key_not_found", "kms_dry_run_key_access_denied",
    ])
    error_message = "A Direct PUT S3 stream must create the delivery, throttling and KMS alarms only."
  }

  assert {
    condition     = length(output.alarm_arns) == 8
    error_message = "alarm_arns must hold one ARN per created alarm."
  }

  assert {
    condition = alltrue([
      local.alarms.delivery_data_freshness.metric_name == "DeliveryToS3.DataFreshness",
      local.alarms.delivery_data_freshness.statistic == "Maximum",
      local.alarms.delivery_data_freshness.threshold == 900,
      local.alarms.delivery_success.metric_name == "DeliveryToS3.Success",
      local.alarms.delivery_success.statistic == "Average",
      local.alarms.kms_dry_run_key_access_denied.metric_name == "KMSDryRunKeyAccessDenied",
      local.alarms.throttled_records.dimensions == { DeliveryStreamName = "orders-dev-events" },
      local.alarms.throttled_records.namespace == "AWS/Firehose",
      local.alarms.throttled_records.treat_missing_data == "notBreaching",
    ])
    error_message = "Alarm metrics, statistics, dimensions and missing-data handling must match the README."
  }
}

run "b8_alarms_disabled_and_threshold" {
  command = plan

  variables {
    alarms = {
      create     = true
      disabled   = ["throttled_records", "kms_key_not_found"]
      thresholds = { delivery_data_freshness = 600 }
    }
  }

  assert {
    condition     = length(local.alarms) == 6 && !contains(keys(local.alarms), "throttled_records") && !contains(keys(local.alarms), "kms_key_not_found")
    error_message = "disabled must skip single alarm keys."
  }

  assert {
    condition     = local.alarms.delivery_data_freshness.threshold == 600
    error_message = "thresholds must override a default threshold by key."
  }
}

run "b8_alarms_unknown_disabled_key_rejected" {
  command = plan

  variables {
    alarms = { create = true, disabled = ["queue_depth"] }
  }

  expect_failures = [var.alarms]
}

run "b8_alarms_unknown_threshold_key_rejected" {
  command = plan

  variables {
    alarms = { create = true, thresholds = { queue_depth = 1 } }
  }

  expect_failures = [var.alarms]
}

run "b8_alarms_bad_sns_rejected" {
  command = plan

  variables {
    alarms = { create = true, sns_topic_arn = "alerts" }
  }

  expect_failures = [var.alarms]
}

# The boundary on the role cannot be asserted from here: security/iam/role exports only arn, name,
# id and unique_id, and a run cannot read a child module's resources ("module.role is object with
# 4 attributes"). This run shows a valid boundary plans; the next shows an invalid one is rejected.
run "b9_permissions_boundary_accepted" {
  command = plan

  variables {
    permissions_boundary_arn = "arn:aws:iam::111122223333:policy/platform-boundary"
  }
}

run "b9_permissions_boundary_rejected" {
  command = plan

  variables {
    permissions_boundary_arn = "platform-boundary"
  }

  expect_failures = [var.permissions_boundary_arn]
}

# ---------------------------------------------------------------------------------------------
# Sources, destinations, processing, role statements
# ---------------------------------------------------------------------------------------------

run "direct_put_producer_policy" {
  command = plan

  assert {
    condition = jsondecode(local.producer_policy_json).Statement[0].Resource == ["arn:aws:firehose:eu-west-1:111122223333:deliverystream/orders-dev-events"] && jsondecode(local.producer_policy_json).Statement[0].Action == [
      "firehose:PutRecord", "firehose:PutRecordBatch",
    ]
    error_message = "producer_policy_json must allow PutRecord and PutRecordBatch on this stream only."
  }

  assert {
    condition = jsondecode(local.producer_policy_json).Statement[1].Resource == [var.kms_key_arn] && jsondecode(local.producer_policy_json).Statement[1].Condition == {
      StringEquals = { "kms:ViaService" = "firehose.eu-west-1.amazonaws.com" }
    }
    error_message = "producer_policy_json must allow the stream key through Firehose only."
  }

  assert {
    condition     = length(aws_kinesis_firehose_delivery_stream.this.kinesis_source_configuration) == 0
    error_message = "Direct PUT must not set a Kinesis source."
  }
}

run "kinesis_source" {
  command = plan

  variables {
    stream_source = {
      kinesis_stream = {
        stream_arn  = "arn:aws:kinesis:eu-west-1:111122223333:stream/orders-dev-ingest"
        kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/5e6f7a8b-9c0d-4e1f-8a2b-3c4d5e6f7a8b"
      }
    }
    alarms = { create = true }
  }

  assert {
    condition     = length(aws_kinesis_firehose_delivery_stream.this.server_side_encryption) == 0
    error_message = "A Kinesis-sourced stream must not set server-side encryption (provider conflict)."
  }

  assert {
    condition     = aws_kinesis_firehose_delivery_stream.this.kinesis_source_configuration[0].kinesis_stream_arn == "arn:aws:kinesis:eu-west-1:111122223333:stream/orders-dev-ingest"
    error_message = "The Kinesis source must be the given stream."
  }

  assert {
    condition     = local.producer_policy_json == null
    error_message = "producer_policy_json must be null with a Kinesis source."
  }

  assert {
    condition = [for statement in jsondecode(local.delivery_policy_json).Statement : statement if statement.Sid == "KinesisSourceKms"][0] == {
      Sid      = "KinesisSourceKms"
      Effect   = "Allow"
      Action   = ["kms:Decrypt"]
      Resource = ["arn:aws:kms:eu-west-1:111122223333:key/5e6f7a8b-9c0d-4e1f-8a2b-3c4d5e6f7a8b"]
      Condition = {
        StringEquals = { "kms:ViaService" = "kinesis.eu-west-1.amazonaws.com" }
        StringLike   = { "kms:EncryptionContext:aws:kinesis:arn" = "arn:aws:kinesis:eu-west-1:111122223333:stream/orders-dev-ingest" }
      }
    }
    error_message = "The delivery role must decrypt with the source stream's key through Kinesis only."
  }

  assert {
    condition     = contains([for statement in jsondecode(local.delivery_policy_json).Statement : statement.Sid], "KinesisSource")
    error_message = "The delivery role must read the source stream."
  }

  assert {
    condition     = sort(keys(local.alarms)) == sort(["delivery_data_freshness", "delivery_success", "source_millis_behind_latest"]) && local.alarms.source_millis_behind_latest.threshold == 900000
    error_message = "A Kinesis source must alarm on KinesisMillisBehindLatest and not on Direct PUT or KMS metrics."
  }
}

run "role_statements_default" {
  command = plan

  assert {
    condition     = [for statement in jsondecode(local.delivery_policy_json).Statement : statement.Sid] == ["Logs", "S3Bucket", "S3Kms", "S3Object"]
    error_message = "A plain S3 stream must grant only the S3, S3 key and log statements."
  }

  assert {
    condition = [for statement in jsondecode(local.delivery_policy_json).Statement : statement.Resource if statement.Sid == "Logs"][0] == [
      "arn:aws:logs:eu-west-1:111122223333:log-group:/aws/kinesisfirehose/orders-dev-events:log-stream:DestinationDelivery",
      "arn:aws:logs:eu-west-1:111122223333:log-group:/aws/kinesisfirehose/orders-dev-events:log-stream:BackupDelivery",
    ]
    error_message = "logs:PutLogEvents must be scoped to the two log streams."
  }

  assert {
    condition = [for statement in jsondecode(local.delivery_policy_json).Statement : statement.Condition if statement.Sid == "S3Kms"][0] == {
      StringEquals = { "kms:ViaService" = "s3.eu-west-1.amazonaws.com" }
      StringLike   = { "kms:EncryptionContext:aws:s3:arn" = ["arn:aws:s3:::orders-dev-landing", "arn:aws:s3:::orders-dev-landing/*"] }
    }
    error_message = "S3 key use must be limited to S3 and the destination bucket's encryption context."
  }
}

run "extended_s3_full" {
  command = plan

  variables {
    destination = {
      extended_s3 = {
        s3 = {
          bucket_arn          = "arn:aws:s3:::orders-dev-landing"
          prefix              = "data/!{partitionKeyFromQuery:customer}/"
          error_output_prefix = "errors/!{firehose:error-output-type}/"
          buffering_size      = 64
          buffering_interval  = 60
          compression_format  = "UNCOMPRESSED"
        }
        file_extension       = ".parquet"
        dynamic_partitioning = {}
        format_conversion = {
          deserializer = { open_x_json = {} }
          serializer   = { parquet = {} }
          schema       = { database_name = "orders", table_name = "events" }
        }
      }
    }
    processing = {
      processors = [
        { type = "MetadataExtraction", parameters = { MetadataExtractionQuery = "{customer:.customer_id}", JsonParsingEngine = "JQ-1.6" } },
      ]
    }
    alarms = { create = true }
  }

  assert {
    condition     = aws_kinesis_firehose_delivery_stream.this.extended_s3_configuration[0].dynamic_partitioning_configuration[0].enabled && aws_kinesis_firehose_delivery_stream.this.extended_s3_configuration[0].dynamic_partitioning_configuration[0].retry_duration == 300
    error_message = "Dynamic partitioning must be enabled with the default 300 s retry."
  }

  assert {
    condition = alltrue([
      aws_kinesis_firehose_delivery_stream.this.extended_s3_configuration[0].data_format_conversion_configuration[0].enabled,
      aws_kinesis_firehose_delivery_stream.this.extended_s3_configuration[0].data_format_conversion_configuration[0].schema_configuration[0].catalog_id == "111122223333",
      aws_kinesis_firehose_delivery_stream.this.extended_s3_configuration[0].data_format_conversion_configuration[0].schema_configuration[0].version_id == "LATEST",
      length(aws_kinesis_firehose_delivery_stream.this.extended_s3_configuration[0].data_format_conversion_configuration[0].input_format_configuration[0].deserializer[0].open_x_json_ser_de) == 1,
      length(aws_kinesis_firehose_delivery_stream.this.extended_s3_configuration[0].data_format_conversion_configuration[0].output_format_configuration[0].serializer[0].parquet_ser_de) == 1,
    ])
    error_message = "Format conversion must use the caller's account catalog, LATEST, one deserializer and one serializer."
  }

  assert {
    condition = [for statement in jsondecode(local.delivery_policy_json).Statement : statement.Resource if statement.Sid == "Glue"][0] == [
      "arn:aws:glue:eu-west-1:111122223333:catalog",
      "arn:aws:glue:eu-west-1:111122223333:database/orders",
      "arn:aws:glue:eu-west-1:111122223333:table/orders/events",
    ]
    error_message = "Glue access must be scoped to the catalog, database and table."
  }

  assert {
    condition = alltrue([
      aws_kinesis_firehose_delivery_stream.this.extended_s3_configuration[0].processing_configuration[0].processors[0].type == "MetadataExtraction",
      length(aws_kinesis_firehose_delivery_stream.this.extended_s3_configuration[0].processing_configuration[0].processors[0].parameters) == 2,
    ])
    error_message = "Built-in processors must be passed through with their parameters."
  }

  assert {
    condition     = contains(keys(local.alarms), "format_conversion_failed_records") && contains(keys(local.alarms), "partition_count_exceeded")
    error_message = "Format conversion and dynamic partitioning must add their alarms."
  }
}

run "lambda_default_parameters_omitted" {
  command = plan

  variables {
    processing = {
      lambda = {
        function_arn            = "arn:aws:lambda:eu-west-1:111122223333:function:orders-dev-transform:3"
        buffer_size_mb          = 1
        buffer_interval_seconds = 60
        number_of_retries       = 3
      }
    }
    alarms = { create = true }
  }

  assert {
    condition     = jsonencode(local.processors) == jsonencode([{ type = "Lambda", parameters = [{ parameter_name = "LambdaArn", parameter_value = "arn:aws:lambda:eu-west-1:111122223333:function:orders-dev-transform:3" }] }])
    error_message = "Processor parameters equal to the AWS default must be omitted (provider permanent diff)."
  }

  assert {
    condition     = [for statement in jsondecode(local.delivery_policy_json).Statement : statement if statement.Sid == "Lambda"][0].Resource == ["arn:aws:lambda:eu-west-1:111122223333:function:orders-dev-transform:3"]
    error_message = "lambda:InvokeFunction must be scoped to the qualified function ARN."
  }

  assert {
    condition     = local.alarms.processing_lambda_failures.metric_name == "ExecuteProcessing.Success"
    error_message = "A Lambda transform must add the processing failure alarm."
  }
}

run "lambda_non_default_parameters_sent" {
  command = plan

  variables {
    processing = {
      lambda = {
        function_arn            = "arn:aws:lambda:eu-west-1:111122223333:function:orders-dev-transform:live"
        buffer_size_mb          = 0.5
        buffer_interval_seconds = 120
        number_of_retries       = 5
      }
      processors = [{ type = "RecordDeAggregation", parameters = { SubRecordType = "JSON" } }]
    }
  }

  assert {
    condition     = [for processor in local.processors : processor.type] == ["RecordDeAggregation", "Lambda"]
    error_message = "Built-in processors must come first, then the Lambda processor."
  }

  assert {
    condition = sort([for parameter in local.processors[1].parameters : "${parameter.parameter_name}=${parameter.parameter_value}"]) == sort([
      "LambdaArn=arn:aws:lambda:eu-west-1:111122223333:function:orders-dev-transform:live",
      "NumberOfRetries=5", "BufferSizeInMBs=0.5", "BufferIntervalInSeconds=120",
    ])
    error_message = "Non-default Lambda parameters must be sent."
  }
}

run "redshift_secret_only" {
  command = plan

  variables {
    destination = {
      redshift = {
        cluster_jdbcurl = "jdbc:redshift://orders.abc123.eu-west-1.redshift.amazonaws.com:5439/orders"
        data_table_name = "events"
        secret_arn      = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:orders/redshift-AbCdEf"
        password        = "must-be-dropped"
        username        = "must-be-dropped"
        s3              = { bucket_arn = "arn:aws:s3:::orders-dev-staging", compression_format = "GZIP" }
      }
    }
  }

  assert {
    condition = alltrue([
      aws_kinesis_firehose_delivery_stream.this.destination == "redshift",
      aws_kinesis_firehose_delivery_stream.this.redshift_configuration[0].secrets_manager_configuration[0].enabled,
      aws_kinesis_firehose_delivery_stream.this.redshift_configuration[0].secrets_manager_configuration[0].secret_arn == "arn:aws:secretsmanager:eu-west-1:111122223333:secret:orders/redshift-AbCdEf",
      aws_kinesis_firehose_delivery_stream.this.redshift_configuration[0].retry_duration == 3600,
    ])
    error_message = "Redshift must read credentials from the secret."
  }

  assert {
    condition     = aws_kinesis_firehose_delivery_stream.this.redshift_configuration[0].password == null && aws_kinesis_firehose_delivery_stream.this.redshift_configuration[0].username == null
    error_message = "No plain credential argument may be set; unknown input fields are dropped by the object type."
  }

  assert {
    condition     = aws_kinesis_firehose_delivery_stream.this.redshift_configuration[0].s3_configuration[0].kms_key_arn == var.kms_key_arn
    error_message = "The Redshift staging bucket must be encrypted with the caller's key."
  }

  assert {
    condition = [for statement in jsondecode(local.delivery_policy_json).Statement : statement if statement.Sid == "SecretKms"][0] == {
      Sid       = "SecretKms"
      Effect    = "Allow"
      Action    = ["kms:Decrypt"]
      Resource  = [var.kms_key_arn]
      Condition = { StringEquals = { "kms:ViaService" = "secretsmanager.eu-west-1.amazonaws.com" } }
    }
    error_message = "Without secret_kms_key_arn the secret key must fall back to kms_key_arn, used through Secrets Manager only."
  }

  assert {
    condition     = [for statement in jsondecode(local.delivery_policy_json).Statement : statement.Resource if statement.Sid == "Secret"][0] == ["arn:aws:secretsmanager:eu-west-1:111122223333:secret:orders/redshift-AbCdEf"]
    error_message = "GetSecretValue must be scoped to the one secret."
  }
}

run "opensearch_domain" {
  command = plan

  variables {
    destination = {
      opensearch = {
        domain_arn = "arn:aws:es:eu-west-1:111122223333:domain/orders-search"
        index_name = "events"
        s3         = { bucket_arn = "arn:aws:s3:::orders-dev-failed" }
      }
    }
    network = {
      subnet_ids         = ["subnet-0a1b2c3d4e5f60718"]
      security_group_ids = ["sg-0a1b2c3d4e5f60718"]
    }
    alarms = { create = true }
  }

  assert {
    condition = alltrue([
      aws_kinesis_firehose_delivery_stream.this.opensearch_configuration[0].index_rotation_period == "OneDay",
      aws_kinesis_firehose_delivery_stream.this.opensearch_configuration[0].s3_backup_mode == "FailedDocumentsOnly",
      aws_kinesis_firehose_delivery_stream.this.opensearch_configuration[0].s3_configuration[0].kms_key_arn == var.kms_key_arn,
      length(aws_kinesis_firehose_delivery_stream.this.opensearch_configuration[0].vpc_config) == 1,
    ])
    error_message = "OpenSearch must use the defaults, the caller's key on S3 and the VPC config."
  }

  assert {
    condition     = [for statement in jsondecode(local.delivery_policy_json).Statement : statement.Resource if statement.Sid == "OpenSearch"][0] == ["arn:aws:es:eu-west-1:111122223333:domain/orders-search"]
    error_message = "OpenSearch describe actions must be scoped to the domain."
  }

  assert {
    condition = alltrue([
      local.alarms.destination_auth_failure.metric_name == "DeliveryToAmazonOpenSearchService.AuthFailure",
      local.alarms.destination_delivery_rejected.metric_name == "DeliveryToAmazonOpenSearchService.DeliveryRejected",
      local.alarms.delivery_data_freshness.metric_name == "DeliveryToAmazonOpenSearchService.DataFreshness",
    ])
    error_message = "OpenSearch must add the auth-failure and delivery-rejected alarms."
  }
}

run "opensearch_cluster_endpoint_no_describe_statement" {
  command = plan

  variables {
    destination = {
      opensearch = {
        cluster_endpoint = "https://search-orders.eu-west-1.es.amazonaws.com"
        index_name       = "events"
        s3               = { bucket_arn = "arn:aws:s3:::orders-dev-failed" }
      }
    }
  }

  assert {
    condition     = !contains([for statement in jsondecode(local.delivery_policy_json).Statement : statement.Sid], "OpenSearch")
    error_message = "With a cluster endpoint there is no domain ARN to grant describe actions on."
  }
}

run "opensearchserverless_collection" {
  command = plan

  variables {
    destination = {
      opensearchserverless = {
        collection_arn      = "arn:aws:aoss:eu-west-1:111122223333:collection/abc123def456"
        collection_endpoint = "https://abc123def456.eu-west-1.aoss.amazonaws.com"
        index_name          = "events"
        s3_backup_mode      = "AllDocuments"
        s3                  = { bucket_arn = "arn:aws:s3:::orders-dev-failed" }
      }
    }
    alarms = { create = true }
  }

  assert {
    condition     = aws_kinesis_firehose_delivery_stream.this.opensearchserverless_configuration[0].s3_configuration[0].kms_key_arn == var.kms_key_arn
    error_message = "The Serverless backup bucket must be encrypted with the caller's key."
  }

  assert {
    condition     = [for statement in jsondecode(local.delivery_policy_json).Statement : statement if statement.Sid == "OpenSearchServerless"][0].Resource == ["arn:aws:aoss:eu-west-1:111122223333:collection/abc123def456"]
    error_message = "aoss:APIAccessAll must be scoped to the collection."
  }

  assert {
    condition     = local.alarms.destination_auth_failure.metric_name == "DeliveryToAmazonOpenSearchServerless.AuthFailure" && contains(keys(local.alarms), "backup_success")
    error_message = "Serverless must add the auth-failure alarm, and AllDocuments must add the backup alarm."
  }
}

run "http_endpoint_with_secret" {
  command = plan

  variables {
    destination = {
      http_endpoint = {
        url                = "https://intake.example.com/firehose"
        name               = "intake"
        content_encoding   = "GZIP"
        common_attributes  = { env = "dev" }
        secret_arn         = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:orders/intake-AbCdEf"
        secret_kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/7a8b9c0d-1e2f-4a3b-9c4d-5e6f7a8b9c0d"
        access_key         = "must-be-dropped"
        s3                 = { bucket_arn = "arn:aws:s3:::orders-dev-failed" }
      }
    }
    alarms = { create = true }
  }

  assert {
    condition = alltrue([
      aws_kinesis_firehose_delivery_stream.this.http_endpoint_configuration[0].access_key == null,
      aws_kinesis_firehose_delivery_stream.this.http_endpoint_configuration[0].secrets_manager_configuration[0].enabled,
      aws_kinesis_firehose_delivery_stream.this.http_endpoint_configuration[0].request_configuration[0].content_encoding == "GZIP",
      aws_kinesis_firehose_delivery_stream.this.http_endpoint_configuration[0].s3_configuration[0].kms_key_arn == var.kms_key_arn,
    ])
    error_message = "HTTP endpoints must use the secret, never access_key, and encrypt the backup bucket."
  }

  assert {
    condition     = [for statement in jsondecode(local.delivery_policy_json).Statement : statement.Resource if statement.Sid == "SecretKms"][0] == ["arn:aws:kms:eu-west-1:111122223333:key/7a8b9c0d-1e2f-4a3b-9c4d-5e6f7a8b9c0d"]
    error_message = "An explicit secret_kms_key_arn must be used for the secret's key."
  }

  assert {
    condition     = local.alarms.delivery_success.statistic == "Minimum" && local.alarms.delivery_success.metric_name == "DeliveryToHttpEndpoint.Success"
    error_message = "HTTP endpoint delivery success uses the Minimum statistic."
  }
}

run "http_endpoint_without_secret" {
  command = plan

  variables {
    destination = {
      http_endpoint = {
        url = "https://intake.example.com/firehose"
        s3  = { bucket_arn = "arn:aws:s3:::orders-dev-failed" }
      }
    }
  }

  assert {
    condition     = length(aws_kinesis_firehose_delivery_stream.this.http_endpoint_configuration[0].secrets_manager_configuration) == 0 && !contains([for statement in jsondecode(local.delivery_policy_json).Statement : statement.Sid], "Secret")
    error_message = "Without secret_arn there must be no secret block and no secret statement."
  }
}

run "splunk_secret_only" {
  command = plan

  variables {
    destination = {
      splunk = {
        hec_endpoint = "https://splunk.example.com:8088"
        secret_arn   = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:orders/splunk-AbCdEf"
        hec_token    = "must-be-dropped"
        s3           = { bucket_arn = "arn:aws:s3:::orders-dev-failed" }
      }
    }
  }

  assert {
    condition = alltrue([
      aws_kinesis_firehose_delivery_stream.this.splunk_configuration[0].hec_token == null,
      aws_kinesis_firehose_delivery_stream.this.splunk_configuration[0].secrets_manager_configuration[0].enabled,
      aws_kinesis_firehose_delivery_stream.this.splunk_configuration[0].hec_endpoint_type == "Raw",
      aws_kinesis_firehose_delivery_stream.this.splunk_configuration[0].hec_acknowledgment_timeout == 180,
      aws_kinesis_firehose_delivery_stream.this.splunk_configuration[0].buffering_interval == 60,
      aws_kinesis_firehose_delivery_stream.this.splunk_configuration[0].s3_configuration[0].kms_key_arn == var.kms_key_arn,
    ])
    error_message = "Splunk must use the secret, never hec_token, with the provider defaults and the caller's key on S3."
  }
}

run "waf_logs_prefix" {
  command = plan

  variables {
    waf_logs_prefix = true
  }

  assert {
    condition     = aws_kinesis_firehose_delivery_stream.this.name == "aws-waf-logs-orders-dev-events" && aws_kinesis_firehose_delivery_stream.this.tags["Name"] == "orders-dev-events"
    error_message = "waf_logs_prefix must prefix the stream name only; the Name tag keeps the rendered name."
  }

  assert {
    condition     = local.log_group_name == "/aws/kinesisfirehose/aws-waf-logs-orders-dev-events"
    error_message = "The error log group must follow the stream name."
  }
}

# ---------------------------------------------------------------------------------------------
# Negative: cross-input rules X1 to X15
# ---------------------------------------------------------------------------------------------

run "x1_no_destination_rejected" {
  command = plan

  variables {
    destination = {}
  }

  expect_failures = [var.destination]
}

run "x1_two_destinations_rejected" {
  command = plan

  variables {
    destination = {
      extended_s3 = { s3 = { bucket_arn = "arn:aws:s3:::orders-dev-landing" } }
      http_endpoint = {
        url = "https://intake.example.com/firehose"
        s3  = { bucket_arn = "arn:aws:s3:::orders-dev-failed" }
      }
    }
  }

  expect_failures = [var.destination]
}

run "x3_dynamic_partitioning_without_expression_rejected" {
  command = plan

  variables {
    destination = {
      extended_s3 = {
        s3                   = { bucket_arn = "arn:aws:s3:::orders-dev-landing", prefix = "data/", error_output_prefix = "errors/" }
        dynamic_partitioning = {}
      }
    }
  }

  expect_failures = [var.destination]
}

run "x3_dynamic_partitioning_without_error_prefix_rejected" {
  command = plan

  variables {
    destination = {
      extended_s3 = {
        s3                   = { bucket_arn = "arn:aws:s3:::orders-dev-landing", prefix = "data/!{partitionKeyFromQuery:customer}/" }
        dynamic_partitioning = {}
      }
    }
  }

  expect_failures = [var.destination]
}

run "x4_redshift_staging_expression_rejected" {
  command = plan

  variables {
    destination = {
      redshift = {
        cluster_jdbcurl = "jdbc:redshift://orders.abc123.eu-west-1.redshift.amazonaws.com:5439/orders"
        data_table_name = "events"
        secret_arn      = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:orders/redshift-AbCdEf"
        s3              = { bucket_arn = "arn:aws:s3:::orders-dev-staging", prefix = "!{timestamp:yyyy}/" }
      }
    }
  }

  expect_failures = [var.destination]
}

run "x4_redshift_staging_error_prefix_rejected" {
  command = plan

  variables {
    destination = {
      redshift = {
        cluster_jdbcurl = "jdbc:redshift://orders.abc123.eu-west-1.redshift.amazonaws.com:5439/orders"
        data_table_name = "events"
        secret_arn      = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:orders/redshift-AbCdEf"
        s3              = { bucket_arn = "arn:aws:s3:::orders-dev-staging", error_output_prefix = "errors/" }
      }
    }
  }

  expect_failures = [var.destination]
}

run "x4_redshift_staging_compression_rejected" {
  command = plan

  variables {
    destination = {
      redshift = {
        cluster_jdbcurl = "jdbc:redshift://orders.abc123.eu-west-1.redshift.amazonaws.com:5439/orders"
        data_table_name = "events"
        secret_arn      = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:orders/redshift-AbCdEf"
        s3              = { bucket_arn = "arn:aws:s3:::orders-dev-staging", compression_format = "Snappy" }
      }
    }
  }

  expect_failures = [var.destination]
}

run "x5_error_prefix_without_error_output_type_rejected" {
  command = plan

  variables {
    destination = {
      extended_s3 = {
        s3 = { bucket_arn = "arn:aws:s3:::orders-dev-landing", error_output_prefix = "errors/!{timestamp:yyyy}/" }
      }
    }
  }

  expect_failures = [var.destination]
}

run "x6_opensearch_both_targets_rejected" {
  command = plan

  variables {
    destination = {
      opensearch = {
        domain_arn       = "arn:aws:es:eu-west-1:111122223333:domain/orders-search"
        cluster_endpoint = "https://search-orders.eu-west-1.es.amazonaws.com"
        index_name       = "events"
        s3               = { bucket_arn = "arn:aws:s3:::orders-dev-failed" }
      }
    }
  }

  expect_failures = [var.destination]
}

run "x6_opensearch_no_target_rejected" {
  command = plan

  variables {
    destination = {
      opensearch = {
        index_name = "events"
        s3         = { bucket_arn = "arn:aws:s3:::orders-dev-failed" }
      }
    }
  }

  expect_failures = [var.destination]
}

run "x7_network_with_s3_rejected" {
  command = plan

  variables {
    network = {
      subnet_ids         = ["subnet-0a1b2c3d4e5f60718"]
      security_group_ids = ["sg-0a1b2c3d4e5f60718"]
    }
  }

  expect_failures = [var.network]
}

run "x7_network_with_http_endpoint_rejected" {
  command = plan

  variables {
    destination = {
      http_endpoint = {
        url = "https://intake.example.com/firehose"
        s3  = { bucket_arn = "arn:aws:s3:::orders-dev-failed" }
      }
    }
    network = {
      subnet_ids         = ["subnet-0a1b2c3d4e5f60718"]
      security_group_ids = ["sg-0a1b2c3d4e5f60718"]
    }
  }

  expect_failures = [var.network]
}

run "x8_redshift_without_secret_rejected" {
  command = plan

  variables {
    destination = {
      redshift = {
        cluster_jdbcurl = "jdbc:redshift://orders.abc123.eu-west-1.redshift.amazonaws.com:5439/orders"
        data_table_name = "events"
        s3              = { bucket_arn = "arn:aws:s3:::orders-dev-staging" }
      }
    }
  }

  expect_failures = [var.destination]
}

run "x8_splunk_without_secret_rejected" {
  command = plan

  variables {
    destination = {
      splunk = {
        hec_endpoint = "https://splunk.example.com:8088"
        s3           = { bucket_arn = "arn:aws:s3:::orders-dev-failed" }
      }
    }
  }

  expect_failures = [var.destination]
}

run "x9_backup_enabled_without_target_rejected" {
  command = plan

  variables {
    destination = {
      extended_s3 = {
        s3             = { bucket_arn = "arn:aws:s3:::orders-dev-landing" }
        s3_backup_mode = "Enabled"
      }
    }
  }

  expect_failures = [var.destination]
}

run "x9_backup_target_without_enabled_rejected" {
  command = plan

  variables {
    destination = {
      extended_s3 = {
        s3        = { bucket_arn = "arn:aws:s3:::orders-dev-landing" }
        s3_backup = { bucket_arn = "arn:aws:s3:::orders-dev-backup" }
      }
    }
  }

  expect_failures = [var.destination]
}

run "x10_two_deserializers_rejected" {
  command = plan

  variables {
    destination = {
      extended_s3 = {
        s3 = { bucket_arn = "arn:aws:s3:::orders-dev-landing", buffering_size = 64 }
        format_conversion = {
          deserializer = { open_x_json = {}, hive_json = {} }
          serializer   = { parquet = {} }
          schema       = { database_name = "orders", table_name = "events" }
        }
      }
    }
  }

  expect_failures = [var.destination]
}

run "x10_no_serializer_rejected" {
  command = plan

  variables {
    destination = {
      extended_s3 = {
        s3 = { bucket_arn = "arn:aws:s3:::orders-dev-landing", buffering_size = 64 }
        format_conversion = {
          deserializer = { hive_json = {} }
          serializer   = {}
          schema       = { database_name = "orders", table_name = "events" }
        }
      }
    }
  }

  expect_failures = [var.destination]
}

run "x11_kinesis_source_without_key_rejected" {
  command = plan

  variables {
    stream_source = {
      kinesis_stream = { stream_arn = "arn:aws:kinesis:eu-west-1:111122223333:stream/orders-dev-ingest" }
    }
  }

  expect_failures = [var.stream_source]
}

run "x12_unqualified_lambda_rejected" {
  command = plan

  variables {
    processing = {
      lambda = { function_arn = "arn:aws:lambda:eu-west-1:111122223333:function:orders-dev-transform" }
    }
  }

  expect_failures = [var.processing]
}

run "x13_http_url_rejected" {
  command = plan

  variables {
    destination = {
      http_endpoint = {
        url = "http://intake.example.com/firehose"
        s3  = { bucket_arn = "arn:aws:s3:::orders-dev-failed" }
      }
    }
  }

  expect_failures = [var.destination]
}

run "x14_waf_prefix_with_kinesis_rejected" {
  command = plan

  variables {
    waf_logs_prefix = true
    stream_source = {
      kinesis_stream = {
        stream_arn  = "arn:aws:kinesis:eu-west-1:111122223333:stream/orders-dev-ingest"
        kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/5e6f7a8b-9c0d-4e1f-8a2b-3c4d5e6f7a8b"
      }
    }
  }

  expect_failures = [var.waf_logs_prefix]
}

run "x15_format_conversion_buffer_below_64_rejected" {
  command = plan

  variables {
    destination = {
      extended_s3 = {
        s3 = { bucket_arn = "arn:aws:s3:::orders-dev-landing", buffering_size = 63 }
        format_conversion = {
          deserializer = { open_x_json = {} }
          serializer   = { parquet = {} }
          schema       = { database_name = "orders", table_name = "events" }
        }
      }
    }
  }

  expect_failures = [var.destination]
}

run "x15_format_conversion_disabled_small_buffer_allowed" {
  command = plan

  variables {
    destination = {
      extended_s3 = {
        s3 = { bucket_arn = "arn:aws:s3:::orders-dev-landing" }
        format_conversion = {
          enabled      = false
          deserializer = { open_x_json = {} }
          serializer   = { parquet = {} }
          schema       = { database_name = "orders", table_name = "events" }
        }
      }
    }
  }

  assert {
    condition = alltrue([
      aws_kinesis_firehose_delivery_stream.this.extended_s3_configuration[0].buffering_size == 5,
      !aws_kinesis_firehose_delivery_stream.this.extended_s3_configuration[0].data_format_conversion_configuration[0].enabled,
    ])
    error_message = "The 64 MB minimum applies only while format conversion is enabled."
  }
}

run "x16_format_conversion_compression_rejected" {
  command = plan

  variables {
    destination = {
      extended_s3 = {
        s3 = { bucket_arn = "arn:aws:s3:::orders-dev-landing", buffering_size = 64, compression_format = "GZIP" }
        format_conversion = {
          deserializer = { open_x_json = {} }
          serializer   = { parquet = {} }
          schema       = { database_name = "orders", table_name = "events" }
        }
      }
    }
  }

  expect_failures = [var.destination]
}

run "http_endpoint_buffer_above_64_rejected" {
  command = plan

  variables {
    destination = {
      http_endpoint = {
        url            = "https://example.com/ingest"
        name           = "ingest"
        buffering_size = 65
        s3             = { bucket_arn = "arn:aws:s3:::orders-dev-landing" }
      }
    }
  }

  expect_failures = [var.destination]
}

# ---------------------------------------------------------------------------------------------
# Negative: ranges, formats and other field checks
# ---------------------------------------------------------------------------------------------

run "s3_buffering_size_rejected" {
  command = plan

  variables {
    destination = {
      extended_s3 = { s3 = { bucket_arn = "arn:aws:s3:::orders-dev-landing", buffering_size = 129 } }
    }
  }

  expect_failures = [var.destination]
}

run "s3_buffering_interval_rejected" {
  command = plan

  variables {
    destination = {
      extended_s3 = { s3 = { bucket_arn = "arn:aws:s3:::orders-dev-landing", buffering_interval = 30 } }
    }
  }

  expect_failures = [var.destination]
}

run "s3_bucket_arn_rejected" {
  command = plan

  variables {
    destination = {
      extended_s3 = { s3 = { bucket_arn = "orders-dev-landing" } }
    }
  }

  expect_failures = [var.destination]
}

run "s3_compression_rejected" {
  command = plan

  variables {
    destination = {
      extended_s3 = { s3 = { bucket_arn = "arn:aws:s3:::orders-dev-landing", compression_format = "BZIP2" } }
    }
  }

  expect_failures = [var.destination]
}

run "s3_prefix_length_rejected" {
  command = plan

  variables {
    destination = {
      extended_s3 = {
        s3 = {
          bucket_arn = "arn:aws:s3:::orders-dev-landing"
          prefix     = "${join("", [for index in range(1024) : "p"])}p"
        }
      }
    }
  }

  expect_failures = [var.destination]
}

run "extended_s3_file_extension_rejected" {
  command = plan

  variables {
    destination = {
      extended_s3 = {
        s3             = { bucket_arn = "arn:aws:s3:::orders-dev-landing" }
        file_extension = "json"
      }
    }
  }

  expect_failures = [var.destination]
}

run "format_conversion_values_rejected" {
  command = plan

  variables {
    destination = {
      extended_s3 = {
        s3 = { bucket_arn = "arn:aws:s3:::orders-dev-landing", buffering_size = 64 }
        format_conversion = {
          deserializer = { open_x_json = {} }
          serializer   = { orc = { compression = "LZO" } }
          schema       = { database_name = "orders", table_name = "events" }
        }
      }
    }
  }

  expect_failures = [var.destination]
}

run "redshift_jdbc_rejected" {
  command = plan

  variables {
    destination = {
      redshift = {
        cluster_jdbcurl = "postgres://orders:5439/orders"
        data_table_name = "events"
        secret_arn      = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:orders/redshift-AbCdEf"
        s3              = { bucket_arn = "arn:aws:s3:::orders-dev-staging" }
      }
    }
  }

  expect_failures = [var.destination]
}

run "opensearch_fields_rejected" {
  command = plan

  variables {
    destination = {
      opensearch = {
        domain_arn            = "arn:aws:es:eu-west-1:111122223333:domain/orders-search"
        index_name            = "events"
        index_rotation_period = "OneYear"
        s3                    = { bucket_arn = "arn:aws:s3:::orders-dev-failed" }
      }
    }
  }

  expect_failures = [var.destination]
}

run "opensearchserverless_fields_rejected" {
  command = plan

  variables {
    destination = {
      opensearchserverless = {
        collection_arn      = "arn:aws:es:eu-west-1:111122223333:domain/orders-search"
        collection_endpoint = "https://abc123def456.eu-west-1.aoss.amazonaws.com"
        index_name          = "events"
        s3                  = { bucket_arn = "arn:aws:s3:::orders-dev-failed" }
      }
    }
  }

  expect_failures = [var.destination]
}

run "splunk_ack_timeout_rejected" {
  command = plan

  variables {
    destination = {
      splunk = {
        hec_endpoint               = "https://splunk.example.com:8088"
        hec_acknowledgment_timeout = 120
        secret_arn                 = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:orders/splunk-AbCdEf"
        s3                         = { bucket_arn = "arn:aws:s3:::orders-dev-failed" }
      }
    }
  }

  expect_failures = [var.destination]
}

run "secret_arn_rejected" {
  command = plan

  variables {
    destination = {
      splunk = {
        hec_endpoint = "https://splunk.example.com:8088"
        secret_arn   = "orders/splunk"
        s3           = { bucket_arn = "arn:aws:s3:::orders-dev-failed" }
      }
    }
  }

  expect_failures = [var.destination]
}

run "s3_backup_mode_rejected" {
  command = plan

  variables {
    destination = {
      opensearchserverless = {
        collection_arn      = "arn:aws:aoss:eu-west-1:111122223333:collection/abc123def456"
        collection_endpoint = "https://abc123def456.eu-west-1.aoss.amazonaws.com"
        index_name          = "events"
        s3_backup_mode      = "Enabled"
        s3                  = { bucket_arn = "arn:aws:s3:::orders-dev-failed" }
      }
    }
  }

  expect_failures = [var.destination]
}

run "opensearch_buffering_size_rejected" {
  command = plan

  variables {
    destination = {
      opensearch = {
        domain_arn     = "arn:aws:es:eu-west-1:111122223333:domain/orders-search"
        index_name     = "events"
        buffering_size = 101
        s3             = { bucket_arn = "arn:aws:s3:::orders-dev-failed" }
      }
    }
  }

  expect_failures = [var.destination]
}

run "splunk_buffering_interval_rejected" {
  command = plan

  variables {
    destination = {
      splunk = {
        hec_endpoint       = "https://splunk.example.com:8088"
        buffering_interval = 61
        secret_arn         = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:orders/splunk-AbCdEf"
        s3                 = { bucket_arn = "arn:aws:s3:::orders-dev-failed" }
      }
    }
  }

  expect_failures = [var.destination]
}

run "retry_duration_rejected" {
  command = plan

  variables {
    destination = {
      http_endpoint = {
        url            = "https://intake.example.com/firehose"
        retry_duration = 7201
        s3             = { bucket_arn = "arn:aws:s3:::orders-dev-failed" }
      }
    }
  }

  expect_failures = [var.destination]
}

run "lambda_buffer_size_rejected" {
  command = plan

  variables {
    processing = {
      lambda = {
        function_arn   = "arn:aws:lambda:eu-west-1:111122223333:function:orders-dev-transform:3"
        buffer_size_mb = 4
      }
    }
  }

  expect_failures = [var.processing]
}

run "lambda_buffer_interval_rejected" {
  command = plan

  variables {
    processing = {
      lambda = {
        function_arn            = "arn:aws:lambda:eu-west-1:111122223333:function:orders-dev-transform:3"
        buffer_interval_seconds = 901
      }
    }
  }

  expect_failures = [var.processing]
}

run "processor_lambda_type_rejected" {
  command = plan

  variables {
    processing = {
      processors = [{ type = "Lambda" }]
    }
  }

  expect_failures = [var.processing]
}

run "processor_parameter_rejected" {
  command = plan

  variables {
    processing = {
      processors = [{ type = "RecordDeAggregation", parameters = { RoleArn = "arn:aws:iam::111122223333:role/other" } }]
    }
  }

  expect_failures = [var.processing]
}

run "kinesis_stream_arn_rejected" {
  command = plan

  variables {
    stream_source = {
      kinesis_stream = {
        stream_arn  = "orders-dev-ingest"
        kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/5e6f7a8b-9c0d-4e1f-8a2b-3c4d5e6f7a8b"
      }
    }
  }

  expect_failures = [var.stream_source]
}

run "kinesis_key_alias_rejected" {
  command = plan

  variables {
    stream_source = {
      kinesis_stream = {
        stream_arn  = "arn:aws:kinesis:eu-west-1:111122223333:stream/orders-dev-ingest"
        kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:alias/aws/kinesis"
      }
    }
  }

  expect_failures = [var.stream_source]
}

run "network_bad_subnet_rejected" {
  command = plan

  variables {
    destination = {
      opensearch = {
        domain_arn = "arn:aws:es:eu-west-1:111122223333:domain/orders-search"
        index_name = "events"
        s3         = { bucket_arn = "arn:aws:s3:::orders-dev-failed" }
      }
    }
    network = {
      subnet_ids         = ["subnet-xyz"]
      security_group_ids = ["sg-0a1b2c3d4e5f60718"]
    }
  }

  expect_failures = [var.network]
}

run "network_bad_security_group_rejected" {
  command = plan

  variables {
    destination = {
      opensearch = {
        domain_arn = "arn:aws:es:eu-west-1:111122223333:domain/orders-search"
        index_name = "events"
        s3         = { bucket_arn = "arn:aws:s3:::orders-dev-failed" }
      }
    }
    network = {
      subnet_ids         = ["subnet-0a1b2c3d4e5f60718"]
      security_group_ids = []
    }
  }

  expect_failures = [var.network]
}

run "logging_retention_rejected" {
  command = plan

  variables {
    logging = { retention_in_days = 10 }
  }

  expect_failures = [var.logging]
}

run "tags_over_46_rejected" {
  command = plan

  variables {
    tags = { for index in range(47) : "key${index}" => "value" }
  }

  expect_failures = [var.tags]
}

run "tags_bad_characters_rejected" {
  command = plan

  variables {
    tags = { "Cost%Centre" = "1234" }
  }

  expect_failures = [var.tags]
}

run "tags_aws_prefix_rejected" {
  command = plan

  variables {
    tags = { "AWS:Owner" = "me" }
  }

  expect_failures = [var.tags]
}

run "tags_governance_case_variant_rejected" {
  command = plan

  variables {
    tags = { managedby = "hand" }
  }

  expect_failures = [var.tags]
}
