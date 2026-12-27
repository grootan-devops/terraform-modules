provider "aws" {
  region = "us-east-1"
}

variables {
  application = "ebs-sbx"
  environment = "dev"
  name        = "main"
}

run "setup_kms" {
  state_key = "kms"

  module {
    source = "../../../security/kms"
  }

  variables {
    name                    = "schedules"
    deletion_window_in_days = 7
  }
}

run "setup_queue" {
  state_key = "queue"

  module {
    source = "../../sqs"
  }

  variables {
    name              = "jobs"
    kms_key_arn       = run.setup_kms.arn
    dead_letter_queue = { create = false }
  }
}

run "setup_topic" {
  state_key = "topic"

  module {
    source = "../../sns"
  }

  variables {
    name        = "reports"
    kms_key_arn = run.setup_kms.arn
  }
}

run "customer_key" {
  variables {
    kms_key_arn = run.setup_kms.arn

    schedules = {
      queue = {
        expression              = "rate(1 minute)"
        flexible_window_minutes = 1
        dead_letter_queue       = { arn = run.setup_queue.arn, kms_key_arn = run.setup_kms.arn }
        target                  = { type = "sqs", arn = run.setup_queue.arn, kms_key_arn = run.setup_kms.arn, input = "<aws.scheduler.scheduled-time>" }
      }

      topic = {
        expression = "cron(0 2 ? * MON-FRI *)"
        timezone   = "Europe/Berlin"
        end_date   = "2099-01-01T00:00:00Z"
        target     = { type = "sns", arn = run.setup_topic.arn, kms_key_arn = run.setup_kms.arn, input = "Good morning" }
      }

      bus = {
        expression = "at(2099-01-01T00:00:00)"
        target     = { type = "event-bus", arn = "arn:aws:events:us-east-1:${split(":", run.setup_kms.arn)[4]}:event-bus/default", event = { source = "sandbox.clock", detail_type = "Tick" }, input = "{}" }
      }

      call = {
        expression = "rate(1 day)"
        enabled    = false

        target = {
          type  = "universal"
          input = jsonencode({ QueueUrl = run.setup_queue.url, MessageBody = "hello" })

          universal = {
            service       = "sqs"
            action        = "sendMessage"
            iam_actions   = ["sqs:SendMessage"]
            iam_resources = [run.setup_queue.arn]
          }
        }
      }
    }
  }

  assert {
    condition     = length(output.schedule_arns) == 4 && strcontains(output.schedule_arns["queue"], ":schedule/ebs-sbx-dev-main/ebs-sbx-dev-main-queue") && startswith(output.role_arn, "arn:")
    error_message = "AWS must accept the schedules, the key and the role that trusts only this group."
  }
}

run "aws_key" {
  variables {
    encryption = "aws_key"
    schedules  = { queue = { expression = "rate(1 day)", target = { type = "sqs", arn = run.setup_queue.arn, kms_key_arn = run.setup_kms.arn } } }
  }

  assert {
    condition     = length(output.schedule_arns) == 1 && output.id == "ebs-sbx-dev-main"
    error_message = "The group must stay when schedules go and the key changes."
  }

  assert {
    condition     = try(length(aws_scheduler_schedule.this["queue"].kms_key_arn), 0) == 0
    error_message = "AWS must take the old key off the schedule."
  }
}

run "no_change" {
  command = plan

  variables {
    encryption = "aws_key"
    schedules  = { queue = { expression = "rate(1 day)", target = { type = "sqs", arn = run.setup_queue.arn, kms_key_arn = run.setup_kms.arn } } }
  }

  assert {
    condition     = output.schedule_arns == run.aws_key.schedule_arns
    error_message = "A second plan must keep the schedule."
  }
}
