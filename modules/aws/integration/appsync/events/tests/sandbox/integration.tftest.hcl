provider "aws" {
  region = "us-east-1"
}

variables {
  application = "appsync-sbx"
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
      logs = {
        principals = { Service = ["logs.us-east-1.amazonaws.com"] }
        actions    = ["kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey", "kms:DescribeKey"]
        conditions = [{ test = "ArnLike", variable = "kms:EncryptionContext:aws:logs:arn", values = ["arn:aws:logs:us-east-1:*:log-group:/aws/appsync/apis/*"] }]
      }
    }
  }
}

run "setup_backend" {
  state_key = "backend"

  module {
    source = "./tests/sandbox/backend"
  }
}

run "defaults" {
  state_key = "defaults"

  variables {
    name     = "plain"
    channels = { default = {} }
  }

  assert {
    condition     = startswith(output.arn, "arn:aws:appsync:us-east-1:") && length(output.http_host) > 0 && length(output.realtime_host) > 0
    error_message = "AWS must create the API and return both hosts."
  }
}

run "full" {
  variables {
    kms_key_arn = run.setup_kms.arn
    api_logs    = { create = true }
    alarms      = { create = true, thresholds = { client_errors = 100 } }

    authentication = [
      { type = "iam" },
      { type = "api_key" },
      { type = "lambda", function_arn = run.setup_backend.function_arn },
    ]

    publish_with = ["iam"]

    data_sources = {
      items = { dynamodb = { table_arn = run.setup_backend.table_arn } }
      check = { lambda = { function_arn = run.setup_backend.function_arn } }
      bus   = { eventbridge = { event_bus_arn = "arn:aws:events:us-east-1:${split(":", run.setup_kms.arn)[4]}:event-bus/default" } }
    }

    channels = {
      saved = {
        code       = "import * as ddb from '@aws-appsync/utils/dynamodb'; export const onPublish = { request(ctx) { return ddb.put({ key: { id: ctx.events[0].id }, item: { path: ctx.info.channel.path } }); }, response(ctx) { return ctx.events; } };"
        on_publish = { data_source = "items" }
      }

      direct = {
        on_publish   = { data_source = "check", direct = true }
        on_subscribe = { data_source = "check", direct = true, wait = false }
      }

      open = { subscribe_with = ["api_key"] }
    }
  }

  assert {
    condition     = length(output.data_source_role_arns) == 3 && length(output.alarm_arns) == 6 && startswith(aws_appsync_channel_namespace.this["saved"].channel_namespace_arn, output.arn)
    error_message = "AWS must accept the roles, data sources, handlers and alarm queries."
  }
}

run "less" {
  variables {
    channels = { open = {} }
  }

  assert {
    condition     = output.id == run.full.id && length(output.data_source_role_arns) == 0
    error_message = "Channels, data sources and logs must go in one step, and the API must stay."
  }

  assert {
    condition     = length(aws_appsync_api.this.event_config[0].log_config) == 0
    error_message = "AWS must have turned off the logs."
  }
}

run "no_change" {
  command = plan

  variables {
    channels = { open = {} }
  }

  assert {
    condition     = output.id == run.less.id
    error_message = "A second plan must keep the API."
  }
}
