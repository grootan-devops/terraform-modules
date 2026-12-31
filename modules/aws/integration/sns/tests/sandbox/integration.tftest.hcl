provider "aws" {
  region = "us-east-1"
}

variables {
  application = "sns-sbx"
  environment = "dev"
  name        = "main"
}

run "aws_key" {
  state_key = "aws-key"

  variables {
    name       = "plain"
    encryption = "aws_key"

    subscriptions = {
      team = { protocol = "email", endpoint = "nobody@example.com" }
    }
  }

  assert {
    condition     = endswith(output.arn, ":sns-sbx-dev-plain") && aws_sns_topic_subscription.this["team"].pending_confirmation
    error_message = "AWS must create a topic with its own key, and wait for the answer to the email."
  }
}

run "setup_kms" {
  state_key = "kms"

  module {
    source = "../../security/kms"
  }

  variables {
    deletion_window_in_days = 7

    key_policy_statements = {
      senders = {
        principals = { Service = ["cloudwatch.amazonaws.com", "s3.amazonaws.com", "sns.amazonaws.com"] }
        actions    = ["kms:Decrypt", "kms:GenerateDataKey"]
        conditions = [{ test = "ArnLike", variable = "kms:EncryptionContext:aws:sns:topicArn", values = ["arn:aws:sns:us-east-1:*:sns-sbx-*"] }]
      }

      delivery-logs = {
        principals = { Service = ["logs.us-east-1.amazonaws.com"] }
        actions    = ["kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey", "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey"]
        conditions = [{ test = "ArnLike", variable = "kms:EncryptionContext:aws:logs:arn", values = ["arn:aws:logs:us-east-1:*:*"] }]
      }
    }
  }
}

run "topic" {
  variables {
    kms_key_arn = run.setup_kms.arn
  }

  assert {
    condition     = output.ready_arn == output.arn && length(jsondecode(aws_sns_topic_policy.this.policy).Statement) == 1
    error_message = "AWS must take the policy with only the TLS statement."
  }
}

run "setup_queue" {
  state_key = "queue"

  module {
    source = "../sqs"
  }

  variables {
    kms_key_arn = run.setup_kms.arn
    producers   = { topic = run.topic.arn }
  }
}

run "every_statement_and_a_queue" {
  variables {
    kms_key_arn    = run.setup_kms.arn
    display_name   = "Sandbox"
    tracing        = "Active"
    https_delivery = { retries = 5, max_per_second = 10, content_type = "application/json" }

    publishers = {
      alarms = "arn:aws:cloudwatch:${split(":", run.setup_kms.arn)[3]}:${split(":", run.setup_kms.arn)[4]}:alarm:*"
      bucket = "arn:aws:s3:::sns-sbx-some-bucket"
      budget = "arn:aws:budgets::${split(":", run.setup_kms.arn)[4]}:*"
      rds    = "arn:aws:rds:${split(":", run.setup_kms.arn)[3]}:${split(":", run.setup_kms.arn)[4]}:db:*"
      ses    = "arn:aws:ses:${split(":", run.setup_kms.arn)[3]}:${split(":", run.setup_kms.arn)[4]}:identity/example.com"
      trail  = "arn:aws:cloudtrail:${split(":", run.setup_kms.arn)[3]}:${split(":", run.setup_kms.arn)[4]}:trail/main"
      vault  = "arn:aws:backup:${split(":", run.setup_kms.arn)[3]}:${split(":", run.setup_kms.arn)[4]}:backup-vault:main"
    }

    policy_statements = {
      EventBridge = {
        actions            = ["SNS:Publish"]
        service_principals = ["events.amazonaws.com"]
        conditions         = [{ test = "StringEquals", variable = "aws:SourceAccount", values = [split(":", run.setup_kms.arn)[4]] }]
      }

      Account = {
        actions        = ["SNS:Subscribe"]
        aws_principals = ["arn:aws:iam::${split(":", run.setup_kms.arn)[4]}:root"]
        conditions     = [{ test = "StringEquals", variable = "sns:Protocol", values = ["sqs"] }]
      }
    }

    subscriptions = {
      orders = {
        protocol              = "sqs"
        endpoint_arn          = run.setup_queue.ready_arn
        dead_letter_queue_arn = run.setup_queue.ready_arn
        raw_message_delivery  = true
        filter_policy         = "{\"order\":{\"status\":[\"paid\"]}}"
        filter_policy_scope   = "MessageBody"
      }
    }

    delivery_logs = { create = true, success_sample_rate = 100 }
  }

  assert {
    condition     = !aws_sns_topic_subscription.this["orders"].pending_confirmation && startswith(aws_sns_topic_subscription.this["orders"].arn, output.arn)
    error_message = "AWS must confirm the queue at once."
  }

  assert {
    condition     = length(jsondecode(aws_sns_topic_policy.this.policy).Statement) == 10 && startswith(aws_sns_topic.this.sqs_failure_feedback_role_arn, "arn:")
    error_message = "AWS must take every statement, and the role for the logs."
  }
}

run "everything_off_again" {
  variables {
    kms_key_arn = run.setup_kms.arn
  }

  assert {
    condition     = output.arn == run.topic.arn && length(aws_sns_topic_subscription.this) == 0 && length(module.delivery_log_groups) == 0
    error_message = "The topic must stay when the rest goes."
  }
}

run "fifo_with_archive" {
  state_key = "fifo"

  variables {
    name        = "fifo"
    kms_key_arn = run.setup_kms.arn
    fifo        = { enabled = true, content_based_deduplication = true, archive_retention_days = 1 }
  }

  assert {
    condition     = endswith(output.arn, ".fifo") && aws_sns_topic.this.beginning_archive_time != ""
    error_message = "AWS must create the FIFO topic with an archive."
  }
}

run "fifo_without_archive" {
  state_key = "fifo"

  variables {
    name        = "fifo"
    kms_key_arn = run.setup_kms.arn
    fifo        = { enabled = true, content_based_deduplication = true }
  }

  assert {
    condition     = output.arn == run.fifo_with_archive.arn
    error_message = "The archive must go without a new topic, so that AWS can delete the topic."
  }
}
