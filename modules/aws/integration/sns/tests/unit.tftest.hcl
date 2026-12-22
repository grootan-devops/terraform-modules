mock_provider "aws" {
  override_data {
    target = data.aws_caller_identity.current
    values = {
      account_id = "111122223333"
      arn        = "arn:aws:iam::111122223333:role/deployer"
      user_id    = "AROAEXAMPLEEXAMPLE0001"
    }
  }

  override_data {
    target = data.aws_region.current
    values = {
      region = "us-east-1"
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
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0a1b2c3d-4e5f-4a6b-8c7d-9e0f1a2b3c4d"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  # Optional-and-computed arguments carry a sentinel: a run that reads "MOCK-UNSET" proves the
  # module left the argument null (policy is owned by aws_sns_topic_policy; fifo_throughput_scope
  # is FIFO-only). Values are applied at plan so ARNs and sentinels are known in plan runs.
  mock_resource "aws_sns_topic" {
    override_during = plan
    defaults = {
      arn                    = "arn:aws:sns:us-east-1:111122223333:app-dev-orders"
      id                     = "arn:aws:sns:us-east-1:111122223333:app-dev-orders"
      policy                 = "MOCK-UNSET"
      fifo_throughput_scope  = "MOCK-UNSET"
      owner                  = "111122223333"
      region                 = "us-east-1"
      name_prefix            = ""
      beginning_archive_time = ""
      tags_all               = {}
    }
  }

  mock_resource "aws_sns_topic_subscription" {
    defaults = {
      arn = "arn:aws:sns:us-east-1:111122223333:app-dev-orders:0a1b2c3d-4e5f-4a6b-8c7d-9e0f1a2b3c4d"
    }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = {
      arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:app-dev-orders"
    }
  }
}

variables {
  application = "app"
  environment = "dev"
  name        = "orders"
  kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/0a1b2c3d-4e5f-4a6b-8c7d-9e0f1a2b3c4d"
}

# ---------------------------------------------------------------------------
# B1 to B5: names, tags, environment label
# ---------------------------------------------------------------------------

run "defaults" {
  command = plan

  assert {
    condition     = aws_sns_topic.this.name == "app-dev-orders" && output.name == "app-dev-orders"
    error_message = "The topic name must be <application>-<environment>-<name>."
  }

  assert {
    condition = aws_sns_topic.this.tags == tomap({
      Application = "app"
      Environment = "dev"
      Name        = "app-dev-orders"
      ManagedBy   = "Terraform"
    })
    error_message = "The topic must carry exactly the four mandatory tags."
  }

  assert {
    condition     = aws_sns_topic.this.fifo_topic == false && aws_sns_topic.this.content_based_deduplication == null && aws_sns_topic.this.fifo_throughput_scope == "MOCK-UNSET" && aws_sns_topic.this.archive_policy == null
    error_message = "A standard topic must pass null for every FIFO-only argument."
  }

  assert {
    condition     = aws_sns_topic.this.policy == "MOCK-UNSET"
    error_message = "The module must never set aws_sns_topic.policy; aws_sns_topic_policy owns it."
  }

  assert {
    condition     = aws_sns_topic.this.maximum_message_size == 262144 && aws_sns_topic.this.signature_version == 2 && aws_sns_topic.this.tracing_config == "PassThrough"
    error_message = "Topic defaults must be maximum_message_size 262144, signature_version 2 and tracing_config PassThrough."
  }

  assert {
    condition     = length(aws_sns_topic_subscription.this) == 0 && output.subscription_arns == {}
    error_message = "No subscription may exist by default."
  }

  assert {
    condition     = length(aws_sns_topic_data_protection_policy.this) == 0
    error_message = "Data protection must be off by default."
  }

  assert {
    condition     = output.alarm_arns == {}
    error_message = "Alarms must be off by default."
  }
}

run "caller_tags" {
  command = plan

  variables {
    tags = {
      CostCentre = "cc-42"
      Team       = "payments"
    }
  }

  assert {
    condition     = aws_sns_topic.this.tags["CostCentre"] == "cc-42" && aws_sns_topic.this.tags["Team"] == "payments"
    error_message = "Caller tags must be kept on the topic."
  }
}

run "tag_precedence" {
  command = plan

  variables {
    tags = {
      Name        = "caller-name"
      ManagedBy   = "caller"
      Application = "caller-app"
      Environment = "caller-env"
    }
  }

  assert {
    condition     = aws_sns_topic.this.tags["Name"] == "app-dev-orders" && aws_sns_topic.this.tags["ManagedBy"] == "Terraform" && aws_sns_topic.this.tags["Application"] == "app" && aws_sns_topic.this.tags["Environment"] == "dev"
    error_message = "Governance tags must win over caller tags."
  }
}

run "tags_over_limit" {
  command = plan

  variables {
    tags = { for index in range(47) : "Key${index}" => "value" }
  }

  expect_failures = [var.tags]
}

# Keys starting with aws: are reserved by AWS in any casing.
run "tags_aws_prefix_rejected" {
  command = plan

  variables {
    tags = { "AWS:Team" = "orders" }
  }

  expect_failures = [var.tags]
}

run "environment_label_rejects_qa" {
  command = plan

  variables {
    environment = "qa"
  }

  expect_failures = [var.environment]
}

run "environment_label_dev" {
  command = plan

  assert {
    condition     = aws_sns_topic.this.maximum_message_size == 262144 && aws_sns_topic.this.signature_version == 2 && aws_sns_topic.this.tracing_config == "PassThrough" && aws_sns_topic.this.fifo_topic == false && aws_sns_topic.this.kms_master_key_id == var.kms_key_arn
    error_message = "dev settings differ from the shared defaults."
  }
}

run "environment_label_prod" {
  command = plan

  variables {
    environment = "prod"
  }

  assert {
    condition     = output.name == replace(run.environment_label_dev.name, "-dev-", "-prod-")
    error_message = "dev and prod may differ only in the environment label of the name."
  }

  assert {
    condition     = aws_sns_topic.this.maximum_message_size == 262144 && aws_sns_topic.this.signature_version == 2 && aws_sns_topic.this.tracing_config == "PassThrough" && aws_sns_topic.this.fifo_topic == false && aws_sns_topic.this.kms_master_key_id == var.kms_key_arn
    error_message = "prod settings differ from the dev settings."
  }

  assert {
    condition     = length(aws_sns_topic_data_protection_policy.this) == 0 && output.alarm_arns == {}
    error_message = "prod must not switch anything on by itself."
  }
}

run "long_name_at_limit" {
  command = plan

  variables {
    name = join("", [for index in range(248) : "a"])
  }

  assert {
    condition     = length(aws_sns_topic.this.name) == 256
    error_message = "A 256-character standard topic name must be accepted untruncated."
  }
}

run "long_name_standard_rejected" {
  command = plan

  variables {
    name = join("", [for index in range(249) : "a"])
  }

  expect_failures = [var.name]
}

run "long_name_fifo_rejected" {
  command = plan

  variables {
    name = join("", [for index in range(244) : "a"])
    fifo = {
      enabled = true
    }
  }

  expect_failures = [var.name]
}

run "name_with_period_rejected" {
  command = plan

  variables {
    name = "orders.v2"
  }

  expect_failures = [var.name]
}

run "application_with_period_rejected" {
  command = plan

  variables {
    application = "my.app"
  }

  expect_failures = [var.application]
}

# ---------------------------------------------------------------------------
# B6: KMS
# ---------------------------------------------------------------------------

run "kms_key_wiring" {
  command = plan

  assert {
    condition     = aws_sns_topic.this.kms_master_key_id == var.kms_key_arn
    error_message = "The topic must be encrypted with kms_key_arn."
  }

  assert {
    condition     = output.kms_key_arn == var.kms_key_arn
    error_message = "The kms_key_arn output must equal the input."
  }
}

run "kms_key_id_accepted" {
  command = plan

  variables {
    kms_key_arn = "0a1b2c3d-4e5f-4a6b-8c7d-9e0f1a2b3c4d"
  }

  assert {
    condition     = aws_sns_topic.this.kms_master_key_id == "0a1b2c3d-4e5f-4a6b-8c7d-9e0f1a2b3c4d"
    error_message = "A key ID must be passed through unchanged."
  }
}

# An absent or null kms_key_arn is a Terraform core error (no default, nullable = false) that
# expect_failures cannot catch and that aborts the file; tests/verify_modules.py checks both
# statically. An empty value is the closest catchable case.
run "kms_key_empty_rejected" {
  command = plan

  variables {
    kms_key_arn = ""
  }

  expect_failures = [var.kms_key_arn]
}

run "kms_key_alias_rejected" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:alias/app-dev"
  }

  expect_failures = [var.kms_key_arn]
}

run "kms_key_aws_managed_alias_rejected" {
  command = plan

  variables {
    kms_key_arn = "alias/aws/sns"
  }

  expect_failures = [var.kms_key_arn]
}

run "kms_key_disabled" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0a1b2c3d-4e5f-4a6b-8c7d-9e0f1a2b3c4d"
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

run "kms_key_aws_managed" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0a1b2c3d-4e5f-4a6b-8c7d-9e0f1a2b3c4d"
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

run "kms_key_asymmetric_spec" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0a1b2c3d-4e5f-4a6b-8c7d-9e0f1a2b3c4d"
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

run "kms_key_wrong_usage" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0a1b2c3d-4e5f-4a6b-8c7d-9e0f1a2b3c4d"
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

run "kms_key_other_account" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0a1b2c3d-4e5f-4a6b-8c7d-9e0f1a2b3c4d"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "other-account"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

# ---------------------------------------------------------------------------
# Topic settings and FIFO
# ---------------------------------------------------------------------------

run "topic_settings" {
  command = plan

  variables {
    topic = {
      maximum_message_size = 1048576
      signature_version    = 1
      tracing_config       = "Active"
    }
  }

  assert {
    condition     = aws_sns_topic.this.maximum_message_size == 1048576 && aws_sns_topic.this.signature_version == 1 && aws_sns_topic.this.tracing_config == "Active"
    error_message = "Topic settings must reach the topic."
  }
}

run "fifo_topic" {
  command = plan

  variables {
    fifo = {
      enabled                     = true
      content_based_deduplication = true
      throughput_scope            = "MessageGroup"
      archive_retention_days      = 30
    }
    subscriptions = {
      worker = {
        endpoint_arn          = "arn:aws:sqs:us-east-1:111122223333:app-dev-worker.fifo"
        dead_letter_queue_arn = "arn:aws:sqs:us-east-1:111122223333:app-dev-worker-dlq.fifo"
      }
    }
    publishers = {
      alarms = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:*"
    }
  }

  assert {
    condition     = aws_sns_topic.this.name == "app-dev-orders.fifo" && output.name == "app-dev-orders.fifo"
    error_message = "A FIFO topic name must end with .fifo."
  }

  assert {
    condition     = aws_sns_topic.this.fifo_topic == true && aws_sns_topic.this.content_based_deduplication == true && aws_sns_topic.this.fifo_throughput_scope == "MessageGroup"
    error_message = "FIFO settings must reach the topic."
  }

  assert {
    condition     = jsondecode(aws_sns_topic.this.archive_policy) == { MessageRetentionPeriod = "30" }
    error_message = "archive_retention_days must render the archive policy."
  }

  assert {
    condition     = aws_sns_topic.this.tags["Name"] == "app-dev-orders.fifo"
    error_message = "The Name tag of a FIFO topic must be the topic name."
  }
}

run "fifo_topic_defaults" {
  command = plan

  variables {
    fifo = {
      enabled = true
    }
  }

  assert {
    condition     = aws_sns_topic.this.content_based_deduplication == false && aws_sns_topic.this.fifo_throughput_scope == "Topic" && aws_sns_topic.this.archive_policy == null
    error_message = "A FIFO topic must set explicit deduplication and throughput scope defaults and no archive policy."
  }
}

run "topic_message_size_out_of_range" {
  command = plan

  variables {
    topic = {
      maximum_message_size = 512
    }
  }

  expect_failures = [var.topic]
}

run "topic_signature_version_invalid" {
  command = plan

  variables {
    topic = {
      signature_version = 3
    }
  }

  expect_failures = [var.topic]
}

run "topic_tracing_config_invalid" {
  command = plan

  variables {
    topic = {
      tracing_config = "On"
    }
  }

  expect_failures = [var.topic]
}

# V7
run "fifo_active_tracing_rejected" {
  command = plan

  variables {
    fifo = {
      enabled = true
    }
    topic = {
      tracing_config = "Active"
    }
  }

  expect_failures = [var.topic]
}

# V8
run "large_messages_with_many_subscriptions_rejected" {
  command = plan

  variables {
    topic = {
      maximum_message_size = 1048576
    }
    subscriptions = {
      for index in range(101) : "queue${index}" => {
        endpoint_arn          = "arn:aws:sqs:us-east-1:111122223333:app-dev-q${index}"
        dead_letter_queue_arn = "arn:aws:sqs:us-east-1:111122223333:app-dev-dlq"
      }
    }
  }

  expect_failures = [var.topic]
}

# V6
run "fifo_settings_on_standard_topic_rejected" {
  command = plan

  variables {
    fifo = {
      content_based_deduplication = true
    }
  }

  expect_failures = [var.fifo]
}

# V15
run "fifo_archive_retention_out_of_range" {
  command = plan

  variables {
    fifo = {
      enabled                = true
      archive_retention_days = 366
    }
  }

  expect_failures = [var.fifo]
}

# V15
run "fifo_throughput_scope_invalid" {
  command = plan

  variables {
    fifo = {
      enabled          = true
      throughput_scope = "Queue"
    }
  }

  expect_failures = [var.fifo]
}

# ---------------------------------------------------------------------------
# Subscriptions
# ---------------------------------------------------------------------------

run "subscriptions" {
  command = plan

  variables {
    subscriptions = {
      queue = {
        endpoint_arn          = "arn:aws:sqs:us-east-1:111122223333:app-dev-worker"
        dead_letter_queue_arn = "arn:aws:sqs:us-east-1:111122223333:app-dev-worker-dlq"
        raw_message_delivery  = true
        filter_policy         = "{\"eventType\":[\"order_placed\"]}"
        filter_policy_scope   = "MessageBody"
      }
      handler = {
        endpoint_arn = "arn:aws:lambda:us-east-1:111122223333:function:app-dev-handler"
      }
    }
  }

  assert {
    condition     = aws_sns_topic_subscription.this["queue"].protocol == "sqs" && aws_sns_topic_subscription.this["handler"].protocol == "lambda"
    error_message = "The protocol must be derived from the endpoint ARN."
  }

  assert {
    condition     = jsondecode(aws_sns_topic_subscription.this["queue"].redrive_policy) == { deadLetterTargetArn = "arn:aws:sqs:us-east-1:111122223333:app-dev-worker-dlq" }
    error_message = "An SQS subscription must carry a redrive policy to its DLQ."
  }

  assert {
    condition     = aws_sns_topic_subscription.this["handler"].redrive_policy == null
    error_message = "A Lambda subscription without a DLQ must carry no redrive policy."
  }

  assert {
    condition     = aws_sns_topic_subscription.this["queue"].raw_message_delivery == true && aws_sns_topic_subscription.this["queue"].filter_policy_scope == "MessageBody"
    error_message = "Subscription settings must reach the subscription."
  }
}

run "subscription_arns_output" {
  command = apply

  state_key = "subscription_arns_output"

  variables {
    subscriptions = {
      queue = {
        endpoint_arn          = "arn:aws:sqs:us-east-1:111122223333:app-dev-worker"
        dead_letter_queue_arn = "arn:aws:sqs:us-east-1:111122223333:app-dev-worker-dlq"
      }
    }
  }

  assert {
    condition     = keys(output.subscription_arns) == ["queue"]
    error_message = "subscription_arns must be keyed by subscription key."
  }

  assert {
    condition     = aws_sns_topic_subscription.this["queue"].topic_arn == output.arn
    error_message = "The subscription must attach to this topic."
  }
}

run "subscription_key_invalid" {
  command = plan

  variables {
    subscriptions = {
      "Worker-Queue" = {
        endpoint_arn          = "arn:aws:sqs:us-east-1:111122223333:app-dev-worker"
        dead_letter_queue_arn = "arn:aws:sqs:us-east-1:111122223333:app-dev-worker-dlq"
      }
    }
  }

  expect_failures = [var.subscriptions]
}

# V13
run "subscription_endpoint_wrong_type" {
  command = plan

  variables {
    subscriptions = {
      worker = {
        endpoint_arn          = "arn:aws:sns:us-east-1:111122223333:other-topic"
        dead_letter_queue_arn = "arn:aws:sqs:us-east-1:111122223333:app-dev-worker-dlq"
      }
    }
  }

  expect_failures = [var.subscriptions]
}

# V13
run "subscription_dlq_wrong_type" {
  command = plan

  variables {
    subscriptions = {
      worker = {
        endpoint_arn          = "arn:aws:sqs:us-east-1:111122223333:app-dev-worker"
        dead_letter_queue_arn = "arn:aws:lambda:us-east-1:111122223333:function:app-dev-handler"
      }
    }
  }

  expect_failures = [var.subscriptions]
}

# V12
run "sqs_subscription_without_dlq_rejected" {
  command = plan

  variables {
    subscriptions = {
      worker = {
        endpoint_arn = "arn:aws:sqs:us-east-1:111122223333:app-dev-worker"
      }
    }
  }

  expect_failures = [var.subscriptions]
}

# V1: FIFO subscriber to standard topic rejected.
run "fifo_subscriber_to_standard_topic_rejected" {
  command = plan

  variables {
    subscriptions = {
      worker = {
        endpoint_arn          = "arn:aws:sqs:us-east-1:111122223333:app-dev-worker.fifo"
        dead_letter_queue_arn = "arn:aws:sqs:us-east-1:111122223333:app-dev-worker-dlq.fifo"
      }
    }
  }

  expect_failures = [var.subscriptions]
}

# V2
run "lambda_subscriber_to_fifo_topic_rejected" {
  command = plan

  variables {
    fifo = {
      enabled = true
    }
    subscriptions = {
      handler = {
        endpoint_arn = "arn:aws:lambda:us-east-1:111122223333:function:app-dev-handler"
      }
    }
  }

  expect_failures = [var.subscriptions]
}

# V3
run "dlq_type_differs_from_queue_rejected" {
  command = plan

  variables {
    fifo = {
      enabled = true
    }
    subscriptions = {
      worker = {
        endpoint_arn          = "arn:aws:sqs:us-east-1:111122223333:app-dev-worker.fifo"
        dead_letter_queue_arn = "arn:aws:sqs:us-east-1:111122223333:app-dev-worker-dlq"
      }
    }
  }

  expect_failures = [var.subscriptions]
}

# V3
run "lambda_fifo_dlq_rejected" {
  command = plan

  variables {
    subscriptions = {
      handler = {
        endpoint_arn          = "arn:aws:lambda:us-east-1:111122223333:function:app-dev-handler"
        dead_letter_queue_arn = "arn:aws:sqs:us-east-1:111122223333:app-dev-handler-dlq.fifo"
      }
    }
  }

  expect_failures = [var.subscriptions]
}

# V9: subscriptions per FIFO topic (100) is an adjustable quota, listed in the README and not
# checked at plan (standard 08 section 8.9).
run "fifo_topic_over_100_subscriptions_allowed" {
  command = plan

  variables {
    fifo = {
      enabled = true
    }
    subscriptions = {
      for index in range(101) : "queue${index}" => {
        endpoint_arn          = "arn:aws:sqs:us-east-1:111122223333:app-dev-q${index}.fifo"
        dead_letter_queue_arn = "arn:aws:sqs:us-east-1:111122223333:app-dev-dlq.fifo"
      }
    }
  }

  assert {
    condition     = length(aws_sns_topic_subscription.this) == 101
    error_message = "A FIFO topic with 101 subscriptions must plan; the quota is adjustable."
  }
}

# V9: filter policies per topic (200) is an adjustable quota, listed in the README and not checked
# at plan (standard 08 section 8.9), the same as subscriptions per FIFO topic above.
run "over_200_filter_policies_allowed" {
  command = plan

  variables {
    subscriptions = {
      for index in range(201) : "queue${index}" => {
        endpoint_arn          = "arn:aws:sqs:us-east-1:111122223333:app-dev-q${index}"
        dead_letter_queue_arn = "arn:aws:sqs:us-east-1:111122223333:app-dev-dlq"
        filter_policy         = "{\"eventType\":[\"order_placed\"]}"
      }
    }
  }

  assert {
    condition     = length([for subscription in aws_sns_topic_subscription.this : subscription if subscription.filter_policy != null]) == 201
    error_message = "A topic with 201 filter policies must plan; the quota is adjustable."
  }
}

# V13: an SQS queue name is at most 80 characters, .fifo included.
run "subscription_queue_name_over_80_rejected" {
  command = plan

  variables {
    fifo = {
      enabled = true
    }
    subscriptions = {
      worker = {
        endpoint_arn          = "arn:aws:sqs:us-east-1:111122223333:${join("", [for i in range(76) : "q"])}.fifo"
        dead_letter_queue_arn = "arn:aws:sqs:us-east-1:111122223333:app-dev-worker-dlq.fifo"
      }
    }
  }

  expect_failures = [var.subscriptions]
}

run "subscription_dlq_name_over_80_rejected" {
  command = plan

  variables {
    subscriptions = {
      worker = {
        endpoint_arn          = "arn:aws:sqs:us-east-1:111122223333:app-dev-worker"
        dead_letter_queue_arn = "arn:aws:sqs:us-east-1:111122223333:${join("", [for i in range(81) : "d"])}"
      }
    }
  }

  expect_failures = [var.subscriptions]
}

run "subscription_queue_name_80_with_fifo_accepted" {
  command = plan

  variables {
    fifo = {
      enabled = true
    }
    subscriptions = {
      worker = {
        endpoint_arn          = "arn:aws:sqs:us-east-1:111122223333:${join("", [for i in range(75) : "q"])}.fifo"
        dead_letter_queue_arn = "arn:aws:sqs:us-east-1:111122223333:${join("", [for i in range(75) : "d"])}.fifo"
      }
    }
  }

  assert {
    condition     = aws_sns_topic_subscription.this["worker"].protocol == "sqs"
    error_message = "A 75-character queue name plus .fifo (80 characters) must be accepted."
  }
}

# V10
run "raw_delivery_on_lambda_rejected" {
  command = plan

  variables {
    subscriptions = {
      handler = {
        endpoint_arn         = "arn:aws:lambda:us-east-1:111122223333:function:app-dev-handler"
        raw_message_delivery = true
      }
    }
  }

  expect_failures = [var.subscriptions]
}

# V11
run "filter_policy_scope_without_policy_rejected" {
  command = plan

  variables {
    subscriptions = {
      handler = {
        endpoint_arn        = "arn:aws:lambda:us-east-1:111122223333:function:app-dev-handler"
        filter_policy_scope = "MessageBody"
      }
    }
  }

  expect_failures = [var.subscriptions]
}

run "filter_policy_invalid_json_rejected" {
  command = plan

  variables {
    subscriptions = {
      handler = {
        endpoint_arn  = "arn:aws:lambda:us-east-1:111122223333:function:app-dev-handler"
        filter_policy = "{eventType:"
      }
    }
  }

  expect_failures = [var.subscriptions]
}

run "filter_policy_scope_invalid_rejected" {
  command = plan

  variables {
    subscriptions = {
      handler = {
        endpoint_arn        = "arn:aws:lambda:us-east-1:111122223333:function:app-dev-handler"
        filter_policy       = "{\"eventType\":[\"order_placed\"]}"
        filter_policy_scope = "MessageHeaders"
      }
    }
  }

  expect_failures = [var.subscriptions]
}

# P1
run "subscription_in_other_region_rejected" {
  command = plan

  variables {
    subscriptions = {
      worker = {
        endpoint_arn          = "arn:aws:sqs:us-west-2:111122223333:app-dev-worker"
        dead_letter_queue_arn = "arn:aws:sqs:us-west-2:111122223333:app-dev-worker-dlq"
      }
    }
  }

  expect_failures = [aws_sns_topic.this]
}

# P1
run "dlq_in_other_region_rejected" {
  command = plan

  variables {
    subscriptions = {
      worker = {
        endpoint_arn          = "arn:aws:sqs:us-east-1:111122223333:app-dev-worker"
        dead_letter_queue_arn = "arn:aws:sqs:us-west-2:111122223333:app-dev-worker-dlq"
      }
    }
  }

  expect_failures = [aws_sns_topic.this]
}

# ---------------------------------------------------------------------------
# B7: publishers, topic policy and integration contracts
# ---------------------------------------------------------------------------

run "topic_policy" {
  command = apply

  state_key = "topic_policy"

  variables {
    publishers = {
      uploads = "arn:aws:s3:::app-dev-uploads"
      alarms  = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:*"
      vault   = "arn:aws:backup:us-east-1:111122223333:backup-vault:app-dev-vault"
    }
    policy_statements = {
      AllowAuditRole = {
        actions        = ["SNS:GetTopicAttributes"]
        aws_principals = ["arn:aws:iam::111122223333:role/app-dev-audit"]
        conditions = [
          {
            test     = "StringEquals"
            variable = "aws:PrincipalTag/team"
            values   = ["audit"]
          },
        ]
      }
    }
  }

  assert {
    condition     = aws_sns_topic_policy.this.arn == output.arn
    error_message = "The topic policy must attach to this topic."
  }

  assert {
    condition = jsondecode(aws_sns_topic_policy.this.policy).Statement[0] == {
      Sid       = "DenyInsecureTransport"
      Effect    = "Deny"
      Principal = "*"
      Action    = "SNS:Publish"
      Resource  = "arn:aws:sns:us-east-1:111122223333:app-dev-orders"
      Condition = {
        Bool = {
          "aws:SecureTransport" = "false"
        }
      }
    }
    error_message = "The first statement must be the TLS-only deny."
  }

  assert {
    condition = alltrue([
      for statement in jsondecode(aws_sns_topic_policy.this.policy).Statement :
      !anytrue([for action in flatten([statement.Action]) : strcontains(action, "*")]) && !strcontains(jsonencode(statement.Resource), "*")
    ])
    error_message = "No statement may have a wildcard action or resource."
  }

  assert {
    condition     = length(regexall("\\*", aws_sns_topic_policy.this.policy)) == 2
    error_message = "The only wildcards must be the TLS deny principal and the README-named alarm:* source ARN."
  }

  assert {
    condition = { for statement in jsondecode(aws_sns_topic_policy.this.policy).Statement : statement.Sid => statement }["PublisherUploads"] == {
      Sid       = "PublisherUploads"
      Effect    = "Allow"
      Principal = { Service = "s3.amazonaws.com" }
      Action    = "SNS:Publish"
      Resource  = "arn:aws:sns:us-east-1:111122223333:app-dev-orders"
      Condition = {
        ArnEquals    = { "aws:SourceArn" = "arn:aws:s3:::app-dev-uploads" }
        StringEquals = { "aws:SourceAccount" = "111122223333" }
      }
    }
    error_message = "The S3 publisher statement must use ArnEquals aws:SourceArn and aws:SourceAccount."
  }

  assert {
    condition = { for statement in jsondecode(aws_sns_topic_policy.this.policy).Statement : statement.Sid => statement }["PublisherAlarms"] == {
      Sid       = "PublisherAlarms"
      Effect    = "Allow"
      Principal = { Service = "cloudwatch.amazonaws.com" }
      Action    = "SNS:Publish"
      Resource  = "arn:aws:sns:us-east-1:111122223333:app-dev-orders"
      Condition = {
        ArnLike      = { "aws:SourceArn" = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:*" }
        StringEquals = { "aws:SourceAccount" = "111122223333" }
      }
    }
    error_message = "The CloudWatch publisher statement must use ArnLike aws:SourceArn and aws:SourceAccount."
  }

  assert {
    condition = { for statement in jsondecode(aws_sns_topic_policy.this.policy).Statement : statement.Sid => statement }["PublisherVault"] == {
      Sid       = "PublisherVault"
      Effect    = "Allow"
      Principal = { Service = "backup.amazonaws.com" }
      Action    = "SNS:Publish"
      Resource  = "arn:aws:sns:us-east-1:111122223333:app-dev-orders"
    }
    error_message = "The Backup publisher statement must have no condition."
  }

  assert {
    condition = { for statement in jsondecode(aws_sns_topic_policy.this.policy).Statement : statement.Sid => statement }["AllowAuditRole"] == {
      Sid       = "AllowAuditRole"
      Effect    = "Allow"
      Principal = { AWS = ["arn:aws:iam::111122223333:role/app-dev-audit"] }
      Action    = ["SNS:GetTopicAttributes"]
      Resource  = "arn:aws:sns:us-east-1:111122223333:app-dev-orders"
      Condition = {
        StringEquals = { "aws:PrincipalTag/team" = ["audit"] }
      }
    }
    error_message = "policy_statements must render as Allow statements on this topic."
  }

  assert {
    condition     = length(jsondecode(aws_sns_topic_policy.this.policy).Statement) == 5
    error_message = "The policy must hold the TLS deny, three publishers and one extra statement."
  }

  assert {
    condition     = aws_sns_topic.this.policy == "MOCK-UNSET"
    error_message = "The module must never set aws_sns_topic.policy; aws_sns_topic_policy owns it."
  }
}

run "topic_policy_defaults_to_tls_deny_only" {
  command = apply

  state_key = "topic_policy_defaults"

  assert {
    condition     = length(jsondecode(aws_sns_topic_policy.this.policy).Statement) == 1 && jsondecode(aws_sns_topic_policy.this.policy).Version == "2012-10-17"
    error_message = "With no publishers the policy must hold only the TLS deny."
  }
}

run "cloudwatch_publisher_non_ascii_uses_account_only" {
  command = apply

  state_key = "cloudwatch_non_ascii"

  variables {
    publishers = {
      alarms = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:café-latency"
    }
  }

  assert {
    condition = { for statement in jsondecode(aws_sns_topic_policy.this.policy).Statement : statement.Sid => statement }["PublisherAlarms"].Condition == {
      StringEquals = { "aws:SourceAccount" = "111122223333" }
    }
    error_message = "An alarm ARN with non-ASCII characters must use only aws:SourceAccount."
  }
}

run "publisher_key_invalid" {
  command = plan

  variables {
    publishers = {
      "upload-bucket" = "arn:aws:s3:::app-dev-uploads"
    }
  }

  expect_failures = [var.publishers]
}

# V13
run "publisher_wrong_type" {
  command = plan

  variables {
    publishers = {
      uploads = "arn:aws:sqs:us-east-1:111122223333:app-dev-worker"
    }
  }

  expect_failures = [var.publishers]
}

# V4
run "s3_publisher_on_fifo_rejected" {
  command = plan

  variables {
    fifo = {
      enabled = true
    }
    publishers = {
      uploads = "arn:aws:s3:::app-dev-uploads"
    }
  }

  expect_failures = [var.publishers]
}

# V5
run "backup_publisher_on_fifo_rejected" {
  command = plan

  variables {
    fifo = {
      enabled = true
    }
    publishers = {
      vault = "arn:aws:backup:us-east-1:111122223333:backup-vault:app-dev-vault"
    }
  }

  expect_failures = [var.publishers]
}

# P1
run "publisher_in_other_account_rejected" {
  command = plan

  # The caller runs in another account; the ARNs below stay in 111122223333.
  override_data {
    target = data.aws_caller_identity.current
    values = {
      account_id = "other-account"
    }
  }

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0a1b2c3d-4e5f-4a6b-8c7d-9e0f1a2b3c4d"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "other-account"
    }
  }

  variables {
    publishers = {
      alarms = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:*"
    }
  }

  expect_failures = [aws_sns_topic.this]
}

# V18
run "policy_statement_reserved_sid_rejected" {
  command = plan

  variables {
    policy_statements = {
      DenyInsecureTransport = {
        actions            = ["SNS:Publish"]
        service_principals = ["events.amazonaws.com"]
      }
    }
  }

  expect_failures = [var.policy_statements]
}

# V18
run "policy_statement_publisher_sid_rejected" {
  command = plan

  variables {
    policy_statements = {
      PublisherEvents = {
        actions            = ["SNS:Publish"]
        service_principals = ["events.amazonaws.com"]
      }
    }
  }

  expect_failures = [var.policy_statements]
}

run "policy_statement_sid_charset_rejected" {
  command = plan

  variables {
    policy_statements = {
      "allow-events" = {
        actions            = ["SNS:Publish"]
        service_principals = ["events.amazonaws.com"]
      }
    }
  }

  expect_failures = [var.policy_statements]
}

# V18
run "policy_statement_wildcard_action_rejected" {
  command = plan

  variables {
    policy_statements = {
      AllowEvents = {
        actions            = ["SNS:*"]
        service_principals = ["events.amazonaws.com"]
      }
    }
  }

  expect_failures = [var.policy_statements]
}

# V18
run "policy_statement_wildcard_principal_rejected" {
  command = plan

  variables {
    policy_statements = {
      AllowAnyone = {
        actions        = ["SNS:Publish"]
        aws_principals = ["*"]
      }
    }
  }

  expect_failures = [var.policy_statements]
}

# Risk 4: a bare account ID is rewritten to a root ARN by AWS.
run "policy_statement_bare_account_rejected" {
  command = plan

  variables {
    policy_statements = {
      AllowAccount = {
        actions        = ["SNS:Publish"]
        aws_principals = ["111122223333"]
      }
    }
  }

  expect_failures = [var.policy_statements]
}

run "policy_statement_wildcard_service_principal_rejected" {
  command = plan

  variables {
    policy_statements = {
      AllowAnyService = {
        actions            = ["SNS:Publish"]
        service_principals = ["*"]
      }
    }
  }

  expect_failures = [var.policy_statements]
}

run "policy_statement_without_principal_rejected" {
  command = plan

  variables {
    policy_statements = {
      AllowNobody = {
        actions = ["SNS:Publish"]
      }
    }
  }

  expect_failures = [var.policy_statements]
}

# ---------------------------------------------------------------------------
# Data protection
# ---------------------------------------------------------------------------

run "data_protection_enabled" {
  command = plan

  variables {
    data_protection = {
      create = true
      statements = [
        {
          sid              = "AuditInbound"
          direction        = "Inbound"
          data_identifiers = ["arn:aws:dataprotection::aws:data-identifier/EmailAddress"]
          operation        = "Audit"
          audit = {
            sample_rate = 99
            findings_destination = {
              log_group = "/aws/vendedlogs/app-dev-orders-findings"
            }
          }
        },
        {
          sid              = "DenyInbound"
          direction        = "Inbound"
          principals       = ["arn:aws:iam::111122223333:role/app-dev-publisher"]
          data_identifiers = ["arn:aws:dataprotection::aws:data-identifier/CreditCardNumber"]
          operation        = "Deny"
        },
        {
          sid              = "MaskOutbound"
          direction        = "Outbound"
          data_identifiers = ["arn:aws:dataprotection::aws:data-identifier/EmailAddress"]
          operation        = "Deidentify"
          deidentify = {
            mask_character = "#"
          }
        },
      ]
    }
  }

  assert {
    condition     = length(aws_sns_topic_data_protection_policy.this) == 1
    error_message = "data_protection.create = true must create one policy."
  }

  assert {
    condition = jsondecode(aws_sns_topic_data_protection_policy.this["this"].policy) == {
      Name    = "app-dev-orders"
      Version = "2021-06-01"
      Statement = [
        {
          Sid            = "AuditInbound"
          DataDirection  = "Inbound"
          Principal      = ["*"]
          DataIdentifier = ["arn:aws:dataprotection::aws:data-identifier/EmailAddress"]
          Operation = {
            Audit = {
              SampleRate = "99"
              FindingsDestination = {
                CloudWatchLogs = { LogGroup = "/aws/vendedlogs/app-dev-orders-findings" }
              }
            }
          }
        },
        {
          Sid            = "DenyInbound"
          DataDirection  = "Inbound"
          Principal      = ["arn:aws:iam::111122223333:role/app-dev-publisher"]
          DataIdentifier = ["arn:aws:dataprotection::aws:data-identifier/CreditCardNumber"]
          Operation      = { Deny = {} }
        },
        {
          Sid            = "MaskOutbound"
          DataDirection  = "Outbound"
          Principal      = ["*"]
          DataIdentifier = ["arn:aws:dataprotection::aws:data-identifier/EmailAddress"]
          Operation = {
            Deidentify = {
              MaskConfig = { MaskWithCharacter = "#" }
            }
          }
        },
      ]
    }
    error_message = "The data protection policy must render Version 2021-06-01 and each operation."
  }
}

run "data_protection_redact" {
  command = plan

  variables {
    data_protection = {
      create      = true
      name        = "orders-pii"
      description = "Redact email addresses"
      statements = [
        {
          sid              = "RedactOutbound"
          direction        = "Outbound"
          data_identifiers = ["arn:aws:dataprotection::aws:data-identifier/EmailAddress"]
          operation        = "Deidentify"
          deidentify = {
            redact = true
          }
        },
      ]
    }
  }

  assert {
    condition     = jsondecode(aws_sns_topic_data_protection_policy.this["this"].policy).Statement[0].Operation == { Deidentify = { RedactConfig = {} } }
    error_message = "redact = true must render RedactConfig."
  }

  assert {
    condition     = jsondecode(aws_sns_topic_data_protection_policy.this["this"].policy).Name == "orders-pii" && jsondecode(aws_sns_topic_data_protection_policy.this["this"].policy).Description == "Redact email addresses"
    error_message = "name and description must reach the policy."
  }
}

# V16
run "data_protection_without_statements_rejected" {
  command = plan

  variables {
    data_protection = {
      create = true
    }
  }

  expect_failures = [var.data_protection]
}

# V16
run "data_protection_two_audit_statements_rejected" {
  command = plan

  variables {
    data_protection = {
      create = true
      statements = [
        for sid in ["AuditOne", "AuditTwo"] : {
          sid              = sid
          direction        = "Inbound"
          data_identifiers = ["arn:aws:dataprotection::aws:data-identifier/EmailAddress"]
          operation        = "Audit"
          audit = {
            sample_rate = 50
          }
        }
      ]
    }
  }

  expect_failures = [var.data_protection]
}

# V16
run "data_protection_sample_rate_rejected" {
  command = plan

  variables {
    data_protection = {
      create = true
      statements = [
        {
          sid              = "AuditInbound"
          direction        = "Inbound"
          data_identifiers = ["arn:aws:dataprotection::aws:data-identifier/EmailAddress"]
          operation        = "Audit"
          audit = {
            sample_rate = 100
          }
        },
      ]
    }
  }

  expect_failures = [var.data_protection]
}

# V16
run "data_protection_log_group_prefix_rejected" {
  command = plan

  variables {
    data_protection = {
      create = true
      statements = [
        {
          sid              = "AuditInbound"
          direction        = "Inbound"
          data_identifiers = ["arn:aws:dataprotection::aws:data-identifier/EmailAddress"]
          operation        = "Audit"
          audit = {
            sample_rate = 10
            no_findings_destination = {
              log_group = "/app/dev/orders"
            }
          }
        },
      ]
    }
  }

  expect_failures = [var.data_protection]
}

run "data_protection_statement_fields_rejected" {
  command = plan

  variables {
    data_protection = {
      create = true
      statements = [
        {
          sid              = "DenySideways"
          direction        = "Sideways"
          data_identifiers = ["arn:aws:dataprotection::aws:data-identifier/EmailAddress"]
          operation        = "Deny"
        },
      ]
    }
  }

  expect_failures = [var.data_protection]
}

run "data_protection_operation_block_mismatch_rejected" {
  command = plan

  variables {
    data_protection = {
      create = true
      statements = [
        {
          sid              = "MaskOutbound"
          direction        = "Outbound"
          data_identifiers = ["arn:aws:dataprotection::aws:data-identifier/EmailAddress"]
          operation        = "Deidentify"
          deidentify = {
            mask_character = "#"
            redact         = true
          }
        },
      ]
    }
  }

  expect_failures = [var.data_protection]
}

# P2
run "data_protection_policy_too_large_rejected" {
  command = plan

  variables {
    data_protection = {
      create = true
      statements = [
        {
          sid              = "DenyInbound"
          direction        = "Inbound"
          data_identifiers = [for index in range(400) : "arn:aws:dataprotection::111122223333:data-identifier/custom-identifier-number-${index}"]
          operation        = "Deny"
        },
      ]
    }
  }

  expect_failures = [aws_sns_topic_data_protection_policy.this]
}

# ---------------------------------------------------------------------------
# B8: alarms
# ---------------------------------------------------------------------------

run "alarms_enabled" {
  command = plan

  variables {
    alarms = {
      create        = true
      sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:app-dev-alerts"
    }
  }

  assert {
    condition     = toset(keys(output.alarm_arns)) == toset(["notifications_failed", "redriven_to_dlq", "redrive_failed"])
    error_message = "alarms.create = true must create every documented alarm key."
  }

  assert {
    condition     = alltrue([for alarm in values(local.alarm_definitions) : alarm.dimensions == { TopicName = "app-dev-orders" } && alarm.namespace == "AWS/SNS" && alarm.statistic == "Sum" && alarm.period == 300])
    error_message = "Every alarm must use AWS/SNS, Sum, 300 seconds and TopicName = topic name."
  }
}

run "alarms_disabled_key_and_threshold" {
  command = plan

  variables {
    alarms = {
      create        = true
      sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:app-dev-alerts"
      disabled      = ["redriven_to_dlq"]
      thresholds = {
        notifications_failed = 5
      }
    }
  }

  assert {
    condition     = toset(keys(output.alarm_arns)) == toset(["notifications_failed", "redrive_failed"])
    error_message = "A key in alarms.disabled must be skipped."
  }

  assert {
    condition     = local.alarm_definitions["notifications_failed"].threshold == 5 && local.alarm_definitions["redrive_failed"].threshold == 1
    error_message = "thresholds must override only the named key."
  }
}

run "alarms_fifo_dimension" {
  command = plan

  variables {
    fifo = {
      enabled = true
    }
    alarms = {
      create        = true
      sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:app-dev-alerts"
    }
  }

  assert {
    condition     = local.alarm_definitions["notifications_failed"].dimensions == { TopicName = "app-dev-orders.fifo" }
    error_message = "The TopicName dimension must be the topic name, with .fifo on a FIFO topic."
  }
}

run "alarm_arns_output" {
  command = apply

  state_key = "alarm_arns_output"

  variables {
    alarms = {
      create        = true
      sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:app-dev-alerts"
    }
  }

  assert {
    condition     = length(output.alarm_arns) == 3 && alltrue([for arn in values(output.alarm_arns) : startswith(arn, "arn:aws:cloudwatch:")])
    error_message = "alarm_arns must map each alarm key to its ARN."
  }
}

# V17
run "alarms_unknown_disabled_key_rejected" {
  command = plan

  variables {
    alarms = {
      disabled = ["queue_depth"]
    }
  }

  expect_failures = [var.alarms]
}

# V17
run "alarms_unknown_threshold_key_rejected" {
  command = plan

  variables {
    alarms = {
      thresholds = {
        queue_depth = 10
      }
    }
  }

  expect_failures = [var.alarms]
}

# V17
run "alarms_sns_topic_arn_invalid_rejected" {
  command = plan

  variables {
    alarms = {
      sns_topic_arn = "arn:aws:sqs:us-east-1:111122223333:ops-alerts"
    }
  }

  expect_failures = [var.alarms]
}

# V17
run "alarms_threshold_zero_rejected" {
  command = plan

  variables {
    alarms = {
      thresholds = {
        notifications_failed = 0
      }
    }
  }

  expect_failures = [var.alarms]
}

# Alarm names are <application>-<environment>-<name>-<key>, at most 255 characters. "app-dev-"
# is 8 characters, so a 226-character name renders 234 and notifications_failed (20) makes 255.
run "alarm_name_at_limit" {
  command = plan

  variables {
    name = join("", [for i in range(226) : "n"])
    alarms = {
      create        = true
      sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:app-dev-alerts"
    }
  }

  assert {
    condition     = length(local.alarm_definitions) == 3
    error_message = "Alarm names of exactly 255 characters must pass."
  }
}

run "alarm_name_too_long_rejected" {
  command = plan

  variables {
    name = join("", [for i in range(227) : "n"])
    alarms = {
      create        = true
      sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:app-dev-alerts"
    }
  }

  expect_failures = [var.alarms]
}

run "alarm_name_too_long_key_disabled" {
  command = plan

  variables {
    name = join("", [for i in range(227) : "n"])
    alarms = {
      create        = true
      sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:app-dev-alerts"
      disabled      = ["notifications_failed"]
    }
  }

  assert {
    condition     = toset(keys(local.alarm_definitions)) == toset(["redriven_to_dlq", "redrive_failed"])
    error_message = "Disabling the longest key must let the shorter alarm names pass."
  }
}

run "alarm_name_long_topic_alarms_off" {
  command = plan

  variables {
    name = join("", [for i in range(240) : "n"])
  }

  assert {
    condition     = length(local.alarm_definitions) == 0
    error_message = "A long topic name must pass when alarms are off."
  }
}

run "alarms_without_topic_warns" {
  command = plan

  variables {
    alarms = {
      create = true
    }
  }

  expect_failures = [check.alarm_actions]
}

run "alarms_on_own_topic_warns" {
  command = plan

  variables {
    alarms = {
      create        = true
      sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:app-dev-orders"
    }
  }

  expect_failures = [check.alarm_loop]
}
