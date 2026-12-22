# Unit tests for analytics/kinesis. Mock provider only: no credentials, no AWS calls.
# Account 111122223333, Region us-east-1. 000000000000 stands for a foreign account.
# override_during = plan makes the mocked computed values (stream and consumer ARNs) known at
# plan, so the policy documents can be asserted.

mock_provider "aws" {
  override_during = plan

  mock_resource "aws_kinesis_stream" {
    defaults = {
      arn = "arn:aws:kinesis:us-east-1:111122223333:stream/orders-dev-events"
      id  = "arn:aws:kinesis:us-east-1:111122223333:stream/orders-dev-events"
    }
  }

  mock_resource "aws_kinesis_stream_consumer" {
    defaults = {
      arn = "arn:aws:kinesis:us-east-1:111122223333:stream/orders-dev-events/consumer/orders-dev-events-analytics:1700000000"
      id  = "arn:aws:kinesis:us-east-1:111122223333:stream/orders-dev-events/consumer/orders-dev-events-analytics:1700000000"
    }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = {
      arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:orders-dev-events"
    }
  }
}

override_data {
  target = data.aws_caller_identity.current
  values = {
    account_id = "111122223333"
    arn        = "arn:aws:iam::111122223333:role/deployer"
    user_id    = "AROAEXAMPLEDEPLOYER"
  }
}

override_data {
  target = data.aws_partition.current
  values = {
    partition  = "aws"
    dns_suffix = "amazonaws.com"
  }
}

override_data {
  target = data.aws_kms_key.this
  values = {
    arn                      = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
    id                       = "0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
    key_id                   = "0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
    aws_account_id           = "111122223333"
    enabled                  = true
    key_state                = "Enabled"
    key_manager              = "CUSTOMER"
    key_spec                 = "SYMMETRIC_DEFAULT"
    customer_master_key_spec = "SYMMETRIC_DEFAULT"
    key_usage                = "ENCRYPT_DECRYPT"
  }
}

variables {
  application = "orders"
  environment = "dev"
  name        = "events"
  kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
}

# ---------------------------------------------------------------------------
# Baseline B1 to B8
# ---------------------------------------------------------------------------

run "b1_defaults" {
  command = plan

  assert {
    condition     = aws_kinesis_stream.this.name == "orders-dev-events"
    error_message = "The stream must be named <application>-<environment>-<name>."
  }

  assert {
    condition     = aws_kinesis_stream.this.encryption_type == "KMS"
    error_message = "The stream must always use encryption_type KMS."
  }

  assert {
    condition     = aws_kinesis_stream.this.kms_key_id == "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
    error_message = "The stream must be encrypted with the checked key ARN."
  }

  assert {
    condition     = aws_kinesis_stream.this.stream_mode_details[0].stream_mode == "ON_DEMAND" && aws_kinesis_stream.this.shard_count == null
    error_message = "The default capacity must be on-demand with no shard_count."
  }

  assert {
    condition     = aws_kinesis_stream.this.retention_period == 24
    error_message = "The default retention must be 24 hours."
  }

  assert {
    condition     = aws_kinesis_stream.this.enforce_consumer_deletion == false
    error_message = "enforce_consumer_deletion must default to false."
  }

  assert {
    # max_record_size_in_kib is optional and computed, so the mock fills it; only the input default is checked.
    condition     = length(aws_kinesis_stream.this.shard_level_metrics) == 0 && var.stream.max_record_size_in_kib == null
    error_message = "No shard-level metrics and no max record size by default."
  }

  assert {
    condition     = length(aws_kinesis_stream_consumer.this) == 0 && length(aws_kinesis_resource_policy.stream) == 0 && length(aws_kinesis_resource_policy.consumer) == 0
    error_message = "No consumer and no resource policy without role maps."
  }

  assert {
    condition     = length(local.alarms) == 0 && length(output.alarm_arns) == 0
    error_message = "Alarms must be off by default."
  }

  assert {
    condition     = output.kms_key_arn == "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
    error_message = "kms_key_arn must echo the checked key ARN."
  }

  assert {
    condition     = output.id == output.arn && output.stream_arn == output.arn && output.arn == "arn:aws:kinesis:us-east-1:111122223333:stream/orders-dev-events"
    error_message = "id, arn and stream_arn must all be the stream ARN."
  }

  assert {
    condition     = output.name == "orders-dev-events" && length(output.consumer_arns) == 0 && length(output.consumer_efo_policy_json) == 0
    error_message = "name must be the stream name and the consumer outputs empty."
  }

  assert {
    condition = aws_kinesis_stream.this.tags == tomap({
      Application = "orders"
      Environment = "dev"
      Name        = "orders-dev-events"
      ManagedBy   = "Terraform"
    })
    error_message = "The stream must carry exactly the four mandatory tags by default."
  }
}

run "b2_caller_tags" {
  command = plan

  variables {
    tags      = { Team = "data", CostCentre = "cc-42" }
    consumers = { analytics = {} }
  }

  assert {
    condition     = aws_kinesis_stream.this.tags["Team"] == "data" && aws_kinesis_stream.this.tags["CostCentre"] == "cc-42"
    error_message = "Caller tags must reach the stream."
  }

  assert {
    condition     = aws_kinesis_stream_consumer.this["analytics"].tags["Team"] == "data" && aws_kinesis_stream_consumer.this["analytics"].tags["Name"] == "orders-dev-events-analytics"
    error_message = "Caller tags must reach the consumer, whose Name tag is the consumer name <stream name>-<key>."
  }
}

run "b3_tag_precedence" {
  command = plan

  variables {
    tags = {
      Application = "other"
      Environment = "prod"
      Name        = "renamed"
      ManagedBy   = "someone"
      Team        = "data"
    }
  }

  assert {
    condition = aws_kinesis_stream.this.tags == tomap({
      Application = "orders"
      Environment = "dev"
      Name        = "orders-dev-events"
      ManagedBy   = "Terraform"
      Team        = "data"
    })
    error_message = "Governance tags must win over caller tags."
  }
}

run "b4_environment_label" {
  command = plan

  variables {
    environment = "prod"
  }

  assert {
    condition     = aws_kinesis_stream.this.name == "orders-prod-events" && aws_kinesis_stream.this.tags["Environment"] == "prod"
    error_message = "environment only changes the name and the Environment tag."
  }

  assert {
    condition = alltrue([
      aws_kinesis_stream.this.stream_mode_details[0].stream_mode == "ON_DEMAND",
      aws_kinesis_stream.this.retention_period == 24,
      aws_kinesis_stream.this.enforce_consumer_deletion == false,
      length(local.alarms) == 0,
    ])
    error_message = "No default may depend on environment."
  }
}

run "b5_name_length_128_passes" {
  command = plan

  variables {
    # orders-dev- is 11 characters, so a 117-character name renders 128.
    name = "n${join("", [for i in range(29) : "abcd"])}"
  }

  assert {
    condition     = length(aws_kinesis_stream.this.name) == 128
    error_message = "A 128-character stream name must be accepted."
  }
}

run "b5_name_length_129_fails" {
  command = plan

  variables {
    name = "nn${join("", [for i in range(29) : "abcd"])}"
  }

  expect_failures = [var.name]
}

run "b6_key_given_as_id" {
  command = plan

  variables {
    kms_key_arn = "0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
  }

  assert {
    condition     = aws_kinesis_stream.this.kms_key_id == "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
    error_message = "A key ID must be resolved to the key ARN on the stream."
  }

  assert {
    condition     = output.kms_key_arn == "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
    error_message = "kms_key_arn must be the ARN even when a key ID was given."
  }
}

run "b6_key_multi_region_id" {
  command = plan

  variables {
    kms_key_arn = "mrk-1234abcd12ab34cd56ef1234567890ab"
  }

  assert {
    condition     = aws_kinesis_stream.this.encryption_type == "KMS"
    error_message = "A multi-Region key ID must be accepted."
  }
}

run "b6_key_alias_name_fails" {
  command = plan

  variables {
    kms_key_arn = "alias/orders-dev-data"
  }

  expect_failures = [var.kms_key_arn]
}

run "b6_key_alias_arn_fails" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:alias/orders-dev-data"
  }

  expect_failures = [var.kms_key_arn]
}

run "b6_key_aws_managed_alias_fails" {
  command = plan

  variables {
    kms_key_arn = "alias/aws/kinesis"
  }

  expect_failures = [var.kms_key_arn]
}

# A missing or null kms_key_arn is a hard Terraform error (required, nullable = false) raised
# before any validation runs, so expect_failures cannot catch it. The empty string is the
# closest testable case and must fail the key ARN or key ID validation.
run "kms_key_empty_fails" {
  command = plan

  variables {
    kms_key_arn = ""
  }

  expect_failures = [var.kms_key_arn]
}

run "b6_key_disabled_fails" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      aws_account_id = "111122223333"
      enabled        = false
      key_state      = "Disabled"
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "b6_key_pending_deletion_fails" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      aws_account_id = "111122223333"
      enabled        = false
      key_state      = "PendingDeletion"
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "b6_key_aws_managed_fails" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      aws_account_id = "111122223333"
      enabled        = true
      key_state      = "Enabled"
      key_manager    = "AWS"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "b6_key_rsa_fails" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      aws_account_id = "111122223333"
      enabled        = true
      key_state      = "Enabled"
      key_manager    = "CUSTOMER"
      key_spec       = "RSA_2048"
      key_usage      = "ENCRYPT_DECRYPT"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "b6_key_hmac_fails" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      aws_account_id = "111122223333"
      enabled        = true
      key_state      = "Enabled"
      key_manager    = "CUSTOMER"
      key_spec       = "HMAC_256"
      key_usage      = "GENERATE_VERIFY_MAC"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

# Trips only the key_usage postcondition: the spec is allowed, the usage is not.
run "b6_key_sign_verify_usage_fails" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      aws_account_id = "111122223333"
      enabled        = true
      key_state      = "Enabled"
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "SIGN_VERIFY"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "b6_key_other_account_fails" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:000000000000:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
  }

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:000000000000:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      aws_account_id = "000000000000"
      enabled        = true
      key_state      = "Enabled"
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "b7_role_map_contracts" {
  command = plan

  variables {
    producer_role_arns = {
      api    = "arn:aws:iam::111122223333:role/orders-dev-api"
      worker = "arn:aws:iam::111122223333:role/service/orders-dev-worker"
    }
    consumer_role_arns = {
      reader = "arn:aws:iam::111122223333:role/orders-dev-reader"
    }
    consumers = {
      analytics = {
        role_arns = { app = "arn:aws:iam::111122223333:role/orders-dev-analytics" }
      }
      archive = {}
    }
  }

  assert {
    condition = [for statement in jsondecode(aws_kinesis_resource_policy.stream["this"].policy).Statement : statement.Sid] == [
      "Producers", "Consumers", "EnhancedFanOutConsumers",
    ]
    error_message = "The stream policy must hold the Producers, Consumers and EnhancedFanOutConsumers statements in that order."
  }

  assert {
    condition = jsondecode(aws_kinesis_resource_policy.stream["this"].policy).Statement[0].Principal.AWS == [
      "arn:aws:iam::111122223333:role/orders-dev-api",
      "arn:aws:iam::111122223333:role/service/orders-dev-worker",
    ]
    error_message = "Producers must list every producer role ARN, sorted."
  }

  assert {
    condition = alltrue([
      for statement in jsondecode(aws_kinesis_resource_policy.stream["this"].policy).Statement :
      statement.Effect == "Allow" && statement.Resource == "arn:aws:kinesis:us-east-1:111122223333:stream/orders-dev-events" && !contains(statement.Principal.AWS, "*")
    ])
    error_message = "Every stream statement allows only named roles on the stream ARN."
  }

  assert {
    condition     = jsondecode(aws_kinesis_resource_policy.stream["this"].policy).Version == "2012-10-17"
    error_message = "The stream policy must set Version 2012-10-17."
  }

  assert {
    condition     = keys(aws_kinesis_resource_policy.consumer) == ["analytics"]
    error_message = "Only consumers with role_arns get a consumer resource policy."
  }

  assert {
    condition     = keys(output.consumer_arns) == ["analytics", "archive"] && keys(output.consumer_efo_policy_json) == ["analytics", "archive"]
    error_message = "Every consumer gets an ARN and an identity policy output."
  }
}

# ---------------------------------------------------------------------------
# B8 alarms
# ---------------------------------------------------------------------------

run "b8_alarms_on_stream_keys" {
  command = plan

  variables {
    alarms = {
      create        = true
      sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:orders-dev-alerts"
    }
  }

  assert {
    condition = sort(keys(local.alarms)) == sort([
      "iterator_age", "write_throttled", "read_throttled", "put_record_success", "put_records_success", "get_records_success",
    ])
    error_message = "alarms.create = true must create the six stream alarm keys."
  }

  assert {
    condition     = length(output.alarm_arns) == 6
    error_message = "alarm_arns must hold one ARN per alarm."
  }

  assert {
    condition     = local.alarms["iterator_age"].threshold == 43200000 && local.alarms["iterator_age"].statistic == "Maximum"
    error_message = "iterator_age must default to half of 24 hours in milliseconds, statistic Maximum."
  }

  assert {
    condition = alltrue([
      for alarm in values(local.alarms) : alarm.namespace == "AWS/Kinesis" && alarm.period == 60 && alarm.evaluation_periods == 5 && alarm.datapoints_to_alarm == 5 && alarm.treat_missing_data == "notBreaching" && alarm.dimensions["StreamName"] == "orders-dev-events"
    ])
    error_message = "Every alarm must use AWS/Kinesis, StreamName, period 60, 5 of 5 datapoints and notBreaching."
  }

  assert {
    condition     = local.alarms["put_record_success"].comparison_operator == "LessThanThreshold" && local.alarms["put_record_success"].threshold == 0.99
    error_message = "Success alarms must fire below 0.99."
  }

  assert {
    condition     = local.alarms["write_throttled"].statistic == "Sum" && local.alarms["write_throttled"].threshold == 1
    error_message = "Throttle alarms must sum and fire at 1."
  }
}

run "b8_alarms_per_consumer" {
  command = plan

  variables {
    consumers = { analytics = {}, archive = {} }
    alarms = {
      create        = true
      sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:orders-dev-alerts"
      disabled      = ["read_throttled"]
      thresholds    = { archive_millis_behind_latest = 60000 }
    }
  }

  assert {
    condition     = length(local.alarms) == 7 && !contains(keys(local.alarms), "read_throttled")
    error_message = "Two consumer keys are added and the disabled key is skipped."
  }

  assert {
    condition     = local.alarms["analytics_millis_behind_latest"].threshold == 43200000 && local.alarms["iterator_age"].threshold == 43200000
    error_message = "Lag thresholds must default to half the fixed 24-hour retention in milliseconds."
  }

  assert {
    condition     = local.alarms["archive_millis_behind_latest"].threshold == 60000
    error_message = "A caller threshold must override the default by key."
  }

  assert {
    condition     = local.alarms["analytics_millis_behind_latest"].dimensions["ConsumerName"] == "orders-dev-events-analytics" && local.alarms["analytics_millis_behind_latest"].metric_name == "SubscribeToShardEvent.MillisBehindLatest"
    error_message = "Consumer alarms must use SubscribeToShardEvent.MillisBehindLatest with the rendered consumer name as ConsumerName."
  }
}

run "b8_alarms_without_topic_warns" {
  command = plan

  variables {
    alarms = { create = true }
  }

  expect_failures = [check.alarm_notifications]
}

run "b8_alarm_unknown_threshold_key_fails" {
  command = plan

  variables {
    alarms = { thresholds = { queue_depth = 10 } }
  }

  expect_failures = [var.alarms]
}

run "b8_alarm_unknown_disabled_key_fails" {
  command = plan

  variables {
    alarms = { disabled = ["analytics_millis_behind_latest"] }
  }

  expect_failures = [var.alarms]
}

run "b8_alarm_negative_threshold_fails" {
  command = plan

  variables {
    alarms = { thresholds = { iterator_age = -1 } }
  }

  expect_failures = [var.alarms]
}

run "b8_alarm_success_ratio_above_one_fails" {
  command = plan

  variables {
    alarms = { thresholds = { put_record_success = 99 } }
  }

  expect_failures = [var.alarms]
}

run "b8_alarm_invalid_topic_fails" {
  command = plan

  variables {
    alarms = { create = true, sns_topic_arn = "orders-dev-alerts" }
  }

  expect_failures = [var.alarms]
}

# ---------------------------------------------------------------------------
# Positive cases
# ---------------------------------------------------------------------------

run "provisioned_capacity" {
  command = plan

  variables {
    capacity = { mode = "provisioned", shard_count = 4 }
  }

  assert {
    condition     = aws_kinesis_stream.this.stream_mode_details[0].stream_mode == "PROVISIONED" && aws_kinesis_stream.this.shard_count == 4
    error_message = "Provisioned mode must set PROVISIONED and the shard count."
  }
}

run "shard_metrics_record_size_deletion_flag" {
  command = plan

  variables {
    stream = {
      max_record_size_in_kib    = 10240
      shard_level_metrics       = ["IncomingBytes", "IteratorAgeMilliseconds"]
      enforce_consumer_deletion = true
    }
  }

  assert {
    condition     = aws_kinesis_stream.this.shard_level_metrics == toset(["IncomingBytes", "IteratorAgeMilliseconds"])
    error_message = "Shard-level metrics must pass through."
  }

  assert {
    condition     = aws_kinesis_stream.this.max_record_size_in_kib == 10240 && aws_kinesis_stream.this.retention_period == 24
    error_message = "Record size must pass through and retention must stay at 24 hours."
  }

  assert {
    condition     = aws_kinesis_stream.this.enforce_consumer_deletion == true
    error_message = "enforce_consumer_deletion must pass through."
  }
}

run "producers_only" {
  command = plan

  variables {
    producer_role_arns = { api = "arn:aws:iam::111122223333:role/orders-dev-api" }
  }

  assert {
    condition     = length(jsondecode(aws_kinesis_resource_policy.stream["this"].policy).Statement) == 1 && jsondecode(aws_kinesis_resource_policy.stream["this"].policy).Statement[0].Sid == "Producers"
    error_message = "Only the Producers statement may appear."
  }

  assert {
    condition = jsondecode(aws_kinesis_resource_policy.stream["this"].policy).Statement[0].Action == [
      "kinesis:DescribeStreamSummary", "kinesis:ListShards", "kinesis:PutRecord", "kinesis:PutRecords",
    ]
    error_message = "Producers get DescribeStreamSummary, ListShards, PutRecord and PutRecords."
  }

  assert {
    condition     = aws_kinesis_resource_policy.stream["this"].resource_arn == "arn:aws:kinesis:us-east-1:111122223333:stream/orders-dev-events"
    error_message = "The stream policy must attach to the stream."
  }
}

run "consumers_only" {
  command = plan

  variables {
    consumer_role_arns = { reader = "arn:aws:iam::111122223333:role/orders-dev-reader" }
  }

  assert {
    condition     = length(jsondecode(aws_kinesis_resource_policy.stream["this"].policy).Statement) == 1 && jsondecode(aws_kinesis_resource_policy.stream["this"].policy).Statement[0].Sid == "Consumers"
    error_message = "Only the Consumers statement may appear."
  }

  assert {
    condition = jsondecode(aws_kinesis_resource_policy.stream["this"].policy).Statement[0].Action == [
      "kinesis:DescribeStreamSummary", "kinesis:GetRecords", "kinesis:GetShardIterator", "kinesis:ListShards",
    ]
    error_message = "Consumers get DescribeStreamSummary, GetRecords, GetShardIterator and ListShards."
  }
}

run "producers_and_consumers_same_role" {
  command = plan

  variables {
    producer_role_arns = { worker = "arn:aws:iam::111122223333:role/orders-dev-worker" }
    consumer_role_arns = { worker = "arn:aws:iam::111122223333:role/orders-dev-worker" }
  }

  assert {
    condition     = [for statement in jsondecode(aws_kinesis_resource_policy.stream["this"].policy).Statement : statement.Sid] == ["Producers", "Consumers"]
    error_message = "A role in both maps appears in both statements."
  }
}

run "consumers_with_roles" {
  command = plan

  variables {
    consumers = {
      analytics = {
        role_arns = {
          app    = "arn:aws:iam::111122223333:role/orders-dev-analytics"
          backup = "arn:aws:iam::111122223333:role/orders-dev-analytics-dr"
        }
      }
    }
  }

  assert {
    condition     = aws_kinesis_stream_consumer.this["analytics"].name == "orders-dev-events-analytics" && aws_kinesis_stream_consumer.this["analytics"].stream_arn == "arn:aws:kinesis:us-east-1:111122223333:stream/orders-dev-events"
    error_message = "The consumer is named <stream name>-<key> and registered on the stream."
  }

  assert {
    condition     = [for statement in jsondecode(aws_kinesis_resource_policy.stream["this"].policy).Statement : statement.Sid] == ["EnhancedFanOutConsumers"]
    error_message = "Consumer roles get only the EnhancedFanOutConsumers statement on the stream."
  }

  assert {
    condition = jsondecode(aws_kinesis_resource_policy.stream["this"].policy).Statement[0].Action == [
      "kinesis:DescribeStreamSummary", "kinesis:ListShards",
    ]
    error_message = "EnhancedFanOutConsumers get DescribeStreamSummary and ListShards."
  }

  assert {
    condition     = aws_kinesis_resource_policy.consumer["analytics"].resource_arn == output.consumer_arns["analytics"]
    error_message = "The consumer policy must attach to the consumer ARN."
  }

  assert {
    condition = jsondecode(aws_kinesis_resource_policy.consumer["analytics"].policy).Statement[0].Action == [
      "kinesis:DescribeStreamConsumer", "kinesis:SubscribeToShard",
      ] && jsondecode(aws_kinesis_resource_policy.consumer["analytics"].policy).Statement[0].Principal.AWS == [
      "arn:aws:iam::111122223333:role/orders-dev-analytics",
      "arn:aws:iam::111122223333:role/orders-dev-analytics-dr",
    ]
    error_message = "The consumer policy grants DescribeStreamConsumer and SubscribeToShard to the consumer's roles."
  }
}

run "identity_policy_encryption_context" {
  command = plan

  variables {
    consumers = { analytics = {} }
  }

  assert {
    condition = jsondecode(output.producer_policy_json).Statement[1] == {
      Sid       = "KeyGenerateDataKey"
      Effect    = "Allow"
      Action    = ["kms:GenerateDataKey"]
      Resource  = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      Condition = { StringEquals = { "kms:EncryptionContext:aws:kinesis:arn" = "arn:aws:kinesis:us-east-1:111122223333:stream/orders-dev-events" } }
    }
    error_message = "Producers get kms:GenerateDataKey scoped to the stream encryption context."
  }

  assert {
    condition = jsondecode(output.consumer_policy_json).Statement[1] == {
      Sid       = "KeyDecrypt"
      Effect    = "Allow"
      Action    = ["kms:Decrypt"]
      Resource  = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      Condition = { StringEquals = { "kms:EncryptionContext:aws:kinesis:arn" = "arn:aws:kinesis:us-east-1:111122223333:stream/orders-dev-events" } }
    }
    error_message = "Readers get kms:Decrypt scoped to the stream encryption context."
  }

  assert {
    condition     = jsondecode(output.consumer_policy_json).Statement[0].Resource == "arn:aws:kinesis:us-east-1:111122223333:stream/orders-dev-events"
    error_message = "The reader identity policy is scoped to the stream."
  }

  assert {
    condition     = jsondecode(output.consumer_efo_policy_json["analytics"]).Statement[1].Resource == output.consumer_arns["analytics"] && jsondecode(output.consumer_efo_policy_json["analytics"]).Statement[2].Condition.StringEquals["kms:EncryptionContext:aws:kinesis:arn"] == output.arn
    error_message = "The enhanced fan-out identity policy targets the consumer ARN and decrypts only with the stream encryption context."
  }

  assert {
    condition = alltrue(flatten([
      for document in concat([output.producer_policy_json, output.consumer_policy_json], values(output.consumer_efo_policy_json)) : [
        for statement in jsondecode(document).Statement : !contains(statement.Action, "*") && statement.Resource != "*"
      ]
    ]))
    error_message = "No identity statement may use a wildcard action or resource."
  }
}

run "role_with_path_accepted" {
  command = plan

  variables {
    producer_role_arns = { api = "arn:aws:iam::111122223333:role/teams/orders/orders-dev-api" }
  }

  assert {
    condition     = length(aws_kinesis_resource_policy.stream) == 1
    error_message = "A role ARN with a path must be accepted."
  }
}

# ---------------------------------------------------------------------------
# Negative cases: input validation (V1 to V11; V6 retention removed, retention is fixed at 24 hours)
# ---------------------------------------------------------------------------

run "v1_environment_fails" {
  command = plan

  variables {
    environment = "qa"
  }

  expect_failures = [var.environment]
}

run "v2_application_fails" {
  command = plan

  variables {
    application = "orders app"
  }

  expect_failures = [var.application]
}

run "v2_name_fails" {
  command = plan

  variables {
    name = "events/raw"
  }

  expect_failures = [var.name]
}

run "v3_too_many_tags_fails" {
  command = plan

  variables {
    tags = { for i in range(47) : "tag${i}" => "value" }
  }

  expect_failures = [var.tags]
}

# Standard 12: the limit counts the caller's keys plus the 4 governance keys (union). 43 caller keys
# are 47 distinct keys with the governance tags, so the plan fails.
run "v3_tags_plus_governance_over_limit_fails" {
  command = plan

  variables {
    tags = { for i in range(43) : "tag${i}" => "value" }
  }

  expect_failures = [var.tags]
}

# A caller key that repeats a governance key is counted once: 42 own keys plus the 4 governance
# keys are 46 distinct keys, so the plan passes and the governance values still win.
run "v3_tags_union_at_limit_passes" {
  command = plan

  variables {
    tags = merge({ for i in range(42) : "tag${i}" => "value" }, { Application = "x", Environment = "x", Name = "x", ManagedBy = "x" })
  }

  assert {
    condition     = length(aws_kinesis_stream.this.tags) == 46 && aws_kinesis_stream.this.tags["Name"] == "orders-dev-events" && aws_kinesis_stream.this.tags["ManagedBy"] == "Terraform"
    error_message = "46 distinct keys including the governance keys must pass, with the governance values winning."
  }
}

run "v3_reserved_tag_prefix_fails" {
  command = plan

  variables {
    tags = { "AWS:CreatedBy" = "me" }
  }

  expect_failures = [var.tags]
}

run "v4_kms_key_not_a_key_fails" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:s3:::orders-dev-data"
  }

  expect_failures = [var.kms_key_arn]
}

run "v5_capacity_mode_fails" {
  command = plan

  variables {
    capacity = { mode = "ON_DEMAND" }
  }

  expect_failures = [var.capacity]
}

run "v7_record_size_too_low_fails" {
  command = plan

  variables {
    stream = { max_record_size_in_kib = 1023 }
  }

  expect_failures = [var.stream]
}

run "v7_record_size_too_high_fails" {
  command = plan

  variables {
    stream = { max_record_size_in_kib = 10241 }
  }

  expect_failures = [var.stream]
}

run "v8_shard_metrics_all_fails" {
  command = plan

  variables {
    stream = { shard_level_metrics = ["ALL"] }
  }

  expect_failures = [var.stream]
}

run "v8_shard_metrics_unknown_fails" {
  command = plan

  variables {
    stream = { shard_level_metrics = ["IncomingBytes", "GetRecords.Bytes"] }
  }

  expect_failures = [var.stream]
}

run "v9_producer_not_a_role_fails" {
  command = plan

  variables {
    producer_role_arns = { api = "arn:aws:iam::111122223333:user/orders-dev-api" }
  }

  expect_failures = [var.producer_role_arns]
}

run "v9_consumer_wildcard_fails" {
  command = plan

  variables {
    consumer_role_arns = { any = "*" }
  }

  expect_failures = [var.consumer_role_arns]
}

run "v9_consumer_service_principal_fails" {
  command = plan

  variables {
    consumer_role_arns = { lambda = "lambda.amazonaws.com" }
  }

  expect_failures = [var.consumer_role_arns]
}

run "v9_efo_role_not_a_role_fails" {
  command = plan

  variables {
    consumers = {
      analytics = { role_arns = { app = "arn:aws:iam::111122223333:root" } }
    }
  }

  expect_failures = [var.consumers]
}

run "v10_consumer_key_fails" {
  command = plan

  variables {
    consumers = { "Analytics-App" = {} }
  }

  expect_failures = [var.consumers]
}

run "v10_consumer_key_too_long_fails" {
  command = plan

  variables {
    consumers = { "a${join("", [for i in range(4) : "abcdefghij"])}" = {} }
  }

  expect_failures = [var.consumers]
}

run "v11_too_many_consumers_fails" {
  command = plan

  variables {
    consumers = { for i in range(21) : "consumer_${i}" => {} }
  }

  expect_failures = [var.consumers]
}

run "v11_twenty_consumers_pass" {
  command = plan

  variables {
    consumers = { for i in range(20) : "consumer_${i}" => {} }
  }

  assert {
    condition     = length(aws_kinesis_stream_consumer.this) == 20
    error_message = "Twenty consumers must be accepted."
  }
}

# ---------------------------------------------------------------------------
# Negative cases: cross-input rules (X1, X2, X4 to X7)
# ---------------------------------------------------------------------------

run "x1_on_demand_with_shard_count_fails" {
  command = plan

  variables {
    capacity = { shard_count = 2 }
  }

  expect_failures = [var.capacity]
}

run "x2_provisioned_without_shard_count_fails" {
  command = plan

  variables {
    capacity = { mode = "provisioned" }
  }

  expect_failures = [var.capacity]
}

run "x2_provisioned_zero_shards_fails" {
  command = plan

  variables {
    capacity = { mode = "provisioned", shard_count = 0 }
  }

  expect_failures = [var.capacity]
}

run "x2_provisioned_fractional_shards_fails" {
  command = plan

  variables {
    capacity = { mode = "provisioned", shard_count = 1.5 }
  }

  expect_failures = [var.capacity]
}

run "x4_name_too_long_fails" {
  command = plan

  variables {
    application = join("", [for i in range(10) : "abcdefghij"])
    name        = join("", [for i in range(3) : "abcdefghij"])
  }

  expect_failures = [var.name]
}

run "x5_alarm_key_for_missing_consumer_fails" {
  command = plan

  variables {
    consumers = { analytics = {} }
    alarms    = { thresholds = { archive_millis_behind_latest = 1000 } }
  }

  expect_failures = [var.alarms]
}

run "x6_too_many_roles_fails" {
  command = plan

  variables {
    producer_role_arns = { for i in range(60) : "p${i}" => "arn:aws:iam::111122223333:role/orders-dev-writer-${i}" }
    consumer_role_arns = { for i in range(40) : "c${i}" => "arn:aws:iam::111122223333:role/orders-dev-reader-${i}" }
    consumers = {
      analytics = { role_arns = { app = "arn:aws:iam::111122223333:role/orders-dev-analytics" } }
    }
  }

  expect_failures = [var.consumers]
}

run "x6_hundred_roles_pass" {
  command = plan

  variables {
    producer_role_arns = { for i in range(60) : "p${i}" => "arn:aws:iam::111122223333:role/orders-dev-writer-${i}" }
    consumer_role_arns = { for i in range(40) : "c${i}" => "arn:aws:iam::111122223333:role/orders-dev-reader-${i}" }
  }

  assert {
    condition     = length(jsondecode(aws_kinesis_resource_policy.stream["this"].policy).Statement[0].Principal.AWS) == 60
    error_message = "One hundred roles must be accepted."
  }
}

run "x7_consumer_name_128_passes" {
  command = plan

  variables {
    # orders-dev- is 11 characters and -analytics 10, so a 107-character name renders a
    # 128-character consumer name.
    name      = "nnn${join("", [for i in range(26) : "abcd"])}"
    consumers = { analytics = {} }
  }

  assert {
    condition     = length(aws_kinesis_stream_consumer.this["analytics"].name) == 128 && endswith(aws_kinesis_stream_consumer.this["analytics"].name, "-analytics")
    error_message = "A 128-character consumer name <stream name>-<key> must be accepted."
  }
}

run "x7_consumer_name_too_long_fails" {
  command = plan

  variables {
    name      = "nnnn${join("", [for i in range(26) : "abcd"])}"
    consumers = { analytics = {} }
  }

  expect_failures = [var.consumers]
}

# ---------------------------------------------------------------------------
# Negative cases: late checks (L2, L3)
# ---------------------------------------------------------------------------

run "l2_role_in_other_account_fails" {
  command = plan

  variables {
    producer_role_arns = { partner = "arn:aws:iam::000000000000:role/orders-dev-partner" }
  }

  expect_failures = [aws_kinesis_resource_policy.stream]
}

run "l2_efo_role_in_other_partition_fails" {
  command = plan

  variables {
    consumers = {
      analytics = { role_arns = { app = "arn:aws-cn:iam::111122223333:role/orders-dev-analytics" } }
    }
  }

  expect_failures = [aws_kinesis_resource_policy.stream]
}

run "l3_stream_policy_too_large_fails" {
  command = plan

  variables {
    # 100 roles with a 200-character path render a policy above 20480 bytes.
    producer_role_arns = {
      for i in range(100) : "p${i}" => "arn:aws:iam::111122223333:role/${join("", [for j in range(20) : "pathsegmnt"])}/orders-dev-writer-${i}"
    }
  }

  expect_failures = [aws_kinesis_resource_policy.stream]
}

# Only the consumer policy check trips: one consumer with 100 roles. The stream policy holds the
# same principals in its EnhancedFanOutConsumers statement but is 54 bytes shorter (shorter
# resource ARN and action names), so it stays at 20442 bytes while the consumer policy is 20496.
run "l3_consumer_policy_too_large_fails" {
  command = plan

  variables {
    consumers = {
      analytics = {
        role_arns = {
          for i in range(100) : "r${i}" => "arn:aws:iam::111122223333:role/${join("", [for j in range(14) : "pathsegmnt"])}xxxx/orders-dev-analytics-${i}"
        }
      }
    }
  }

  expect_failures = [aws_kinesis_resource_policy.consumer]
}
