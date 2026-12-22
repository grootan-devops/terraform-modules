# Sandbox integration test. Written, not run by the unit gate. It applies real resources.
#
# Run in a sandbox account only:
#   terraform test -test-directory=tests/sandbox \
#     -var 'sandbox_kms_key_arn=<customer managed symmetric key ARN>' \
#     -var 'sandbox_queue_arn=<standard queue ARN>' \
#     -var 'sandbox_dlq_arn=<standard DLQ ARN>' \
#     -var 'sandbox_fifo_queue_arn=<FIFO queue ARN>' \
#     -var 'sandbox_fifo_dlq_arn=<FIFO DLQ ARN>' \
#     -var 'sandbox_lambda_arn=<Lambda function ARN>' \
#     -var 'sandbox_trail_name=<CloudTrail trail name in the same account and Region>'
#
# The queues, DLQs, function and key are created beforehand (security/kms, integration/sqs,
# integration/dlq, compute/lambda) with the grants listed in the module README: queue and DLQ
# policies for sns.amazonaws.com from these topics, the Lambda permission, and key policy
# statements K1 to K6.
#
# Facts this file checks, from the spec's open questions:
#   OQ-6  KmsMasterKeyId given as a key ARN is stored and read back unchanged (no perpetual diff).
#   OQ-11 The generated topic policy (no owner statement) applies, and the owner account still
#         manages the topic through its identity policies.
#   OQ-5  Delivery to an encrypted queue works with the K1 statement (encryption context plus
#         aws:SourceAccount): confirm messages arrive after a manual publish.
#   OQ-8  A FIFO topic accepts a FIFO DLQ on a FIFO queue subscription.
#   Risk 5: an archive policy blocks deletion; clearing it before destroy lets teardown succeed.
#   Publisher access: the module replaces the default topic policy, so its owner statement is
#         gone. Run service_publishers checks that AWS stores the CloudTrail and Config statements
#         from policy_statements and no default statement. Then, by hand: point a trail
#         (sandbox_trail_name) and the Config delivery channel at the topic and confirm both
#         deliver; remove ConfigPublish and CloudTrailPublish, re-apply, and record the CloudTrail
#         InsufficientSnsTopicPolicyException and whether Config still delivers through its role.
#
# Checked by hand in the same sandbox, because the module rejects the input at plan time or
# Terraform cannot observe the result:
#   OQ-2  Subscribe a FIFO queue to a standard topic with the CLI; record the API error.
#   OQ-4  Backup notifications reach a topic whose Backup statement has no condition.
#   OQ-7  SetTopicAttributes TracingConfig=Active on a FIFO topic; record the API error.
#   OQ-14 Read the TopicName dimension of a FIFO topic's metrics (with or without .fifo) and
#         publish to a topic subscribed by a qualified Lambda ARN.

variables {
  application = "sbx"
  environment = "dev"
  name        = "sns-it"
  kms_key_arn = var.sandbox_kms_key_arn
}

run "standard_topic" {
  command = apply

  variables {
    subscriptions = {
      queue = {
        endpoint_arn          = var.sandbox_queue_arn
        dead_letter_queue_arn = var.sandbox_dlq_arn
        raw_message_delivery  = true
      }
      handler = {
        endpoint_arn = var.sandbox_lambda_arn
      }
    }
    publishers = {
      alarms = "arn:aws:cloudwatch:${split(":", var.sandbox_queue_arn)[3]}:${split(":", var.sandbox_queue_arn)[4]}:alarm:*"
    }
  }

  assert {
    condition     = aws_sns_topic.this.kms_master_key_id == var.sandbox_kms_key_arn
    error_message = "OQ-6: SNS did not return KmsMasterKeyId unchanged."
  }

  assert {
    condition     = jsondecode(aws_sns_topic_policy.this.policy).Statement[0].Sid == "DenyInsecureTransport"
    error_message = "OQ-11: the generated topic policy was not applied as written."
  }

  assert {
    condition     = alltrue([for subscription in aws_sns_topic_subscription.this : !subscription.pending_confirmation])
    error_message = "SQS and Lambda subscriptions must be confirmed at once."
  }
}

run "fifo_topic" {
  command = apply

  state_key = "fifo"

  variables {
    name = "sns-it-fifo"
    fifo = {
      enabled                = true
      archive_retention_days = 1
    }
    subscriptions = {
      queue = {
        endpoint_arn          = var.sandbox_fifo_queue_arn
        dead_letter_queue_arn = var.sandbox_fifo_dlq_arn
      }
    }
  }

  assert {
    condition     = endswith(aws_sns_topic.this.name, ".fifo") && aws_sns_topic.this.fifo_throughput_scope == "Topic"
    error_message = "The FIFO topic was not created as configured."
  }

  assert {
    condition     = aws_sns_topic.this.beginning_archive_time != null
    error_message = "The archive policy did not start an archive."
  }
}

# Risk 5: clear the archive policy so the teardown destroy can delete the FIFO topic.
run "fifo_topic_clear_archive" {
  command = apply

  state_key = "fifo"

  variables {
    name = "sns-it-fifo"
    fifo = {
      enabled = true
    }
    subscriptions = {
      queue = {
        endpoint_arn          = var.sandbox_fifo_queue_arn
        dead_letter_queue_arn = var.sandbox_fifo_dlq_arn
      }
    }
  }

  assert {
    condition     = aws_sns_topic.this.archive_policy == null || aws_sns_topic.this.archive_policy == ""
    error_message = "The archive policy was not removed."
  }
}

run "service_publishers" {
  command = apply

  state_key = "service_publishers"

  variables {
    name = "sns-it-svc"
    policy_statements = {
      CloudTrailPublish = {
        actions            = ["SNS:Publish"]
        service_principals = ["cloudtrail.amazonaws.com"]
        conditions = [
          {
            test     = "StringEquals"
            variable = "aws:SourceArn"
            values   = ["arn:aws:cloudtrail:${split(":", var.sandbox_queue_arn)[3]}:${split(":", var.sandbox_queue_arn)[4]}:trail/${var.sandbox_trail_name}"]
          },
        ]
      }
      ConfigPublish = {
        actions            = ["SNS:Publish"]
        service_principals = ["config.amazonaws.com"]
        conditions = [
          {
            test     = "StringEquals"
            variable = "aws:SourceAccount"
            values   = [split(":", var.sandbox_queue_arn)[4]]
          },
        ]
      }
    }
  }

  assert {
    condition     = toset([for statement in jsondecode(aws_sns_topic_policy.this.policy).Statement : statement.Sid]) == toset(["DenyInsecureTransport", "CloudTrailPublish", "ConfigPublish"])
    error_message = "AWS must store exactly the module's statements: the TLS deny and the two service publishers, with no default owner statement."
  }
}
