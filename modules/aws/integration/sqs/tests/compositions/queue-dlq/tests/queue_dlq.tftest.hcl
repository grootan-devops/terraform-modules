# Composition test (V3), mock provider only: security/kms feeds integration/dlq and
# integration/sqs; the DLQ allows the source queue and the source queue redrives into the DLQ.
# Every run uses command = apply, so module outputs and alarm keys are known when asserted.

mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = {
      account_id = "111122223333"
    }
  }

  mock_data "aws_partition" {
    defaults = {
      partition = "aws"
    }
  }

  mock_resource "aws_kms_key" {
    defaults = {
      arn    = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
      key_id = "1234abcd-12ab-34cd-86ef-1234567890ab"
    }
  }

  mock_resource "aws_kms_alias" {
    defaults = {
      arn = "arn:aws:kms:us-east-1:111122223333:alias/shop-dev-orders"
    }
  }

  # The inline key check in both queue modules reads the composed key.
  mock_data "aws_kms_key" {
    defaults = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  mock_data "aws_iam_policy_document" {
    defaults = {
      json = "{\"Version\":\"2012-10-17\",\"Statement\":[]}"
    }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = {
      arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:shop-dev-orders"
    }
  }
}

# Two queues of the same type need distinct ARNs, in the same account and Region, so the redrive
# and redrive-allow preconditions see a real pair.
override_resource {
  target = module.sqs.aws_sqs_queue.this
  values = {
    arn = "arn:aws:sqs:us-east-1:111122223333:shop-dev-orders"
    id  = "https://sqs.us-east-1.amazonaws.com/111122223333/shop-dev-orders"
    url = "https://sqs.us-east-1.amazonaws.com/111122223333/shop-dev-orders"
  }
}

override_resource {
  target = module.dlq.aws_sqs_queue.this
  values = {
    arn = "arn:aws:sqs:us-east-1:111122223333:shop-dev-orders-dlq"
    id  = "https://sqs.us-east-1.amazonaws.com/111122223333/shop-dev-orders-dlq"
    url = "https://sqs.us-east-1.amazonaws.com/111122223333/shop-dev-orders-dlq"
  }
}

run "shared_key" {
  command = apply

  assert {
    condition     = output.queue_kms_key_arn == output.kms_key_arn
    error_message = "The source queue must be encrypted with the composed key."
  }

  assert {
    condition     = output.dlq_kms_key_arn == output.kms_key_arn
    error_message = "The dead-letter queue must be encrypted with the composed key."
  }

  assert {
    condition     = output.queue_kms_key_arn == output.dlq_kms_key_arn
    error_message = "The source queue and its dead-letter queue must share one key."
  }

  assert {
    condition     = output.queue_alarm_arns == {} && output.dlq_alarm_arns == {}
    error_message = "Alarms are off by default in both modules."
  }
}

run "alarm_keys_disjoint" {
  command = apply

  variables {
    alarms = {
      create        = true
      sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:shop-dev-alerts"
    }
  }

  assert {
    condition     = length(setintersection(keys(output.queue_alarm_arns), keys(output.dlq_alarm_arns))) == 0
    error_message = "No alarm key may be created by both the sqs and the dlq module."
  }

  assert {
    condition     = toset(concat(keys(output.queue_alarm_arns), keys(output.dlq_alarm_arns))) == toset(["queue_oldest_message_age", "dlq_visible_messages", "dlq_oldest_message_age"])
    error_message = "Together the two modules must create exactly queue_oldest_message_age, dlq_visible_messages and dlq_oldest_message_age."
  }

  assert {
    condition     = keys(output.queue_alarm_arns) == ["queue_oldest_message_age"]
    error_message = "The sqs module must own only the source-queue age alarm."
  }
}

# A test assertion cannot read a resource inside a child module, so the two runs below apply each
# queue module on its own with the ARNs the composition produced, and assert the redrive policy and
# the redrive allow policy those modules render for them.
run "redrive_points_at_dlq" {
  command = apply

  module {
    source = "../../.."
  }

  override_resource {
    target = aws_sqs_queue.this
    values = {
      arn = "arn:aws:sqs:us-east-1:111122223333:shop-dev-orders"
      id  = "https://sqs.us-east-1.amazonaws.com/111122223333/shop-dev-orders"
      url = "https://sqs.us-east-1.amazonaws.com/111122223333/shop-dev-orders"
    }
  }

  variables {
    application           = "shop"
    environment           = "dev"
    name                  = "orders"
    kms_key_arn           = run.shared_key.kms_key_arn
    dead_letter_queue_arn = run.shared_key.dlq_arn
  }

  assert {
    condition     = jsondecode(aws_sqs_queue_redrive_policy.this.redrive_policy) == { deadLetterTargetArn = "arn:aws:sqs:us-east-1:111122223333:shop-dev-orders-dlq", maxReceiveCount = 5 }
    error_message = "The source queue's redrive policy must point at the composed dead-letter queue."
  }
}

run "allow_policy_lists_queue" {
  command = apply

  module {
    source = "../../../../dlq"
  }

  override_resource {
    target = aws_sqs_queue.this
    values = {
      arn = "arn:aws:sqs:us-east-1:111122223333:shop-dev-orders-dlq"
      id  = "https://sqs.us-east-1.amazonaws.com/111122223333/shop-dev-orders-dlq"
      url = "https://sqs.us-east-1.amazonaws.com/111122223333/shop-dev-orders-dlq"
    }
  }

  variables {
    application       = "shop"
    environment       = "dev"
    name              = "orders"
    kms_key_arn       = run.shared_key.kms_key_arn
    source_queue_arns = [run.shared_key.queue_arn]
  }

  assert {
    condition     = jsondecode(aws_sqs_queue_redrive_allow_policy.this.redrive_allow_policy) == { redrivePermission = "byQueue", sourceQueueArns = ["arn:aws:sqs:us-east-1:111122223333:shop-dev-orders"] }
    error_message = "The dead-letter queue's redrive allow policy must list the composed source queue."
  }
}
