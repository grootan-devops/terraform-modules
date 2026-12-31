provider "aws" {
  region = "us-east-1"
}

provider "aws" {
  alias  = "other"
  region = "us-west-2"
}

variables {
  application = "ebr-sbx"
  environment = "dev"
  name        = "main"
}

run "setup_kms" {
  state_key = "kms"

  module {
    source = "../../../security/kms"
  }

  variables {
    name                    = "events"
    deletion_window_in_days = 7

    key_policy_statements = {
      events-checks-key = {
        principals = { Service = ["events.amazonaws.com"] }
        actions    = ["kms:DescribeKey"]
        conditions = [{ test = "ArnLike", variable = "aws:SourceArn", values = ["arn:aws:events:us-east-1:*:event-bus/*"] }]
      }

      events-encrypts-bus = {
        principals = { Service = ["events.amazonaws.com"] }
        actions    = ["kms:Decrypt", "kms:GenerateDataKey", "kms:ReEncryptFrom", "kms:ReEncryptTo"]
        conditions = [{ test = "ArnLike", variable = "kms:EncryptionContext:aws:events:event-bus:arn", values = ["arn:aws:events:us-east-1:*:event-bus/*"] }]
      }

      events-sends-to-queues = {
        principals = { Service = ["events.amazonaws.com"] }
        actions    = ["kms:Decrypt", "kms:GenerateDataKey"]
        conditions = [{ test = "ArnLike", variable = "kms:EncryptionContext:aws:sqs:arn", values = ["arn:aws:sqs:us-east-1:*:ebr-sbx-*"] }]
      }

      events-encrypts-logs = {
        principals = { Service = ["events.amazonaws.com", "delivery.logs.amazonaws.com"] }
        actions    = ["kms:Decrypt", "kms:GenerateDataKey"]
        conditions = [{ test = "StringLike", variable = "kms:EncryptionContext:SourceArn", values = ["arn:aws:logs:us-east-1:*"] }]
      }

      log-groups = {
        principals = { Service = ["logs.us-east-1.amazonaws.com"] }
        actions    = ["kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey", "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey"]
        conditions = [{ test = "ArnLike", variable = "kms:EncryptionContext:aws:logs:arn", values = ["arn:aws:logs:us-east-1:*:log-group:/aws/vendedlogs/rules/ebr-sbx-*"] }]
      }
    }
  }
}

run "setup_queue" {
  state_key = "queue"

  module {
    source = "../../sqs"
  }

  variables {
    name              = "events"
    kms_key_arn       = run.setup_kms.arn
    dead_letter_queue = { create = false }

    producers = {
      rules = "arn:aws:events:us-east-1:${split(":", run.setup_kms.arn)[4]}:rule/*"
      bus   = "arn:aws:events:us-east-1:${split(":", run.setup_kms.arn)[4]}:event-bus/ebr-sbx-dev-main"
    }
  }
}

run "setup_other_bus" {
  state_key = "other-bus"

  providers = {
    aws = aws.other
  }

  variables {
    encryption  = "aws_key"
    classic_bus = {}
  }
}

run "setup_targets" {
  state_key = "targets"

  module {
    source = "./tests/sandbox/targets"
  }
}

run "default_bus" {
  state_key = "default-bus"

  variables {
    name = "account"

    rules = {
      states = {
        pattern          = jsonencode({ source = ["aws.ec2"], "detail-type" = ["EC2 Instance State-change Notification"] })
        read_only_events = true

        targets = {
          queue    = { type = "sqs", arn = run.setup_queue.arn, dead_letter_queue = { arn = run.setup_queue.arn } }
          function = { type = "lambda", arn = run.setup_targets.function_arn }
          flow     = { type = "step-functions", arn = run.setup_targets.state_machine_arn }
        }
      }
    }
  }

  assert {
    condition     = startswith(output.arns["states"], "arn:") && strcontains(output.arns["states"], ":rule/ebr-sbx-dev-account-states") && startswith(output.role_arn, "arn:")
    error_message = "AWS must accept the rule, its targets and the role."
  }
}

run "classic_bus" {
  variables {
    kms_key_arn = run.setup_kms.arn
    classic_bus = { dead_letter_queue = { arn = run.setup_queue.arn } }
    publishers  = { Own = { arn = "arn:aws:iam::${split(":", run.setup_kms.arn)[4]}:root", sources = ["sandbox.app"] } }
    archives    = { all = { retention_days = 1, pattern = jsonencode({ source = ["sandbox.app"] }) } }
    bus_logs    = { create = true, level = "TRACE", include_detail = true, retention_in_days = 1 }

    global_endpoint = {
      secondary_bus_arn = run.setup_other_bus.bus_arn
      health_check_arn  = run.setup_targets.health_check_arn
    }

    rules = {
      all = {
        pattern = jsonencode({ source = ["sandbox.app"] })
        targets = { queue = { type = "sqs", arn = run.setup_queue.arn } }
      }
    }
  }

  assert {
    condition     = strcontains(output.arns["all"], ":rule/ebr-sbx-dev-main/ebr-sbx-dev-main-all") && aws_cloudwatch_event_archive.this["all"].retention_days == 1
    error_message = "AWS must accept the bus, its policy, the archive and the rule, with your key."
  }

  assert {
    condition     = length(output.global_endpoint_id) > 0 && !strcontains(output.global_endpoint_id, "/") && length(aws_cloudwatch_log_delivery.this) == 3
    error_message = "AWS must create the global endpoint with its role, and all log deliveries."
  }
}

run "back_to_aws_key" {
  variables {
    encryption  = "aws_key"
    classic_bus = {}
    archives    = { all = { retention_days = 1 } }
  }

  assert {
    condition     = output.bus_name == "ebr-sbx-dev-main" && length(aws_cloudwatch_event_bus.this[0].dead_letter_config) == 0
    error_message = "The bus must stay when the key, queue, logs, policy, endpoint and rules go."
  }

  assert {
    condition     = jsondecode(aws_cloudwatch_event_archive.this["all"].event_pattern) == { source = [{ exists = true }] }
    error_message = "The archive must take all events when its pattern goes."
  }

  assert {
    condition     = try(length(aws_cloudwatch_event_bus.this[0].kms_key_identifier), 0) == 0 && try(length(aws_cloudwatch_event_archive.this["all"].kms_key_identifier), 0) == 0
    error_message = "AWS must take the old key off the bus and the archive."
  }
}

run "no_change" {
  command = plan

  variables {
    encryption  = "aws_key"
    classic_bus = {}
    archives    = { all = { retention_days = 1 } }
  }

  assert {
    condition     = output.bus_arn == run.back_to_aws_key.bus_arn
    error_message = "A second plan must keep the bus."
  }
}

run "back_to_forever" {
  variables {
    encryption  = "aws_key"
    classic_bus = {}
    archives    = { all = { retention_days = 0 } }
  }

  expect_failures = [aws_cloudwatch_event_archive.this]
}
