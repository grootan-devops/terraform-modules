# Sandbox integration test. It applies real resources, so it runs only in a
# sandbox account, on a schedule or label:
#
#   TF_VAR_kms_key_arn=<sandbox key arn> \
#   TF_VAR_sandbox_region=<region> \
#   TF_VAR_sandbox_account_id=<account id> \
#   TF_VAR_sandbox_topic_arn=<standard SNS topic arn> \
#   TF_VAR_sandbox_rule_arn=<EventBridge rule arn> \
#   TF_VAR_sandbox_lambda_role_arn=<Lambda execution role arn> \
#   terraform test -test-directory=tests/sandbox
#
# The key must be a customer managed symmetric key in the sandbox account and
# Region, created with security/kms. Its policy must carry the statements in
# the module README:
#   KP1 for sns.amazonaws.com and events.amazonaws.com, kms:GenerateDataKey and
#       kms:Decrypt, aws:SourceAccount = the sandbox account and aws:SourceArn =
#       arn:aws:sqs:<region>:<account>:sbx-dev-dlqkp-dlq (this DLQ, the resource
#       being encrypted, per SQS key management).
#   KP2 for the Lambda execution role as a key user (kms:GenerateDataKey,
#       kms:Decrypt).
# The topic, rule and Lambda function exist beforehand in the same account and
# Region.
#
# Spec items and where they are checked:
#   - Redrive from a source queue with byQueue: runs standard_dlq, source_queue.
#   - SNS and EventBridge DLQ delivery with KP1: run producers_kp1 checks the
#     stored queue policy and the DLQ ARN that KP1 names. Then, by hand: point
#     a subscription of the topic (redrive policy) and a target of the rule
#     (DeadLetterConfig) at this DLQ, make delivery fail (for example an
#     endpoint that denies), and confirm each message arrives in the DLQ.
#   - Lambda execution-role path with KP2: run lambda_kp2 checks the role
#     statement. Then, by hand: set this DLQ as the function's async DLQ, invoke
#     it asynchronously with an event it fails on, and confirm the message
#     arrives after the retries. Without KP2 the send fails with a KMS error.
#   - TLS deny: run tls_deny checks the stored statement. Then, by hand: send a
#     message over HTTP (aws sqs send-message --endpoint-url
#     http://sqs.<region>.amazonaws.com ...) and confirm AccessDenied; the same
#     call over HTTPS succeeds.
#   - Same-name recreate: runs recreate_first, recreate_same_name and
#     recreate_policies_present. AWS waits about 60 seconds before a deleted
#     queue name can be reused; the provider retries QueueDeletedRecently.

provider "aws" {
  region = var.sandbox_region
}

variables {
  application = "sbx"
  environment = "dev"
  name        = "dlqtest"
}

run "standard_dlq" {
  command = apply

  variables {
    source_queue_arns = ["arn:aws:sqs:${var.sandbox_region}:${var.sandbox_account_id}:sbx-dev-dlqtest"]
  }

  assert {
    condition     = aws_sqs_queue.this.name == "sbx-dev-dlqtest-dlq"
    error_message = "The DLQ name must be <application>-<environment>-<name>-dlq."
  }

  assert {
    condition     = aws_sqs_queue.this.kms_master_key_id == data.aws_kms_key.this.arn && output.kms_key_arn == data.aws_kms_key.this.arn
    error_message = "The DLQ must be encrypted with the caller's key."
  }

  assert {
    condition     = jsondecode(aws_sqs_queue_redrive_allow_policy.this.redrive_allow_policy).redrivePermission == "byQueue"
    error_message = "AWS must keep the byQueue redrive allow policy."
  }

  assert {
    condition     = contains(jsondecode(aws_sqs_queue_redrive_allow_policy.this.redrive_allow_policy).sourceQueueArns, "arn:aws:sqs:${var.sandbox_region}:${var.sandbox_account_id}:sbx-dev-dlqtest")
    error_message = "The allow policy must list the source queue."
  }

  assert {
    condition     = jsondecode(aws_sqs_queue_policy.this.policy).Version == "2012-10-17"
    error_message = "The stored queue policy must carry Version 2012-10-17."
  }

  assert {
    condition = anytrue([
      for statement in jsondecode(aws_sqs_queue_policy.this.policy).Statement :
      statement.Sid == "DenyInsecureTransport" && statement.Effect == "Deny"
    ])
    error_message = "The stored queue policy must hold the TLS-only deny."
  }
}

# The source queue from integration/sqs, attached to this DLQ with its redrive
# policy. This is the redrive path the allow policy authorizes.
run "source_queue" {
  command = apply

  module {
    source = "../sqs"
  }

  variables {
    kms_key_arn           = var.kms_key_arn
    dead_letter_queue_arn = run.standard_dlq.arn
  }

  assert {
    condition     = output.arn == "arn:aws:sqs:${var.sandbox_region}:${var.sandbox_account_id}:sbx-dev-dlqtest"
    error_message = "The source queue ARN must be the one listed in the DLQ allow policy."
  }
}

run "fifo_dlq" {
  command = apply

  variables {
    name              = "dlqfifo"
    queue             = { fifo = true }
    source_queue_arns = ["arn:aws:sqs:${var.sandbox_region}:${var.sandbox_account_id}:sbx-dev-dlqfifo.fifo"]
  }

  assert {
    condition     = aws_sqs_queue.this.name == "sbx-dev-dlqfifo-dlq.fifo" && aws_sqs_queue.this.fifo_queue
    error_message = "A FIFO DLQ must be named <rendered>-dlq.fifo."
  }
}

run "alarms" {
  command = apply

  variables {
    name              = "dlqfifo"
    queue             = { fifo = true }
    source_queue_arns = ["arn:aws:sqs:${var.sandbox_region}:${var.sandbox_account_id}:sbx-dev-dlqfifo.fifo"]
    alarms = {
      create = true
    }
  }

  assert {
    condition     = toset(keys(output.alarm_arns)) == toset(["dlq_visible_messages", "dlq_oldest_message_age"])
    error_message = "Both DLQ alarms must be created."
  }
}

run "producers_kp1" {
  command   = apply
  state_key = "kp"

  variables {
    name              = "dlqkp"
    source_queue_arns = ["arn:aws:sqs:${var.sandbox_region}:${var.sandbox_account_id}:sbx-dev-dlqkp"]
    producers = {
      Topic = var.sandbox_topic_arn
      Rule  = var.sandbox_rule_arn
    }
  }

  assert {
    condition     = aws_sqs_queue.this.arn == "arn:aws:sqs:${var.sandbox_region}:${var.sandbox_account_id}:sbx-dev-dlqkp-dlq"
    error_message = "The DLQ ARN must be the aws:SourceArn the key's KP1 statement names."
  }

  assert {
    condition = alltrue([
      for sid, arn in { ProducerTopic = var.sandbox_topic_arn, ProducerRule = var.sandbox_rule_arn } : anytrue([
        for statement in jsondecode(aws_sqs_queue_policy.this.policy).Statement :
        statement.Sid == sid && statement.Condition.ArnEquals["aws:SourceArn"] == arn && statement.Condition.StringEquals["aws:SourceAccount"] == var.sandbox_account_id
      ])
    ])
    error_message = "The stored queue policy must allow the topic and the rule, each scoped by aws:SourceArn and aws:SourceAccount."
  }
}

run "lambda_kp2" {
  command   = apply
  state_key = "kp"

  variables {
    name              = "dlqkp"
    source_queue_arns = ["arn:aws:sqs:${var.sandbox_region}:${var.sandbox_account_id}:sbx-dev-dlqkp"]
    producers = {
      Function = var.sandbox_lambda_role_arn
    }
  }

  assert {
    condition = anytrue([
      for statement in jsondecode(aws_sqs_queue_policy.this.policy).Statement :
      statement.Sid == "ProducerFunction" && statement.Principal.AWS == var.sandbox_lambda_role_arn && statement.Action == "sqs:SendMessage"
    ])
    error_message = "The stored queue policy must let the Lambda execution role send, and only send."
  }
}

run "tls_deny" {
  command   = apply
  state_key = "kp"

  variables {
    name              = "dlqkp"
    source_queue_arns = ["arn:aws:sqs:${var.sandbox_region}:${var.sandbox_account_id}:sbx-dev-dlqkp"]
  }

  assert {
    condition = anytrue([
      for statement in jsondecode(aws_sqs_queue_policy.this.policy).Statement :
      statement.Sid == "DenyInsecureTransport" && statement.Effect == "Deny" && statement.Principal == "*" && statement.Action == "sqs:*" && statement.Condition.Bool["aws:SecureTransport"] == "false"
    ])
    error_message = "AWS must store the TLS-only deny as written: Deny, *, sqs:*, aws:SecureTransport false."
  }
}

run "recreate_first" {
  command   = apply
  state_key = "recreate"

  variables {
    name              = "dlqre"
    source_queue_arns = ["arn:aws:sqs:${var.sandbox_region}:${var.sandbox_account_id}:sbx-dev-dlqre"]
  }
}

# Replace the queue under the same name. The policy and allow-policy resources must be planned
# for replacement too, because queue_url is unknown while the queue is replaced.
run "recreate_same_name" {
  command   = apply
  state_key = "recreate"

  plan_options {
    replace = [aws_sqs_queue.this]
  }

  variables {
    name              = "dlqre"
    source_queue_arns = ["arn:aws:sqs:${var.sandbox_region}:${var.sandbox_account_id}:sbx-dev-dlqre"]
  }

  assert {
    condition     = aws_sqs_queue.this.arn == run.recreate_first.arn && aws_sqs_queue.this.url == run.recreate_first.url
    error_message = "A same-name recreate must keep the ARN and URL."
  }
}

# A second apply after the recreate must find both policies on the new queue (no drift).
run "recreate_policies_present" {
  command   = apply
  state_key = "recreate"

  variables {
    name              = "dlqre"
    source_queue_arns = ["arn:aws:sqs:${var.sandbox_region}:${var.sandbox_account_id}:sbx-dev-dlqre"]
  }

  assert {
    condition     = jsondecode(aws_sqs_queue_redrive_allow_policy.this.redrive_allow_policy).redrivePermission == "byQueue"
    error_message = "The recreated DLQ must keep its byQueue allow policy."
  }

  assert {
    condition     = contains([for statement in jsondecode(aws_sqs_queue_policy.this.policy).Statement : statement.Sid], "DenyInsecureTransport")
    error_message = "The recreated DLQ must keep its TLS-only deny."
  }
}
