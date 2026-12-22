# Composition test, plan only, mock provider only (no AWS calls, account 111122223333):
# security/kms -> integration/dlq -> integration/sqs -> compute/lambda, with the Lambda role_arn fed
# back into the queue policy and the failure DLQ (R12), and a DynamoDB stream as a second source.
# Overrides apply during plan so module outputs are known when asserted.

mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = {
      account_id = "111122223333"
      arn        = "arn:aws:iam::111122223333:role/terraform"
      user_id    = "AROAEXAMPLEID:terraform"
    }
  }

  mock_data "aws_partition" {
    defaults = {
      partition          = "aws"
      dns_suffix         = "amazonaws.com"
      reverse_dns_prefix = "com.amazonaws"
    }
  }

  mock_data "aws_region" {
    defaults = {
      region      = "us-east-1"
      name        = "us-east-1"
      description = "US East (N. Virginia)"
      endpoint    = "ec2.us-east-1.amazonaws.com"
    }
  }

  # The inline key check of dlq, sqs, lambda and the log-group child reads the composed key.
  mock_data "aws_kms_key" {
    defaults = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  mock_data "aws_iam_policy_document" {
    defaults = {
      json = "{\"Version\":\"2012-10-17\",\"Statement\":[]}"
    }
  }
}

override_resource {
  target          = module.kms.aws_kms_key.this
  override_during = plan
  values = {
    arn    = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
    key_id = "0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
  }
}

override_resource {
  target          = module.queue.aws_sqs_queue.this
  override_during = plan
  values = {
    arn = "arn:aws:sqs:us-east-1:111122223333:shop-dev-orders"
    id  = "https://sqs.us-east-1.amazonaws.com/111122223333/shop-dev-orders"
    url = "https://sqs.us-east-1.amazonaws.com/111122223333/shop-dev-orders"
  }
}

override_resource {
  target          = module.dlq.aws_sqs_queue.this
  override_during = plan
  values = {
    arn = "arn:aws:sqs:us-east-1:111122223333:shop-dev-orders-dlq"
    id  = "https://sqs.us-east-1.amazonaws.com/111122223333/shop-dev-orders-dlq"
    url = "https://sqs.us-east-1.amazonaws.com/111122223333/shop-dev-orders-dlq"
  }
}

override_resource {
  target          = module.failures.aws_sqs_queue.this
  override_during = plan
  values = {
    arn = "arn:aws:sqs:us-east-1:111122223333:shop-dev-worker-failures-dlq"
    id  = "https://sqs.us-east-1.amazonaws.com/111122223333/shop-dev-worker-failures-dlq"
    url = "https://sqs.us-east-1.amazonaws.com/111122223333/shop-dev-worker-failures-dlq"
  }
}

override_resource {
  target          = module.lambda.aws_lambda_function.this
  override_during = plan
  values = {
    arn           = "arn:aws:lambda:us-east-1:111122223333:function:shop-dev-worker"
    qualified_arn = "arn:aws:lambda:us-east-1:111122223333:function:shop-dev-worker:1"
    version       = "1"
  }
}

override_resource {
  target          = module.lambda.module.role.aws_iam_role.this
  override_during = plan
  values = {
    arn       = "arn:aws:iam::111122223333:role/shop-dev-worker-exec"
    unique_id = "AROAEXAMPLEROLEID0001"
  }
}

override_resource {
  target          = module.lambda.module.log_group.aws_cloudwatch_log_group.this
  override_during = plan
  values = {
    arn = "arn:aws:logs:us-east-1:111122223333:log-group:/aws/lambda/shop-dev-worker"
  }
}

run "async_worker_plans" {
  command = plan

  # R12: the queue policy takes the Lambda role_arn and the Lambda role policy takes the queue arn;
  # the plan only succeeds when the resource graph is acyclic.
  assert {
    condition     = output.lambda.role_arn == "arn:aws:iam::111122223333:role/shop-dev-worker-exec" && output.queue.arn == "arn:aws:sqs:us-east-1:111122223333:shop-dev-orders"
    error_message = "Both directions of the queue and role wiring plan."
  }

  # The wiring maps the module calls received point at the composed queue and role.
  assert {
    condition     = output.lambda_event_sources.orders.arn == output.queue.arn && output.lambda_event_sources.stream.arn == output.stream_arn
    error_message = "The Lambda event source orders is the composed trigger queue, and stream is the composed stream."
  }

  assert {
    condition     = output.queue_event_sources == { worker = output.lambda.role_arn }
    error_message = "The trigger queue's only consumer role is the composed Lambda role_arn."
  }

  assert {
    condition     = toset(keys(output.lambda.event_source_mapping_arns)) == toset(["orders", "stream"])
    error_message = "The queue and the DynamoDB stream each get a mapping."
  }

  assert {
    condition     = output.trigger_queue_arn == output.queue.arn
    error_message = "The formula ARN the DLQ allows is the trigger queue's ARN."
  }

  # The modules' inline key checks read a key created in the same plan, so Terraform defers them
  # (and the kms_key_arn outputs) to apply (risk R4); the unit tests cover the read-back.

  assert {
    condition     = output.key_policy_function_arn == output.lambda.arn && local.key_service_principals.lambdapackage.encryption_context["aws:lambda:FunctionArn"] == output.lambda.arn && local.key_service_principals.lambdapackage.service == "lambda.amazonaws.com"
    error_message = "K2: the key policy names the exact function ARN, built from the naming formula, for lambda.amazonaws.com."
  }

  assert {
    condition     = output.key_policy_log_group_arn == output.lambda.log_group_arn && local.key_service_principals.logs.service == "logs.us-east-1.amazonaws.com" && local.key_service_principals.logs.encryption_context["aws:logs:arn"] == output.lambda.log_group_arn
    error_message = "K3: the key policy names the function's log group for the Regional logs principal."
  }

  assert {
    condition     = local.key_service_principals.lambdafilters.service == "lambda.us-east-1.amazonaws.com" && local.key_service_principals.lambdafilters.source_arns == ["arn:aws:lambda:us-east-1:111122223333:event-source-mapping:*"] && local.key_service_principals.lambdafilters.source_accounts == ["111122223333"]
    error_message = "K4: the key policy lets the Regional Lambda principal decrypt filter criteria for this account's mappings."
  }

  assert {
    condition     = output.failures_arn != output.queue.arn && output.failures_arn != output.dlq_arn
    error_message = "V40: the failure destination is neither the trigger queue nor its DLQ."
  }

  assert {
    condition     = output.visibility_timeout >= 6 * output.function_timeout
    error_message = "R10: the queue visibility timeout is at least six times the function timeout."
  }
}

# Policies are built inside the child modules, and a test assertion cannot address a child
# module's resources or locals. These two runs plan each module as the root, fed with the exact
# wiring maps the composition passed to its module calls (outputs of the run above), and decode
# the policy each one renders.

# The Lambda role's event-source policy names the trigger queue ARN the composition wired in.
run "lambda_policy_names_queue_arn" {
  command = plan

  module {
    source = "../../.."
  }

  variables {
    application = "shop"
    environment = "dev"
    name        = "worker"
    kms_key_arn = run.async_worker_plans.kms_key_arn
    package = {
      s3_bucket = "shop-artifacts"
      s3_key    = "worker.zip"
      runtime   = "python3.13"
      handler   = "app.handler"
    }
    function = {
      timeout = run.async_worker_plans.function_timeout
    }
    event_sources = run.async_worker_plans.lambda_event_sources
    failure_destination = {
      arn = run.async_worker_plans.failures_arn
    }
  }

  assert {
    condition = one([
      for statement in jsondecode(local.inline_policies["event_sources"]).Statement : statement.Resource if statement.Sid == "Sourceorders"
    ]) == run.async_worker_plans.queue.arn
    error_message = "The event-source policy statement Sourceorders names the trigger queue ARN."
  }
}

# The trigger queue's policy names the Lambda role_arn as its consumer.
run "queue_policy_names_role_arn" {
  command = plan

  module {
    source = "../../../../../integration/sqs"
  }

  override_resource {
    target          = aws_sqs_queue.this
    override_during = plan
    values = {
      arn = "arn:aws:sqs:us-east-1:111122223333:shop-dev-orders"
      id  = "https://sqs.us-east-1.amazonaws.com/111122223333/shop-dev-orders"
      url = "https://sqs.us-east-1.amazonaws.com/111122223333/shop-dev-orders"
    }
  }

  variables {
    application           = "shop"
    environment           = "dev"
    name                  = "orders"
    kms_key_arn           = run.async_worker_plans.kms_key_arn
    dead_letter_queue_arn = run.async_worker_plans.dlq_arn
    max_receive_count     = 5
    queue = {
      visibility_timeout_seconds = run.async_worker_plans.visibility_timeout
    }
    event_sources = run.async_worker_plans.queue_event_sources
  }

  assert {
    condition = one([
      for statement in jsondecode(aws_sqs_queue_policy.this.policy).Statement : statement.Principal.AWS if statement.Sid == "ConsumerRoles"
    ]) == [run.async_worker_plans.lambda.role_arn]
    error_message = "The queue policy statement ConsumerRoles names the Lambda role_arn."
  }

  assert {
    condition     = aws_sqs_queue_policy.this.policy == local.queue_policy && run.async_worker_plans.lambda.role_arn == "arn:aws:iam::111122223333:role/shop-dev-worker-exec"
    error_message = "The planned queue policy is the module's rendered policy, for the composed role."
  }
}

