# Sandbox integration test. It creates real resources: run it only in a sandbox account with
#   terraform test -test-directory=tests/sandbox \
#     -var kms_key_arn=<key arn> -var dead_letter_queue_arn=<standard dlq arn> \
#     -var sandbox_role_arn=<role arn> -var sandbox_topic_arn=<sns topic arn> \
#     -var kp1_source_arn=<aws:SourceArn value in the key's KP1 statement>
# The key (security/kms), the standard dead-letter queue (integration/dlq), the role and the SNS
# topic must already exist in the same account and Region. A plain `terraform test` never reads
# this directory.
#
# KP1 form under test (README, caller key policy statements). AWS SQS key management says to set
# aws:SourceArn to the ARN of the resource being encrypted, so the key's KP1 statement for
# sns.amazonaws.com names this queue's ARN, not the topic's:
#   {
#     "Effect": "Allow",
#     "Principal": { "Service": "sns.amazonaws.com" },
#     "Action": ["kms:GenerateDataKey", "kms:Decrypt"],
#     "Resource": "*",
#     "Condition": {
#       "StringEquals": { "aws:SourceAccount": "111122223333" },
#       "ArnEquals": { "aws:SourceArn": "arn:aws:sqs:<region>:111122223333:sbx-dev-sqs-it" }
#     }
#   }
# The run "kp1_queue_arn" checks that kp1_source_arn is this queue's ARN. Then, by hand: publish
# one message to the topic and confirm it arrives in the queue. If it does not arrive, record the
# NumberOfNotificationsFailed metric and retry with aws:SourceAccount only.
#
# Also checked by hand in the sandbox: a non-TLS request being denied, a redrive into the
# dead-letter queue, replacing a queue with the same name, and roles in another account.

variable "sandbox_role_arn" {
  description = "Existing IAM role in the sandbox account, used as both a producer and a consumer."
  type        = string
}

variable "sandbox_topic_arn" {
  description = "Existing SNS topic in the sandbox account and Region, used as an sns producer."
  type        = string
}

variable "kp1_source_arn" {
  description = "The aws:SourceArn value the sandbox key's KP1 statement for sns.amazonaws.com uses. It must be this queue's ARN."
  type        = string
}

variables {
  application = "sbx"
  environment = "dev"
  name        = "sqs-it"
}

run "standard_queue" {
  command = apply

  variables {
    producers = {
      api = var.sandbox_role_arn
    }
    event_sources = {
      worker = var.sandbox_role_arn
    }
  }

  assert {
    condition     = aws_sqs_queue.this.kms_master_key_id == data.aws_kms_key.this.arn
    error_message = "The queue must be encrypted with the caller's key."
  }

  assert {
    condition     = jsondecode(aws_sqs_queue_policy.this.policy).Version == "2012-10-17"
    error_message = "The stored queue policy must keep Version 2012-10-17."
  }

  assert {
    condition     = contains([for statement in jsondecode(aws_sqs_queue_policy.this.policy).Statement : statement.Sid], "DenyInsecureTransport")
    error_message = "The TLS-only deny must be in the stored queue policy."
  }

  assert {
    condition     = contains([for statement in jsondecode(aws_sqs_queue_policy.this.policy).Statement : statement.Sid], "ConsumerRoles")
    error_message = "The ConsumerRoles statement must be in the stored queue policy."
  }

  assert {
    condition     = jsondecode(aws_sqs_queue_redrive_policy.this.redrive_policy).deadLetterTargetArn == var.dead_letter_queue_arn
    error_message = "The stored redrive policy must point at the dead-letter queue."
  }

  assert {
    condition     = jsondecode(aws_sqs_queue_redrive_policy.this.redrive_policy).maxReceiveCount == 5
    error_message = "The stored maxReceiveCount must be 5."
  }

  assert {
    condition     = aws_sqs_queue.this.max_message_size == 1048576
    error_message = "AWS must accept and store the 1 MiB default max_message_size."
  }
}

run "kp1_queue_arn" {
  command = apply

  variables {
    producers = {
      topic = var.sandbox_topic_arn
    }
  }

  assert {
    condition     = aws_sqs_queue.this.arn == var.kp1_source_arn
    error_message = "KP1 aws:SourceArn must be the queue ARN (the resource being encrypted), not the producer ARN."
  }

  assert {
    condition = anytrue([
      for statement in jsondecode(aws_sqs_queue_policy.this.policy).Statement :
      statement.Sid == "Producertopic" && statement.Condition.ArnEquals["aws:SourceArn"] == var.sandbox_topic_arn
    ])
    error_message = "The queue policy must scope the SNS producer to the topic ARN; the key policy scopes it to the queue ARN."
  }
}
