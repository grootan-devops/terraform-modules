provider "aws" {
  region = "us-east-1"
}

variables {
  application = "bus-sbx"
  environment = "dev"
  name        = "main"
}

run "setup" {
  state_key = "setup"

  module {
    source = "./tests/sandbox/key-and-queues"
  }
}

run "defaults" {
  state_key = "defaults"

  variables {
    name       = "plain"
    encryption = "aws_key"
  }

  assert {
    condition     = aws_eventbridgev2_event_bus.this[0].state == "ACTIVE" && can(regex(":event-busv2/bus-sbx-dev-plain/[a-z0-9]{25}$", output.arn))
    error_message = "AWS must create a bus with its own key."
  }
}

run "complete" {
  variables {
    kms_key_arn         = run.setup.kms_key_arn
    retention_in_days   = 2
    target_kms_key_arns = { queues = run.setup.kms_key_arn }

    shared_with = {
      own = { principal = run.setup.account_id, access = ["publish", "subscribe", "event_sources"] }
    }

    policy_statements = {
      NoForeignPublisher = {
        effect     = "Deny"
        actions    = ["events:PutEvents", "events:PutRawEvents"]
        principals = ["*"]
        conditions = [{ test = "StringNotEquals", variable = "aws:PrincipalAccount", values = [run.setup.account_id] }]
      }
    }

    event_sources = {
      ec2 = {
        service           = "aws.ec2"
        pattern           = jsonencode({ detail-type = ["EC2 Instance State-change Notification"] })
        dead_letter_queue = { arn = run.setup.failed_queue_arn }
      }
    }

    subscribers = {
      queue = {
        target_arn        = run.setup.queue_arn
        dead_letter_queue = { arn = run.setup.failed_queue_arn }
        filters           = { system_metadata = jsonencode({ "aws:Source" = ["com.example.sandbox"] }) }
        transform         = "{% { \"id\": $events.SystemMetadata.\"aws:EventId\" } %}"
      }

      call = {
        target_arn = "arn:aws:events:::aws-sdk:sqs:sendMessage"
        fifo       = true
        replay     = {}

        api_call = {
          input = "{% { \"QueueUrl\": \"${run.setup.queue_url}\", \"MessageBody\": \"sandbox\" } %}"

          permissions = {
            send = { actions = ["sqs:SendMessage"], resources = [run.setup.queue_arn] }
          }
        }
      }
    }

    subscriber_logs = { create = true, level = "INFO" }
    alarms          = { create = true, thresholds = { queue_backlog_age = 600000 } }
  }

  assert {
    condition     = jsondecode(aws_cloudcontrolapi_resource.subscriber["queue"].properties).State == "RUNNING" && jsondecode(aws_cloudcontrolapi_resource.event_source["ec2"].properties).State == "ACTIVE"
    error_message = "AWS must accept the subscribers and the event source."
  }

  assert {
    condition     = can(regex(":subscriber/bus-sbx-dev-main-queue/[a-z0-9]{25}$", aws_cloudcontrolapi_resource.subscriber["queue"].id)) && jsondecode(aws_cloudcontrolapi_resource.resource_policy[0].properties).RevisionId != ""
    error_message = "AWS must return the ARN of the subscriber and store the policy."
  }
}

run "change" {
  variables {
    encryption = "aws_key"

    subscribers = {
      queue = {
        target_arn = run.setup.queue_arn
        paused     = true
        batch_size = 1
      }
    }

    target_kms_key_arns = { queues = run.setup.kms_key_arn }
  }

  assert {
    condition     = output.arn == run.complete.arn && jsondecode(aws_cloudcontrolapi_resource.subscriber["queue"].properties).State == "STOPPED"
    error_message = "The bus must stay, and the subscriber must pause."
  }

  assert {
    condition     = !can(jsondecode(aws_cloudcontrolapi_resource.subscriber["queue"].properties).FilterConfiguration) && try(jsondecode(aws_cloudcontrolapi_resource.subscriber["queue"].properties).OnFailureConfiguration.Arn, null) == null
    error_message = "Removed filters and the removed dead-letter queue must be gone in AWS."
  }
}
