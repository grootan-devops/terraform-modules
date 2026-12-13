# Unit tests. mock_provider "aws" makes no AWS calls. Runs that assert on computed
# values or JSON policy content use command = apply, which is safe with a mock.
# Tests cannot read resources inside child modules, so the KMS grants and alarms are
# checked through local.kms_grants, local.alarms and module outputs, and the key policy
# through a run of the security/kms module itself.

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
    condition     = aws_sqs_queue.this.name == "core-dev-orders"
    error_message = "Source queue name must follow {application}-{environment}-{name}."
  }

  assert {
    condition     = aws_sqs_queue.dlq.name == "core-dev-orders-dlq"
    error_message = "DLQ name must be the source name plus -dlq."
  }

  assert {
    condition     = aws_sqs_queue.this.receive_wait_time_seconds == 20
    error_message = "Long polling (20 s) must be the default."
  }

  assert {
    condition     = aws_sqs_queue.dlq.message_retention_seconds == 604800
    error_message = "DLQ retention must default to 7 days and be configurable."
  }

  assert {
    condition     = aws_sqs_queue.this.kms_master_key_id == module.kms[0].key_arn && aws_sqs_queue.dlq.kms_master_key_id == module.kms[0].key_arn
    error_message = "Both queues must use the module's KMS key."
  }

  assert {
    condition     = var.kms.deletion_window_in_days == 30
    error_message = "The KMS deletion window must default to 30 days."
  }

  assert {
    condition     = jsondecode(aws_sqs_queue_redrive_policy.this.redrive_policy).maxReceiveCount == 5
    error_message = "maxReceiveCount must default to 5."
  }

  assert {
    condition     = jsondecode(aws_sqs_queue_redrive_allow_policy.this.redrive_allow_policy).redrivePermission == "byQueue"
    error_message = "Redrive allow policy must be byQueue."
  }

  assert {
    condition     = jsondecode(aws_sqs_queue_policy.this.policy).Version == "2012-10-17" && jsondecode(aws_sqs_queue_policy.dlq.policy).Version == "2012-10-17"
    error_message = "Queue policies must set Version 2012-10-17 or AWS can hang."
  }

  assert {
    condition     = jsondecode(aws_sqs_queue_policy.this.policy).Statement[0].Sid == "DenyInsecureTransport" && jsondecode(aws_sqs_queue_policy.dlq.policy).Statement[0].Sid == "DenyInsecureTransport"
    error_message = "Both queue policies must deny non-TLS requests."
  }

  assert {
    condition     = length(module.alarms.alarm_arns) == 0
    error_message = "Alarms are off by default."
  }

  assert {
    condition     = aws_sqs_queue.this.tags["Environment"] == "dev" && aws_sqs_queue.this.tags["Team"] == "payments" && aws_sqs_queue.this.tags["ManagedBy"] == "Terraform"
    error_message = "Governance tags must win over caller tags; caller tags must still be added."
  }
}

run "fifo_settings_on_dlq" {
  command = plan

  variables {
    queue = {
      fifo_queue                  = true
      content_based_deduplication = true
    }
  }

  assert {
    condition     = aws_sqs_queue.this.name == "core-dev-orders" && aws_sqs_queue.dlq.name == "core-dev-orders-dlq"
    error_message = "Queue and DLQ names carry no FIFO suffix; the name is {application}-{environment}-{name}."
  }

  assert {
    condition     = aws_sqs_queue.dlq.fifo_queue
    error_message = "A FIFO source queue needs a FIFO DLQ."
  }
}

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

###############################################################################
# DLQ retention
###############################################################################

run "dlq_retention_must_cover_source_retention" {
  command = plan

  variables {
    queue = {
      message_retention_seconds = 1209600
    }
    dlq = {
      message_retention_seconds = 604800
    }
  }

  expect_failures = [aws_sqs_queue.dlq]
}

run "rejects_low_max_receive_count" {
  command = plan

  variables {
    dlq = {
      max_receive_count = 1
    }
  }

  expect_failures = [var.dlq]
}

###############################################################################
# Alarms
###############################################################################

run "alarms_disable_one" {
  command = apply

  variables {
    alarms = {
      create   = true
      disabled = ["dlq_visible_messages"]
    }
  }

  assert {
    condition     = length(module.alarms.alarm_arns) == 1 && contains(keys(module.alarms.alarm_arns), "queue_oldest_message_age")
    error_message = "disabled must skip only the listed alarm."
  }
}

run "alarm_threshold_override" {
  command = apply

  variables {
    alarms = {
      create = true
      thresholds = {
        queue_oldest_message_age = 300
      }
    }
  }

  assert {
    condition     = length(module.alarms.alarm_arns) == 2 && local.alarm_thresholds["queue_oldest_message_age"] == 300
    error_message = "Both alarms must exist and the threshold override must apply."
  }
}

run "rejects_unknown_alarm_key" {
  command = plan

  variables {
    alarms = {
      thresholds = {
        not_an_alarm = 1
      }
    }
  }

  expect_failures = [var.alarms]
}

###############################################################################
# KMS
###############################################################################

run "kms_create_false_uses_sqs_owned_encryption" {
  command = plan

  variables {
    kms = {
      create = false
    }
  }

  assert {
    condition     = aws_sqs_queue.this.sqs_managed_sse_enabled == true && aws_sqs_queue.this.kms_master_key_id == null && aws_sqs_queue.dlq.sqs_managed_sse_enabled == true
    error_message = "kms.create = false must use SQS-owned encryption on both queues."
  }
}

run "kms_create_false_rejects_key_id" {
  command = plan

  variables {
    kms = {
      create = false
      key_id = "arn:aws:kms:us-east-1:123456789012:key/22222222-2222-4222-a222-222222222222"
    }
  }

  expect_failures = [var.kms]
}

run "kms_existing_key_id" {
  command = apply

  variables {
    kms = {
      key_id = "arn:aws:kms:us-east-1:123456789012:key/22222222-2222-4222-a222-222222222222"
    }
    event_sources = {
      worker = "arn:aws:iam::123456789012:role/orders-worker"
    }
  }

  override_data {
    target = data.aws_kms_key.existing[0]
    values = {
      arn         = "arn:aws:kms:us-east-1:123456789012:key/22222222-2222-4222-a222-222222222222"
      enabled     = true
      key_manager = "CUSTOMER"
      key_usage   = "ENCRYPT_DECRYPT"
      key_spec    = "SYMMETRIC_DEFAULT"
    }
  }

  assert {
    condition     = length(module.kms) == 0
    error_message = "An existing key must not create a key."
  }

  assert {
    condition     = aws_sqs_queue.this.kms_master_key_id == "arn:aws:kms:us-east-1:123456789012:key/22222222-2222-4222-a222-222222222222"
    error_message = "An existing key must encrypt the queues with kms.key_id."
  }

  assert {
    condition     = jsondecode(aws_iam_policy.consumer["worker"].policy).Statement[1].Resource == "arn:aws:kms:us-east-1:123456789012:key/22222222-2222-4222-a222-222222222222"
    error_message = "Consumer kms:Decrypt must be scoped to the existing key."
  }
}

run "kms_existing_disabled_key_fails" {
  command = plan

  variables {
    kms = {
      key_id = "arn:aws:kms:us-east-1:123456789012:key/22222222-2222-4222-a222-222222222222"
    }
  }

  override_data {
    target = data.aws_kms_key.existing[0]
    values = {
      arn         = "arn:aws:kms:us-east-1:123456789012:key/22222222-2222-4222-a222-222222222222"
      enabled     = false
      key_manager = "CUSTOMER"
      key_usage   = "ENCRYPT_DECRYPT"
      key_spec    = "SYMMETRIC_DEFAULT"
    }
  }

  expect_failures = [data.aws_kms_key.existing]
}

run "kms_module_key_policy" {
  command = apply

  module {
    source = "../../security/kms"
  }

  variables {
    grants = [
      {
        sid                = "AllowSnsToSendToSqs"
        service_principals = ["sns.amazonaws.com"]
        actions            = ["kms:Decrypt", "kms:GenerateDataKey"]
      },
    ]
  }

  assert {
    condition     = aws_kms_key.this.enable_key_rotation && aws_kms_key.this.deletion_window_in_days == 30
    error_message = "The key must rotate and default to a 30-day deletion window."
  }

  assert {
    condition     = aws_kms_alias.this.name == "alias/core-dev-orders"
    error_message = "KMS alias must be alias/{application}-{environment}-{name}."
  }

  assert {
    condition     = jsondecode(aws_kms_key.this.policy).Version == "2012-10-17"
    error_message = "Key policy must set Version 2012-10-17."
  }

  assert {
    condition = length([
      for s in jsondecode(aws_kms_key.this.policy).Statement : s
      if s.Sid == "AllowSnsToSendToSqs" && keys(s.Principal) == ["Service"] && !contains(keys(s), "Condition")
    ]) == 1
    error_message = "A grant must become one statement with only its non-empty principal type and no Condition when none is given."
  }
}

###############################################################################
# Contracts
###############################################################################

run "producer_and_consumer_contracts" {
  command = apply

  variables {
    producers = {
      order_events = "arn:aws:sns:us-east-1:123456789012:order-events"
      nightly      = "arn:aws:events:us-east-1:123456789012:rule/nightly"
      api          = "arn:aws:iam::123456789012:role/orders-api"
    }
    event_sources = {
      worker = "arn:aws:iam::123456789012:role/service/orders-worker"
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
    condition     = length([for s in jsondecode(aws_sqs_queue_policy.this.policy).Statement : s if s.Sid == "AllowSnsSendMessage" && s.Action == "sqs:SendMessage"]) == 1
    error_message = "SNS producer must get sqs:SendMessage only."
  }

  assert {
    condition     = length([for s in jsondecode(aws_sqs_queue_policy.this.policy).Statement : s if s.Sid == "AllowEventBridgeSendMessage"]) == 1
    error_message = "EventBridge producer statement is missing."
  }

  assert {
    condition = length([
      for g in local.kms_grants : g
      if g.sid == "ConsumersDecryptViaSqs" && g.actions == ["kms:Decrypt"] && try(g.condition.StringEquals["kms:ViaService"], "") == "sqs.us-east-1.amazonaws.com"
    ]) == 1
    error_message = "Key policy grants must give consumers kms:Decrypt via SQS only."
  }

  assert {
    condition     = length([for g in local.kms_grants : g if g.sid == "AllowSnsToSendToSqs"]) == 1
    error_message = "Key policy grants must let SNS use the key when SNS is a producer."
  }
}

run "cross_account_consumer_not_attached" {
  command = apply

  variables {
    event_sources = {
      remote = "arn:aws:iam::210987654321:role/remote-worker"
    }
  }

  assert {
    condition     = length(aws_iam_role_policy_attachment.consumer) == 0 && length(output.consumer_policy_arns) == 1
    error_message = "A role in another account must get the policy output but no attachment."
  }
}

run "rejects_unknown_producer_type" {
  command = plan

  variables {
    producers = {
      stream = "arn:aws:kinesis:eu-west-1:123456789012:stream/orders"
    }
  }

  expect_failures = [var.producers]
}

run "rejects_fifo_setting_on_standard_queue" {
  command = plan

  variables {
    queue = {
      content_based_deduplication = true
    }
  }

  expect_failures = [var.queue]
}
