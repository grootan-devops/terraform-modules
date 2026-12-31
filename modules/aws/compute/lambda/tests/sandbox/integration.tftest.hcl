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

run "setup_topic" {
  state_key = "topic"

  module {
    source = "../../integration/sns"
  }

  variables {
    name        = "topic"
    kms_key_arn = run.setup_kms.arn
  }
}

run "warm_copies_and_release" {
  variables {
    kms_key_arn             = run.setup_kms.arn
    provisioned_concurrency = 1

    provisioned_scaling = {
      max                         = 2
      wait_after_adding_seconds   = 0
      wait_after_removing_seconds = 300

      schedules = {
        peak = {
          expression = "cron(0 8 ? * MON-FRI *)"
          timezone   = "Europe/Berlin"
          min        = 1
          max        = 2
          start_time = timeadd(timestamp(), "24h")
          end_time   = timeadd(timestamp(), "72h")
        }
      }
    }

    release = {
      type = "blue_green"

      alerts = {
        team = { sns_topic_arn = run.setup_topic.ready_arn, kms_key_arn = run.setup_kms.arn, events = ["started", "succeeded", "failed", "stopped", "rolled_back"] }
      }
    }
  }

  assert {
    condition     = startswith(aws_appautoscaling_policy.this[0].arn, "arn:") && startswith(aws_appautoscaling_scheduled_action.this["peak"].arn, "arn:")
    error_message = "AWS must accept the pauses, and a schedule that starts and ends."
  }

  assert {
    condition     = aws_codedeploy_deployment_group.this[0].deployment_group_id != "" && length(aws_codedeploy_deployment_group.this[0].trigger_configuration) == 1
    error_message = "CodeDeploy must accept the topic for its messages."
  }
}

run "code_of_terraform_for_tenants" {
  state_key = "tenants"

  variables {
    name             = "tenants"
    encryption       = "aws_key"
    runtime          = "nodejs24.x"
    code             = { managed_by = "terraform", file = "tests/code.zip", file_hash = filebase64sha256("tests/code.zip") }
    tenant_isolation = true
    invocation       = { tenant_id = "tenant-1" }
  }

  assert {
    condition     = aws_lambda_function.terraform[0].code_sha256 == filebase64sha256("tests/code.zip")
    error_message = "AWS must have the code with this hash."
  }

  assert {
    condition     = aws_lambda_invocation.this[0].result == "{}"
    error_message = "The function must answer a call with a tenant ID."
  }
}

run "setup_vpc" {
  state_key = "vpc"

  module {
    source = "../../network/vpc"
  }

  variables {
    cidr_block = "10.97.0.0/16"
    flow_logs  = { cloudwatch = { enabled = false } }
    subnets    = { app = { type = "isolated", cidr_blocks = { us-east-1a = "10.97.0.0/24", us-east-1b = "10.97.1.0/24" } } }
  }
}

run "setup_security_group" {
  state_key = "security_group"

  module {
    source = "../../network/security-group"
  }

  variables {
    vpc_id = run.setup_vpc.id
  }
}

# The proof is the end of the test: the group above goes at once, because the function gives it back first.
run "network_with_other_groups_at_the_end" {
  state_key = "network"

  variables {
    name       = "network"
    encryption = "aws_key"

    network = {
      subnet_ids                    = run.setup_vpc.subnet_ids["app"]
      security_group_ids            = [run.setup_security_group.id]
      security_group_ids_on_destroy = [run.setup_vpc.default_security_group_id]
    }
  }

  assert {
    condition     = aws_lambda_function.pipeline[0].vpc_config[0].vpc_id == run.setup_vpc.id
    error_message = "AWS must put the function into the VPC."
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
