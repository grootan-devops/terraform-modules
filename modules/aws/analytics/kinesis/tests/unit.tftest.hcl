variables {
  application = "shop"
  environment = "dev"
  name        = "main"
  kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
}

mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_region" {
    defaults = { region = "eu-west-1" }
  }

  mock_data "aws_kms_key" {
    defaults = { arn = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e", key_state = "Enabled", enabled = true, key_usage = "ENCRYPT_DECRYPT", key_spec = "SYMMETRIC_DEFAULT", key_manager = "CUSTOMER", aws_account_id = "111122223333" }
  }

  mock_resource "aws_kinesis_stream" {
    defaults = { id = "arn:aws:kinesis:eu-west-1:111122223333:stream/shop-dev-main", arn = "arn:aws:kinesis:eu-west-1:111122223333:stream/shop-dev-main" }
  }

  mock_resource "aws_kinesis_stream_consumer" {
    defaults = { arn = "arn:aws:kinesis:eu-west-1:111122223333:stream/shop-dev-main/consumer/mocked:1" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:eu-west-1:111122223333:alarm:mocked" }
  }
}

run "defaults" {
  command   = apply
  state_key = "all"

  assert {
    condition     = aws_kinesis_stream.this.name == "shop-dev-main" && one(aws_kinesis_stream.this.stream_mode_details).stream_mode == "PROVISIONED" && aws_kinesis_stream.this.shard_count == 1 && aws_kinesis_stream.this.warm_throughput_mib_ps == null && aws_kinesis_stream.this.retention_period == 24 && aws_kinesis_stream.this.max_record_size_in_kib == 1024 && !aws_kinesis_stream.this.enforce_consumer_deletion && length(aws_kinesis_stream.this.shard_level_metrics) == 0
    error_message = "One shard, the cheapest stream that is always on."
  }

  assert {
    condition     = aws_kinesis_stream.this.encryption_type == "KMS" && aws_kinesis_stream.this.kms_key_id == var.kms_key_arn && jsonencode(aws_kinesis_stream.this.tags) == jsonencode({ Application = "shop", Environment = "dev", ManagedBy = "Terraform", Name = "shop-dev-main" })
    error_message = "Your key and the four tags."
  }

  assert {
    condition     = length(aws_kinesis_stream_consumer.this) + length(aws_kinesis_resource_policy.stream) + length(aws_kinesis_resource_policy.consumer) + length(output.alarm_arns) + length(output.consumer_arns) + length(output.consumer_policy_jsons) == 0
    error_message = "No other account, consumer or alarm."
  }

  assert {
    condition     = output.arn == "arn:aws:kinesis:eu-west-1:111122223333:stream/shop-dev-main" && output.id == "arn:aws:kinesis:eu-west-1:111122223333:stream/shop-dev-main" && output.name == "shop-dev-main"
    error_message = "The outputs must be there."
  }

  assert {
    condition     = jsonencode(jsondecode(output.producer_policy_json).Statement) == jsonencode([{ Action = ["kinesis:DescribeStreamSummary", "kinesis:ListShards", "kinesis:PutRecord", "kinesis:PutRecords"], Effect = "Allow", Resource = ["arn:aws:kinesis:eu-west-1:111122223333:stream/shop-dev-main"], Sid = "WriteStream" }, { Action = ["kms:GenerateDataKey"], Condition = { StringEquals = { "kms:EncryptionContext:aws:kinesis:arn" = "arn:aws:kinesis:eu-west-1:111122223333:stream/shop-dev-main" } }, Effect = "Allow", Resource = [var.kms_key_arn], Sid = "UseKey" }])
    error_message = "A writer only writes, and uses the key only for this stream."
  }

  assert {
    condition     = jsonencode(jsondecode(output.reader_policy_json).Statement) == jsonencode([{ Action = ["kinesis:DescribeStream", "kinesis:DescribeStreamSummary", "kinesis:GetRecords", "kinesis:GetShardIterator", "kinesis:ListShards"], Effect = "Allow", Resource = ["arn:aws:kinesis:eu-west-1:111122223333:stream/shop-dev-main"], Sid = "ReadStream" }, { Action = ["kms:Decrypt"], Condition = { StringEquals = { "kms:EncryptionContext:aws:kinesis:arn" = "arn:aws:kinesis:eu-west-1:111122223333:stream/shop-dev-main" } }, Effect = "Allow", Resource = [var.kms_key_arn], Sid = "UseKey" }])
    error_message = "A reader only reads."
  }
}

run "every_feature" {
  command   = apply
  state_key = "all"

  variables {
    tags                  = { Team = "data", Name = "x" }
    capacity              = { mode = "provisioned", shards = 4 }
    retention_hours       = 48
    max_record_kib        = 10240
    delete_with_consumers = true
    shard_metrics         = ["IncomingBytes"]
    consumers             = { fraud = {}, partner = { principal_arns = ["arn:aws:iam::444455556666:role/b", "arn:aws:iam::444455556666:role/a"] } }
    allow = {
      partner = { principal_arns = ["arn:aws:iam::444455556666:root"], access = "read" }
      app-one = { principal_arns = ["arn:aws:iam::111122223333:role/app"], access = "write" }
      both    = { principal_arns = ["arn:aws:iam::111122223333:user/x"], access = "read_write" }
    }
    alarms = { create = true, disabled = ["get_success"], thresholds = { write_capacity = 50, fraud_behind = 5 } }
  }

  assert {
    condition     = one(aws_kinesis_stream.this.stream_mode_details).stream_mode == "PROVISIONED" && aws_kinesis_stream.this.shard_count == 4 && aws_kinesis_stream.this.retention_period == 48 && aws_kinesis_stream.this.max_record_size_in_kib == 10240 && aws_kinesis_stream.this.enforce_consumer_deletion && jsonencode(aws_kinesis_stream.this.shard_level_metrics) == jsonencode(["IncomingBytes"]) && aws_kinesis_stream.this.tags["Name"] == "shop-dev-main" && aws_kinesis_stream.this.tags["Team"] == "data"
    error_message = "The settings must reach AWS."
  }

  assert {
    condition     = aws_kinesis_stream_consumer.this["fraud"].name == "shop-dev-main-fraud" && aws_kinesis_stream_consumer.this["fraud"].stream_arn == "arn:aws:kinesis:eu-west-1:111122223333:stream/shop-dev-main" && aws_kinesis_stream_consumer.this["fraud"].tags["Name"] == "shop-dev-main-fraud" && jsonencode(keys(output.consumer_arns)) == jsonencode(["fraud", "partner"])
    error_message = "Each consumer must be on the stream."
  }

  assert {
    condition     = jsonencode([for statement in jsondecode(aws_kinesis_resource_policy.stream[0].policy).Statement : statement.Sid]) == jsonencode(["AllowAppOne", "AllowBoth", "AllowPartner", "ConsumerPartner"]) && jsonencode(jsondecode(aws_kinesis_resource_policy.stream[0].policy).Statement[0].Action) == jsonencode(["kinesis:DescribeStreamSummary", "kinesis:ListShards", "kinesis:PutRecord", "kinesis:PutRecords"]) && jsonencode(jsondecode(aws_kinesis_resource_policy.stream[0].policy).Statement[2].Principal) == jsonencode({ AWS = ["arn:aws:iam::444455556666:root"] }) && !contains(jsondecode(aws_kinesis_resource_policy.stream[0].policy).Statement[2].Action, "kinesis:PutRecord") && contains(jsondecode(aws_kinesis_resource_policy.stream[0].policy).Statement[1].Action, "kinesis:PutRecord") && contains(jsondecode(aws_kinesis_resource_policy.stream[0].policy).Statement[1].Action, "kinesis:GetRecords") && jsondecode(aws_kinesis_resource_policy.stream[0].policy).Statement[2].Resource == "arn:aws:kinesis:eu-west-1:111122223333:stream/shop-dev-main"
    error_message = "Only the named principals, with only their rights."
  }

  assert {
    condition     = jsonencode(jsondecode(aws_kinesis_resource_policy.stream[0].policy).Statement[3].Action) == jsonencode(["kinesis:DescribeStream", "kinesis:DescribeStreamSummary", "kinesis:ListShards"]) && jsonencode(keys(aws_kinesis_resource_policy.consumer)) == jsonencode(["partner"]) && jsonencode(jsondecode(aws_kinesis_resource_policy.consumer["partner"].policy).Statement) == jsonencode([{ Action = ["kinesis:DescribeStreamConsumer", "kinesis:SubscribeToShard"], Effect = "Allow", Principal = { AWS = ["arn:aws:iam::444455556666:role/a", "arn:aws:iam::444455556666:role/b"] }, Resource = "arn:aws:kinesis:eu-west-1:111122223333:stream/shop-dev-main/consumer/mocked:1", Sid = "ReadAsConsumer" }])
    error_message = "A shared consumer needs a policy on the stream and on the consumer."
  }

  assert {
    condition     = jsonencode([for statement in jsondecode(output.consumer_policy_jsons["fraud"]).Statement : [statement.Sid, statement.Resource]]) == jsonencode([["LookAtStream", ["arn:aws:kinesis:eu-west-1:111122223333:stream/shop-dev-main"]], ["ReadAsConsumer", ["arn:aws:kinesis:eu-west-1:111122223333:stream/shop-dev-main/consumer/mocked:1"]], ["UseKey", [var.kms_key_arn]]])
    error_message = "The role of a consumer reads only with it."
  }

  assert {
    condition     = jsonencode(keys(output.alarm_arns)) == jsonencode(["failed_records", "fraud_behind", "iterator_age", "partner_behind", "put_success", "read_capacity", "read_throttles", "write_capacity", "write_throttles"]) && local.alarms["write_capacity"].threshold == 125829120 && local.alarms["read_capacity"].threshold == 402653184 && local.alarms["iterator_age"].threshold == 86400000 && local.alarms["fraud_behind"].threshold == 5
    error_message = "The thresholds must follow shards and retention."
  }

  assert {
    condition     = jsonencode(local.alarms["fraud_behind"].dimensions) == jsonencode({ ConsumerName = "shop-dev-main-fraud", StreamName = "shop-dev-main" }) && jsonencode(local.alarms["iterator_age"].dimensions) == jsonencode({ StreamName = "shop-dev-main" }) && local.alarms["put_success"].comparison_operator == "LessThanThreshold" && local.alarms["write_throttles"].comparison_operator == "GreaterThanOrEqualToThreshold" && local.alarms["write_throttles"].namespace == "AWS/Kinesis"
    error_message = "Each alarm must watch its own stream or consumer."
  }
}

run "back_to_defaults" {
  command   = apply
  state_key = "all"

  assert {
    condition     = aws_kinesis_stream.this.name == "shop-dev-main" && one(aws_kinesis_stream.this.stream_mode_details).stream_mode == "PROVISIONED" && aws_kinesis_stream.this.shard_count == 1 && aws_kinesis_stream.this.warm_throughput_mib_ps == null && aws_kinesis_stream.this.retention_period == 24 && aws_kinesis_stream.this.max_record_size_in_kib == 1024 && !aws_kinesis_stream.this.enforce_consumer_deletion && length(aws_kinesis_stream.this.shard_level_metrics) == 0
    error_message = "One shard, the cheapest stream that is always on."
  }

  assert {
    condition     = aws_kinesis_stream.this.encryption_type == "KMS" && aws_kinesis_stream.this.kms_key_id == var.kms_key_arn && jsonencode(aws_kinesis_stream.this.tags) == jsonencode({ Application = "shop", Environment = "dev", ManagedBy = "Terraform", Name = "shop-dev-main" })
    error_message = "Your key and the four tags."
  }

  assert {
    condition     = length(aws_kinesis_stream_consumer.this) + length(aws_kinesis_resource_policy.stream) + length(aws_kinesis_resource_policy.consumer) + length(output.alarm_arns) + length(output.consumer_arns) + length(output.consumer_policy_jsons) == 0
    error_message = "No other account, consumer or alarm."
  }
}

run "new_name_fails" {
  command   = plan
  state_key = "all"

  variables {
    name = "other"
  }

  expect_failures = [aws_kinesis_stream.this]
}

run "new_application_fails" {
  command   = plan
  state_key = "all"

  variables {
    application = "other"
  }

  expect_failures = [aws_kinesis_stream.this]
}

run "aws_key" {
  command   = apply
  state_key = "aws"

  variables {
    encryption  = "aws_key"
    kms_key_arn = null
    capacity    = { mode = "on_demand", warm_mib_per_second = 100 }
    allow       = { app = { principal_arns = ["arn:aws:iam::111122223333:role/app"], access = "read" } }
    alarms      = { create = true }
  }

  assert {
    condition     = aws_kinesis_stream.this.encryption_type == "KMS" && aws_kinesis_stream.this.kms_key_id == "alias/aws/kinesis" && aws_kinesis_stream.this.warm_throughput_mib_ps == 100 && length(data.aws_kms_key.this) == 0 && length(jsondecode(output.producer_policy_json).Statement) == 1 && length(jsondecode(output.reader_policy_json).Statement) == 1
    error_message = "With the key of AWS nobody needs rights on a key."
  }

  assert {
    condition     = !contains(keys(output.alarm_arns), "write_capacity") && !contains(keys(output.alarm_arns), "read_capacity") && local.alarms["iterator_age"].threshold == 43200000
    error_message = "Without fixed shards there is no share of them."
  }
}

run "nulls_are_defaults" {
  command   = apply
  state_key = "nulls"

  variables {
    tags                  = null
    encryption            = null
    capacity              = { mode = null, shards = null, warm_mib_per_second = null }
    retention_hours       = null
    max_record_kib        = null
    delete_with_consumers = null
    shard_metrics         = null
    consumers             = { fraud = { principal_arns = null } }
    allow                 = null
    alarms                = { create = null, sns_topic_arn = null, disabled = null, thresholds = null }
  }

  assert {
    condition     = one(aws_kinesis_stream.this.stream_mode_details).stream_mode == "PROVISIONED" && aws_kinesis_stream.this.shard_count == 1 && aws_kinesis_stream.this.retention_period == 24 && length(aws_kinesis_resource_policy.stream) + length(aws_kinesis_resource_policy.consumer) + length(output.alarm_arns) == 0 && length(output.consumer_arns) == 1
    error_message = "Null must be the same as not set."
  }
}

run "limits" {
  command = plan

  variables {
    capacity        = { mode = "provisioned", shards = 1 }
    retention_hours = 8760
    consumers       = { for index in range(20) : "c${index}" => {} }
  }

  assert {
    condition     = aws_kinesis_stream.this.shard_count == 1 && aws_kinesis_stream.this.retention_period == 8760 && length(aws_kinesis_stream_consumer.this) == 20
    error_message = "The highest and lowest values must work."
  }
}

run "fifty_consumers" {
  command = plan

  variables {
    capacity  = { mode = "on_demand" }
    consumers = { for index in range(50) : "c${index}" => {} }
  }

  assert {
    condition     = length(aws_kinesis_stream_consumer.this) == 50
    error_message = "On-demand Advantage allows 50."
  }
}

run "aws_key_other_account_fails" {
  command = plan

  variables {
    encryption  = "aws_key"
    kms_key_arn = null
    allow       = { app = { principal_arns = ["arn:aws:iam::444455556666:role/app"], access = "read" } }
  }

  expect_failures = [aws_kinesis_resource_policy.stream]
}

run "disabled_key_fails" {
  command = plan

  override_data {
    target = data.aws_kms_key.this[0]
    values = { arn = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e", key_state = "Disabled", enabled = false, key_usage = "ENCRYPT_DECRYPT", key_spec = "SYMMETRIC_DEFAULT", key_manager = "CUSTOMER", aws_account_id = "111122223333" }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "signing_key_fails" {
  command = plan

  override_data {
    target = data.aws_kms_key.this[0]
    values = { arn = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e", key_state = "Enabled", enabled = true, key_usage = "SIGN_VERIFY", key_spec = "RSA_2048", key_manager = "CUSTOMER", aws_account_id = "111122223333" }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "key_of_other_account_fails" {
  command = plan

  override_data {
    target = data.aws_kms_key.this[0]
    values = { arn = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e", key_state = "Enabled", enabled = true, key_usage = "ENCRYPT_DECRYPT", key_spec = "SYMMETRIC_DEFAULT", key_manager = "CUSTOMER", aws_account_id = "444455556666" }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "key_of_other_region_fails" {
  command = plan

  override_data {
    target = data.aws_kms_key.this[0]
    values = { arn = "arn:aws:kms:eu-central-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e", key_state = "Enabled", enabled = true, key_usage = "ENCRYPT_DECRYPT", key_spec = "SYMMETRIC_DEFAULT", key_manager = "CUSTOMER", aws_account_id = "111122223333" }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "application_fails" {
  command = plan

  variables {
    application = "a b"
  }

  expect_failures = [var.application]
}

run "environment_fails" {
  command = plan

  variables {
    environment = "production"
  }

  expect_failures = [var.environment]
}

run "name_characters_fails" {
  command = plan

  variables {
    name = "a b"
  }

  expect_failures = [var.name]
}

run "name_length_fails" {
  command = plan

  variables {
    name = join("", [for index in range(128) : "a"])
  }

  expect_failures = [var.name]
}

run "tags_count_fails" {
  command = plan

  variables {
    tags = { for index in range(47) : "k${index}" => "v" }
  }

  expect_failures = [var.tags]
}

run "tags_aws_fails" {
  command = plan

  variables {
    tags = { "aws:x" = "v" }
  }

  expect_failures = [var.tags]
}

run "encryption_fails" {
  command = plan

  variables {
    encryption = "off"
  }

  expect_failures = [var.encryption]
}

run "kms_key_alias_fails" {
  command = plan

  variables {
    kms_key_arn = "alias/x"
  }

  expect_failures = [var.kms_key_arn]
}

run "kms_key_missing_fails" {
  command = plan

  variables {
    kms_key_arn = null
  }

  expect_failures = [var.kms_key_arn]
}

run "capacity_mode_fails" {
  command = plan

  variables {
    capacity = { mode = "x" }
  }

  expect_failures = [var.capacity]
}

run "capacity_one_shard_alarms" {
  command = apply

  variables {
    capacity = { mode = "provisioned" }
    alarms   = { create = true }
  }

  assert {
    condition     = aws_kinesis_stream.this.shard_count == 1 && local.alarms["write_capacity"].threshold == 50331648 && local.alarms["read_capacity"].threshold == 100663296
    error_message = "Without shards there is one, and the alarms follow it."
  }
}

run "capacity_shards_on_demand_fails" {
  command = plan

  variables {
    capacity = { mode = "on_demand", shards = 1 }
  }

  expect_failures = [var.capacity]
}

run "capacity_shards_zero_fails" {
  command = plan

  variables {
    capacity = { mode = "provisioned", shards = 0 }
  }

  expect_failures = [var.capacity]
}

run "capacity_warm_provisioned_fails" {
  command = plan

  variables {
    capacity = { mode = "provisioned", shards = 1, warm_mib_per_second = 1 }
  }

  expect_failures = [var.capacity]
}

run "capacity_warm_without_on_demand_fails" {
  command = plan

  variables {
    capacity = { warm_mib_per_second = 100 }
  }

  expect_failures = [var.capacity]
}

run "capacity_warm_zero_fails" {
  command = plan

  variables {
    capacity = { mode = "on_demand", warm_mib_per_second = 0 }
  }

  expect_failures = [var.capacity]
}

run "retention_low_fails" {
  command = plan

  variables {
    retention_hours = 23
  }

  expect_failures = [var.retention_hours]
}

run "retention_high_fails" {
  command = plan

  variables {
    retention_hours = 8761
  }

  expect_failures = [var.retention_hours]
}

run "record_low_fails" {
  command = plan

  variables {
    max_record_kib = 1023
  }

  expect_failures = [var.max_record_kib]
}

run "record_high_fails" {
  command = plan

  variables {
    max_record_kib = 10241
  }

  expect_failures = [var.max_record_kib]
}

run "shard_metrics_fails" {
  command = plan

  variables {
    shard_metrics = ["ALL"]
  }

  expect_failures = [var.shard_metrics]
}

run "consumers_label_fails" {
  command = plan

  variables {
    consumers = { A = {} }
  }

  expect_failures = [var.consumers]
}

run "consumers_long_name_fails" {
  command = plan

  variables {
    consumers = { (join("", [for index in range(120) : "a"])) = {} }
  }

  expect_failures = [var.consumers]
}

run "consumers_many_provisioned_fails" {
  command = plan

  variables {
    capacity  = { mode = "provisioned", shards = 1 }
    consumers = { for index in range(21) : "c${index}" => {} }
  }

  expect_failures = [var.consumers]
}

run "consumers_many_fails" {
  command = plan

  variables {
    capacity  = { mode = "on_demand" }
    consumers = { for index in range(51) : "c${index}" => {} }
  }

  expect_failures = [var.consumers]
}

run "consumers_principal_fails" {
  command = plan

  variables {
    consumers = { a = { principal_arns = ["*"] } }
  }

  expect_failures = [var.consumers]
}

run "allow_label_fails" {
  command = plan

  variables {
    allow = { A = { principal_arns = ["arn:aws:iam::111122223333:role/a"], access = "read" } }
  }

  expect_failures = [var.allow]
}

run "allow_nobody_fails" {
  command = plan

  variables {
    allow = { a = { principal_arns = [], access = "read" } }
  }

  expect_failures = [var.allow]
}

run "allow_access_fails" {
  command = plan

  variables {
    allow = { a = { principal_arns = ["arn:aws:iam::111122223333:role/a"], access = "all" } }
  }

  expect_failures = [var.allow]
}

run "allow_service_fails" {
  command = plan

  variables {
    allow = { a = { principal_arns = ["logs.amazonaws.com"], access = "write" } }
  }

  expect_failures = [var.allow]
}

run "alarms_topic_fails" {
  command = plan

  variables {
    alarms = { sns_topic_arn = "x" }
  }

  expect_failures = [var.alarms]
}

run "alarms_key_fails" {
  command = plan

  variables {
    capacity = { mode = "on_demand" }
    alarms   = { disabled = ["write_capacity"] }
  }

  expect_failures = [var.alarms]
}

run "alarms_threshold_fails" {
  command = plan

  variables {
    alarms = { thresholds = { iterator_age = 0 } }
  }

  expect_failures = [var.alarms]
}

run "alarms_share_fails" {
  command = plan

  variables {
    alarms = { thresholds = { put_success = 99 } }
  }

  expect_failures = [var.alarms]
}
