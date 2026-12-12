# Unit tests. mock_provider "aws" makes no AWS calls. Runs that assert on computed
# values or JSON policy content use command = apply, which is safe with a mock.

mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = {
      account_id = "123456789012"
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
      region = "us-east-1"
    }
  }

  mock_resource "aws_sqs_queue" {
    defaults = {
      id  = "https://sqs.us-east-1.amazonaws.com/123456789012/mock-queue"
      url = "https://sqs.us-east-1.amazonaws.com/123456789012/mock-queue"
      arn = "arn:aws:sqs:us-east-1:123456789012:mock-queue"
    }
  }

  mock_resource "aws_kms_key" {
    defaults = {
      arn    = "arn:aws:kms:us-east-1:123456789012:key/11111111-1111-1111-1111-111111111111"
      key_id = "11111111-1111-1111-1111-111111111111"
    }
  }

  mock_resource "aws_iam_policy" {
    defaults = {
      arn = "arn:aws:iam::123456789012:policy/mock-consumer"
    }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = {
      arn = "arn:aws:cloudwatch:us-east-1:123456789012:alarm:mock"
    }
  }
}

variables {
  application = "core"
  environment = "dev"
  name        = "orders"
}

###############################################################################
# Defaults
###############################################################################

run "dev_defaults" {
  command = apply

  variables {
    tags = {
      Environment = "overwritten"
      Team        = "payments"
    }
  }

  assert {
    condition     = aws_sqs_queue.this[0].name == "core-dev-orders"
    error_message = "Source queue name must follow {application}-{environment}-{name}."
  }

  assert {
    condition     = aws_sqs_queue.dlq[0].name == "core-dev-orders-dlq"
    error_message = "DLQ name must be the source name plus -dlq."
  }

  assert {
    condition     = aws_sqs_queue.this[0].receive_wait_time_seconds == 20
    error_message = "Long polling (20 s) must be the default."
  }

  assert {
    condition     = aws_sqs_queue.dlq[0].message_retention_seconds == 1209600
    error_message = "DLQ retention must default to the 14-day maximum."
  }

  assert {
    condition     = aws_sqs_queue.this[0].kms_master_key_id == aws_kms_key.this[0].arn && aws_sqs_queue.dlq[0].kms_master_key_id == aws_kms_key.this[0].arn
    error_message = "Both queues must use the module's KMS key."
  }

  assert {
    condition     = aws_kms_key.this[0].enable_key_rotation && aws_kms_key.this[0].deletion_window_in_days == 7
    error_message = "dev key must rotate and use a 7-day deletion window."
  }

  assert {
    condition     = aws_kms_alias.this[0].name == "alias/core-dev-orders-sqs"
    error_message = "KMS alias must follow the naming standard."
  }

  assert {
    condition     = jsondecode(aws_sqs_queue_redrive_policy.this[0].redrive_policy).maxReceiveCount == 5
    error_message = "maxReceiveCount must default to 5."
  }

  assert {
    condition     = jsondecode(aws_sqs_queue_redrive_allow_policy.this[0].redrive_allow_policy).redrivePermission == "byQueue"
    error_message = "Redrive allow policy must be byQueue."
  }

  assert {
    condition     = jsondecode(aws_sqs_queue_policy.this[0].policy).Version == "2012-10-17" && jsondecode(aws_sqs_queue_policy.dlq[0].policy).Version == "2012-10-17"
    error_message = "Queue policies must set Version 2012-10-17 or AWS can hang."
  }

  assert {
    condition     = jsondecode(aws_sqs_queue_policy.this[0].policy).Statement[0].Sid == "DenyInsecureTransport"
    error_message = "Queue policy must deny non-TLS requests."
  }

  assert {
    condition     = jsondecode(aws_kms_key.this[0].policy).Version == "2012-10-17"
    error_message = "Key policy must set Version 2012-10-17."
  }

  assert {
    condition     = length(aws_cloudwatch_metric_alarm.this) == 2 && length(aws_cloudwatch_metric_alarm.this["dlq_visible_messages"].alarm_actions) == 0
    error_message = "dev must create both alarms with no actions when no SNS topic is set."
  }

  assert {
    condition     = aws_sqs_queue.this[0].tags["Environment"] == "dev" && aws_sqs_queue.this[0].tags["Team"] == "payments" && aws_sqs_queue.this[0].tags["ManagedBy"] == "Terraform"
    error_message = "Governance tags must win over caller tags; caller tags must still be added."
  }
}

run "fifo_naming" {
  command = plan

  variables {
    queue = {
      fifo_queue                  = true
      content_based_deduplication = true
    }
  }

  assert {
    condition     = aws_sqs_queue.this[0].name == "core-dev-orders.fifo" && aws_sqs_queue.dlq[0].name == "core-dev-orders-dlq.fifo"
    error_message = "FIFO queue and DLQ names must end in .fifo."
  }

  assert {
    condition     = aws_sqs_queue.dlq[0].fifo_queue
    error_message = "A FIFO source queue needs a FIFO DLQ."
  }
}

run "create_false_creates_nothing" {
  command = apply

  variables {
    create = false
  }

  assert {
    condition     = length(aws_sqs_queue.this) == 0 && length(aws_sqs_queue.dlq) == 0 && length(aws_kms_key.this) == 0 && length(aws_cloudwatch_metric_alarm.this) == 0
    error_message = "create = false must create nothing."
  }

  assert {
    condition     = output.arn == null && output.kms_key_arn == null && length(output.alarm_arns) == 0
    error_message = "Outputs must be null or empty when create = false."
  }
}

###############################################################################
# Environment validation and prod preconditions
###############################################################################

run "rejects_unknown_environment" {
  command = plan

  variables {
    environment = "qa"
  }

  expect_failures = [var.environment]
}

run "rejects_uppercase_environment" {
  command = plan

  variables {
    environment = "PROD"
  }

  expect_failures = [var.environment]
}

run "prod_requires_sns_topic" {
  command = plan

  variables {
    environment = "prod"
  }

  expect_failures = [aws_sqs_queue.this]
}

run "prod_requires_dlq" {
  command = plan

  variables {
    environment = "prod"
    alarms      = { sns_topic_arn = "arn:aws:sns:us-east-1:123456789012:alerts" }
    dlq         = { create = false }
  }

  expect_failures = [aws_sqs_queue.this]
}

run "prod_requires_max_dlq_retention" {
  command = plan

  variables {
    environment = "prod"
    alarms      = { sns_topic_arn = "arn:aws:sns:us-east-1:123456789012:alerts" }
    backup      = { dlq_message_retention_seconds = 604800 }
  }

  expect_failures = [aws_sqs_queue.this]
}

run "prod_defaults" {
  command = apply

  variables {
    environment = "prod"
    alarms      = { sns_topic_arn = "arn:aws:sns:us-east-1:123456789012:alerts" }
  }

  assert {
    condition     = aws_kms_key.this[0].deletion_window_in_days == 30
    error_message = "prod key must use a 30-day deletion window."
  }

  assert {
    condition     = contains(aws_cloudwatch_metric_alarm.this["queue_oldest_message_age"].alarm_actions, "arn:aws:sns:us-east-1:123456789012:alerts")
    error_message = "prod alarms must notify the SNS topic."
  }
}

###############################################################################
# DLQ and backup
###############################################################################

run "dlq_retention_must_cover_source_retention" {
  command = plan

  variables {
    queue  = { message_retention_seconds = 1209600 }
    backup = { dlq_message_retention_seconds = 604800 }
  }

  expect_failures = [aws_sqs_queue.dlq]
}

run "dev_without_dlq" {
  command = apply

  variables {
    dlq = { create = false }
  }

  assert {
    condition     = length(aws_sqs_queue.dlq) == 0 && length(aws_sqs_queue_redrive_policy.this) == 0 && length(aws_sqs_queue_redrive_allow_policy.this) == 0
    error_message = "dlq.create = false must skip the DLQ and both redrive resources."
  }

  assert {
    condition     = length(aws_cloudwatch_metric_alarm.this) == 1 && contains(keys(aws_cloudwatch_metric_alarm.this), "queue_oldest_message_age")
    error_message = "The DLQ alarm must not exist without a DLQ."
  }
}

run "rejects_low_max_receive_count" {
  command = plan

  variables {
    dlq = { max_receive_count = 1 }
  }

  expect_failures = [var.dlq]
}

###############################################################################
# Alarms
###############################################################################

run "alarm_disable_and_override" {
  command = apply

  variables {
    alarms = {
      disabled   = ["dlq_visible_messages"]
      thresholds = { queue_oldest_message_age = 300 }
    }
  }

  assert {
    condition     = length(aws_cloudwatch_metric_alarm.this) == 1 && aws_cloudwatch_metric_alarm.this["queue_oldest_message_age"].threshold == 300
    error_message = "A disabled key must be skipped and a threshold override applied."
  }
}

run "rejects_unknown_alarm_key" {
  command = plan

  variables {
    alarms = { thresholds = { not_an_alarm = 1 } }
  }

  expect_failures = [var.alarms]
}

###############################################################################
# KMS
###############################################################################

run "kms_existing_requires_key_arn" {
  command = plan

  variables {
    kms = { mode = "existing" }
  }

  expect_failures = [var.kms]
}

run "kms_rejects_unknown_mode" {
  command = plan

  variables {
    kms = { mode = "shared" }
  }

  expect_failures = [var.kms]
}

run "kms_existing_key" {
  command = apply

  variables {
    kms = {
      mode    = "existing"
      key_arn = "arn:aws:kms:us-east-1:123456789012:key/22222222-2222-2222-2222-222222222222"
    }
    event_sources = {
      worker = { role_arn = "arn:aws:iam::123456789012:role/orders-worker" }
    }
  }

  override_data {
    target = data.aws_kms_key.existing[0]
    values = {
      arn         = "arn:aws:kms:us-east-1:123456789012:key/22222222-2222-2222-2222-222222222222"
      enabled     = true
      key_manager = "CUSTOMER"
      key_usage   = "ENCRYPT_DECRYPT"
      key_spec    = "SYMMETRIC_DEFAULT"
    }
  }

  assert {
    condition     = length(aws_kms_key.this) == 0 && length(aws_kms_alias.this) == 0
    error_message = "existing mode must not create a key."
  }

  assert {
    condition     = aws_sqs_queue.this[0].kms_master_key_id == "arn:aws:kms:us-east-1:123456789012:key/22222222-2222-2222-2222-222222222222"
    error_message = "existing mode must encrypt with kms.key_arn."
  }

  assert {
    condition     = jsondecode(aws_iam_policy.consumer["worker"].policy).Statement[1].Resource == "arn:aws:kms:us-east-1:123456789012:key/22222222-2222-2222-2222-222222222222"
    error_message = "Consumer kms:Decrypt must be scoped to the existing key."
  }
}

run "kms_existing_disabled_key_fails" {
  command = plan

  variables {
    kms = {
      mode    = "existing"
      key_arn = "arn:aws:kms:us-east-1:123456789012:key/22222222-2222-2222-2222-222222222222"
    }
  }

  override_data {
    target = data.aws_kms_key.existing[0]
    values = {
      arn         = "arn:aws:kms:us-east-1:123456789012:key/22222222-2222-2222-2222-222222222222"
      enabled     = false
      key_manager = "CUSTOMER"
      key_usage   = "ENCRYPT_DECRYPT"
      key_spec    = "SYMMETRIC_DEFAULT"
    }
  }

  expect_failures = [data.aws_kms_key.existing]
}

###############################################################################
# Contracts
###############################################################################

run "producer_and_consumer_contracts" {
  command = apply

  variables {
    producers = {
      order_events = { type = "sns", arn = "arn:aws:sns:us-east-1:123456789012:order-events" }
      nightly      = { type = "eventbridge", arn = "arn:aws:events:us-east-1:123456789012:rule/nightly" }
      api          = { type = "iam_role", arn = "arn:aws:iam::123456789012:role/orders-api" }
    }
    event_sources = {
      worker = { role_arn = "arn:aws:iam::123456789012:role/service/orders-worker" }
    }
  }

  assert {
    condition     = aws_iam_role_policy_attachment.consumer["worker"].role == "orders-worker"
    error_message = "The attachment must use the role name parsed from the ARN, including a path."
  }

  assert {
    condition = toset(jsondecode(aws_iam_policy.consumer["worker"].policy).Statement[0].Action) == toset([
      "sqs:ChangeMessageVisibility", "sqs:DeleteMessage", "sqs:GetQueueAttributes", "sqs:ReceiveMessage",
    ])
    error_message = "Consumer policy must grant exactly the four consumer SQS actions."
  }

  assert {
    condition     = jsondecode(aws_iam_policy.consumer["worker"].policy).Statement[1].Action == "kms:Decrypt"
    error_message = "Consumer policy must grant kms:Decrypt only."
  }

  assert {
    condition     = length([for s in jsondecode(aws_sqs_queue_policy.this[0].policy).Statement : s if s.Sid == "AllowSnsSendMessage" && s.Action == "sqs:SendMessage"]) == 1
    error_message = "SNS producer must get sqs:SendMessage only."
  }

  assert {
    condition     = length([for s in jsondecode(aws_sqs_queue_policy.this[0].policy).Statement : s if s.Sid == "AllowEventBridgeSendMessage"]) == 1
    error_message = "EventBridge producer statement is missing."
  }

  assert {
    condition = length([
      for s in jsondecode(aws_kms_key.this[0].policy).Statement : s
      if s.Sid == "ConsumersDecryptViaSqs" && s.Action == "kms:Decrypt" && try(s.Condition.StringEquals["kms:ViaService"], "") == "sqs.us-east-1.amazonaws.com"
    ]) == 1
    error_message = "Key policy must give consumers kms:Decrypt via SQS only."
  }

  assert {
    condition     = length([for s in jsondecode(aws_kms_key.this[0].policy).Statement : s if s.Sid == "AllowSnsToSendToSqs"]) == 1
    error_message = "Key policy must let SNS use the key when SNS is a producer."
  }
}

run "consumer_without_attachment" {
  command = apply

  variables {
    event_sources = {
      remote = { role_arn = "arn:aws:iam::210987654321:role/remote-worker", attach_policy = false }
    }
  }

  assert {
    condition     = length(aws_iam_role_policy_attachment.consumer) == 0 && length(output.consumer_policy_arns) == 1
    error_message = "attach_policy = false must create the policy but not attach it."
  }
}

run "rejects_unknown_producer_type" {
  command = plan

  variables {
    producers = {
      bucket = { type = "s3", arn = "arn:aws:s3:::bucket" }
    }
  }

  expect_failures = [var.producers]
}

run "rejects_fifo_setting_on_standard_queue" {
  command = plan

  variables {
    queue = { content_based_deduplication = true }
  }

  expect_failures = [var.queue]
}
