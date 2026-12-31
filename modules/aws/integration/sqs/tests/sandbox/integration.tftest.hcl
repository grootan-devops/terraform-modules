provider "aws" {}

variables {
  application = "sqs-sbx"
  environment = "dev"
  name        = "main"
}

run "aws_key" {
  variables {
    encryption = "aws_key"
  }

  assert {
    condition     = startswith(output.ready_arn, "arn:") && startswith(output.dead_letter_arn, "arn:") && aws_sqs_queue.this.sqs_managed_sse_enabled
    error_message = "AWS must create both queues with the key of SQS."
  }
}

run "setup_kms" {
  state_key = "kms"

  module {
    source = "../../security/kms"
  }

  variables {
    deletion_window_in_days = 7

    service_principals = {
      for service in ["events", "s3", "sns"] : service => {
        service         = "${service}.amazonaws.com"
        actions         = ["kms:Decrypt", "kms:GenerateDataKey"]
        source_accounts = [split(":", run.aws_key.arn)[4]]
      }
    }
  }
}

run "setup_bucket" {
  state_key = "bucket"

  module {
    source = "../../storage/s3/standard"
  }

  variables {
    encryption    = "aws_key"
    force_destroy = true
  }
}

run "customer_key" {
  variables {
    kms_key_arn                       = run.setup_kms.arn
    kms_data_key_reuse_period_seconds = 600
    consumers                         = { own = "arn:aws:iam::${split(":", run.aws_key.arn)[4]}:root" }
    redrive_sources                   = { later = "${run.aws_key.arn}-later" }

    producers = {
      bucket = run.setup_bucket.arn
      rules  = "arn:aws:events:${split(":", run.aws_key.arn)[3]}:${split(":", run.aws_key.arn)[4]}:rule/sqs-sbx-*"
      topics = "arn:aws:sns:${split(":", run.aws_key.arn)[3]}:${split(":", run.aws_key.arn)[4]}:sqs-sbx-*"
      own    = "arn:aws:iam::${split(":", run.aws_key.arn)[4]}:root"
    }

    policy_statements = {
      OnlyAccountPurges = {
        effect         = "Deny"
        actions        = ["sqs:PurgeQueue"]
        aws_principals = ["*"]
        conditions     = [{ test = "StringNotEquals", variable = "aws:PrincipalAccount", values = [split(":", run.aws_key.arn)[4]] }]
      }
    }

    alarms = { create = true, thresholds = { backlog = 100 } }
  }

  assert {
    condition     = output.arn == run.aws_key.arn && !aws_sqs_queue.this.sqs_managed_sse_enabled && length(output.alarm_arns) == 3
    error_message = "The key must change in place, and AWS must accept the policy and a source queue that does not exist yet."
  }
}

run "setup_notification" {
  state_key = "bucket"

  module {
    source = "../../storage/s3/standard"
  }

  variables {
    encryption    = "aws_key"
    force_destroy = true
    notifications = { queues = { new-file = { arn = run.customer_key.ready_arn } } }
  }

  assert {
    condition     = output.arn == run.setup_bucket.arn
    error_message = "S3 must accept the queue: it checks the queue policy and the key."
  }
}

run "source_queue" {
  state_key = "source"

  variables {
    name              = "main-later"
    kms_key_arn       = run.setup_kms.arn
    dead_letter_queue = { existing = { arn = run.customer_key.ready_arn } }
  }

  assert {
    condition     = output.dead_letter_arn == null && length(aws_sqs_queue_redrive_policy.this) == 1
    error_message = "A queue in redrive_sources must be able to use the other queue as its dead-letter queue."
  }
}

run "fifo_high_throughput" {
  state_key = "fifo"

  variables {
    encryption                  = "aws_key"
    fifo                        = true
    content_based_deduplication = true
    deduplication_scope         = "messageGroup"
    fifo_throughput_limit       = "perMessageGroupId"
  }

  assert {
    condition     = endswith(output.arn, ".fifo") && endswith(output.dead_letter_arn, "-dlq.fifo")
    error_message = "AWS must accept high throughput on both queues."
  }
}

run "no_change" {
  command   = plan
  state_key = "fifo"

  variables {
    encryption                  = "aws_key"
    fifo                        = true
    content_based_deduplication = true
    deduplication_scope         = "messageGroup"
    fifo_throughput_limit       = "perMessageGroupId"
  }

  assert {
    condition     = output.arn == run.fifo_high_throughput.arn
    error_message = "A second plan must keep the queue."
  }
}
