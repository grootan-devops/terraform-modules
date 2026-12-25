provider "aws" {
  region = "us-east-1"
}

variables {
  application = "lambda-sbx"
  environment = "dev"
  name        = "it"
  runtime     = "python3.14"
}

run "setup_account" {
  state_key = "role"

  module {
    source = "../../security/iam/role"
  }

  variables {
    name             = "caller"
    trusted_services = ["lambda.amazonaws.com"]
  }
}

run "setup_kms" {
  state_key = "kms"

  module {
    source = "../../security/kms"
  }

  variables {
    name                    = "key"
    deletion_window_in_days = 7

    service_principals = {
      code = {
        service = "lambda.amazonaws.com"
        actions = ["kms:GenerateDataKey", "kms:Decrypt"]
        encryption_context = {
          "aws:lambda:FunctionArn" = "arn:aws:lambda:us-east-1:${split(":", run.setup_account.arn)[4]}:function:lambda-sbx-dev-it"
        }
      }
      logs = {
        service            = "logs.us-east-1.amazonaws.com"
        actions            = ["kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey", "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey"]
        encryption_context = { "aws:logs:arn" = "arn:aws:logs:us-east-1:${split(":", run.setup_account.arn)[4]}:log-group:/aws/lambda/lambda-sbx-dev-it" }
      }
      filters = {
        service         = "lambda.us-east-1.amazonaws.com"
        actions         = ["kms:Decrypt"]
        source_accounts = [split(":", run.setup_account.arn)[4]]
      }
    }
  }
}

run "setup_queue" {
  state_key = "queue"

  module {
    source = "../../integration/sqs"
  }

  variables {
    name        = "queue"
    kms_key_arn = run.setup_kms.arn
  }
}

run "defaults" {
  variables {
    kms_key_arn = run.setup_kms.arn
  }

  assert {
    condition     = endswith(output.alias_arn, ":function:lambda-sbx-dev-it:live")
    error_message = "AWS did not make the function and its alias."
  }
}

run "second_plan_changes_nothing" {
  command = plan

  variables {
    kms_key_arn = run.setup_kms.arn
  }

  assert {
    condition     = aws_lambda_function.pipeline[0].version == "1"
    error_message = "A second plan changes the function."
  }
}

run "features" {
  variables {
    kms_key_arn        = run.setup_kms.arn
    tracing            = true
    secrets            = { flag = { arn = "arn:aws:ssm:us-east-1:${split(":", run.setup_account.arn)[4]}:parameter/lambda-sbx/flag" } }
    event_sources      = { queue = { type = "sqs", arn = run.setup_queue.arn, max_concurrency = 2, filters = [jsonencode({ body = { kind = ["order"] } })] } }
    async              = { retries = 0, on_failure = { arn = run.setup_queue.arn } }
    function_url       = { principals = { role = run.setup_account.arn } }
    invoke_permissions = { role = { principal = run.setup_account.arn } }
    deployer           = { principal_arns = { role = run.setup_account.arn } }
    alarms             = { create = true }
  }

  assert {
    condition     = startswith(output.function_url, "https://")
    error_message = "AWS did not make the address."
  }

  assert {
    condition     = aws_lambda_event_source_mapping.this["queue"].uuid != ""
    error_message = "AWS did not connect the queue."
  }

  assert {
    condition     = length(output.alarm_arns) == 7
    error_message = "AWS did not make the alarms."
  }
}

run "durable" {
  state_key = "durable"

  variables {
    name        = "durable"
    encryption  = "aws_key"
    durable     = { execution_timeout = 60, retention_days = 1 }
    kms_key_arn = null
  }

  assert {
    condition     = aws_lambda_function.pipeline[0].durable_config[0].execution_timeout == 60
    error_message = "AWS did not make the durable function."
  }
}
