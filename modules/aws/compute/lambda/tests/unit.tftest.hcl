# Unit tests for compute/lambda. Mock provider only: no AWS calls, account 111122223333, Region
# us-east-1. Positive runs B1 to B9 and T1 to T9, then one negative run per rule (V01 to V52 and the
# inline key check), each with expect_failures on the variable, data source or resource that owns
# the rule. Runs that read computed attributes use command = apply under the mock.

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

  # Read by this module's inline key check and by the log-group child's own check.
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

  mock_data "aws_subnet" {
    defaults = {
      vpc_id            = "vpc-0123456789abcdef0"
      availability_zone = "us-east-1a"
      ipv6_cidr_block   = ""
      ipv6_native       = false
    }
  }

  mock_resource "aws_lambda_function" {
    defaults = {
      arn           = "arn:aws:lambda:us-east-1:111122223333:function:shop-dev-worker"
      invoke_arn    = "arn:aws:apigateway:us-east-1:lambda:path/2015-03-31/functions/arn:aws:lambda:us-east-1:111122223333:function:shop-dev-worker/invocations"
      qualified_arn = "arn:aws:lambda:us-east-1:111122223333:function:shop-dev-worker:1"
      version       = "1"
    }
  }

  mock_resource "aws_lambda_alias" {
    defaults = {
      arn        = "arn:aws:lambda:us-east-1:111122223333:function:shop-dev-worker:live"
      invoke_arn = "arn:aws:apigateway:us-east-1:lambda:path/2015-03-31/functions/arn:aws:lambda:us-east-1:111122223333:function:shop-dev-worker:live/invocations"
    }
  }

  mock_resource "aws_iam_role" {
    defaults = {
      arn       = "arn:aws:iam::111122223333:role/shop-dev-worker-exec"
      unique_id = "AROAEXAMPLEROLEID0001"
    }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = {
      arn = "arn:aws:logs:us-east-1:111122223333:log-group:/aws/lambda/shop-dev-worker"
    }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = {
      arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:shop-dev-worker"
    }
  }

  mock_resource "aws_lambda_event_source_mapping" {
    defaults = {
      arn = "arn:aws:lambda:us-east-1:111122223333:event-source-mapping:00000000-0000-0000-0000-000000000000"
    }
  }

  mock_resource "aws_lambda_function_url" {
    defaults = {
      function_url = "https://example.lambda-url.us-east-1.on.aws/"
    }
  }

  mock_resource "aws_security_group" {
    defaults = {
      id      = "sg-0123456789abcdef0"
      ingress = []
      egress  = []
    }
  }
}

# The second subnet sits in another AZ so ha.multi_az passes by default.
override_data {
  target = data.aws_subnet.network["1"]
  values = {
    vpc_id            = "vpc-0123456789abcdef0"
    availability_zone = "us-east-1b"
    ipv6_cidr_block   = ""
    ipv6_native       = false
  }
}

variables {
  application = "shop"
  environment = "dev"
  name        = "worker"
  kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
  package = {
    s3_bucket = "shop-artifacts"
    s3_key    = "worker.zip"
    runtime   = "python3.13"
    handler   = "app.handler"
  }
}

# ---------------------------------------------------------------------------------------------
# B1 to B9
# ---------------------------------------------------------------------------------------------

run "b1_defaults" {
  command = apply

  assert {
    condition     = aws_lambda_function.this.function_name == "shop-dev-worker" && output.name == "shop-dev-worker"
    error_message = "The function name is <application>-<environment>-<name>."
  }

  assert {
    condition     = aws_lambda_function.this.publish && aws_lambda_function.this.package_type == "Zip"
    error_message = "publish is always true and an S3 package is a Zip package."
  }

  assert {
    condition     = aws_lambda_function.this.kms_key_arn == var.kms_key_arn && aws_lambda_function.this.source_kms_key_arn == var.kms_key_arn
    error_message = "The function and its Zip source package are encrypted with kms_key_arn."
  }

  assert {
    condition     = output.log_group_name == "/aws/lambda/shop-dev-worker" && aws_lambda_function.this.logging_config[0].log_group == "/aws/lambda/shop-dev-worker"
    error_message = "The log group is /aws/lambda/<function name> and the function logs to it."
  }

  assert {
    condition     = aws_lambda_function.this.tags == tomap({ Application = "shop", Environment = "dev", Name = "shop-dev-worker", ManagedBy = "Terraform" })
    error_message = "The function carries exactly the four mandatory tags."
  }

  assert {
    condition     = aws_lambda_function_recursion_config.this.recursive_loop == "Terminate"
    error_message = "Recursion detection is pinned to Terminate."
  }

  assert {
    condition     = length(aws_lambda_alias.this) == 1 && aws_lambda_alias.this[0].name == "live" && output.alias_arn == aws_lambda_alias.this[0].arn
    error_message = "The alias live is created by default."
  }

  assert {
    condition     = output.invoke_arn == aws_lambda_alias.this[0].invoke_arn
    error_message = "invoke_arn is the alias invoke ARN when the alias exists."
  }

  assert {
    condition     = length(aws_lambda_function_url.this) == 0 && output.function_url == null
    error_message = "No function URL by default."
  }

  assert {
    condition     = length(aws_security_group.this) == 0 && output.security_group_id == null && length(aws_lambda_function.this.vpc_config) == 0
    error_message = "No security group and no VPC attachment by default."
  }

  assert {
    condition     = output.alarm_arns == {} && length(module.alarms) == 0
    error_message = "Alarms are off by default."
  }

  assert {
    condition     = output.event_source_mapping_arns == {} && length(aws_lambda_permission.invoker) == 0 && length(aws_lambda_permission.function_url) == 0
    error_message = "No mappings and no permissions by default."
  }

  assert {
    condition     = toset(keys(aws_lambda_function_event_invoke_config.this)) == toset(["alias", "latest"]) && aws_lambda_function_event_invoke_config.this["alias"].qualifier == "live" && aws_lambda_function_event_invoke_config.this["latest"].maximum_retry_attempts == 2 && aws_lambda_function_event_invoke_config.this["latest"].maximum_event_age_in_seconds == 21600 && length(aws_lambda_function_event_invoke_config.this["latest"].destination_config) == 0
    error_message = "Async invoke configs exist for the function and the alias with the defaults and no destination."
  }

  assert {
    condition     = toset(keys(local.inline_policies)) == toset(["logs"]) && jsondecode(local.inline_policies["logs"]).Statement[0].Resource == "arn:aws:logs:us-east-1:111122223333:log-group:/aws/lambda/shop-dev-worker:*"
    error_message = "Only the logs policy is generated by default, scoped to the function's log group streams."
  }

  assert {
    condition     = output.role_arn == "arn:aws:iam::111122223333:role/shop-dev-worker-exec" && output.kms_key_arn == var.kms_key_arn
    error_message = "role_arn comes from the role child and kms_key_arn is read back."
  }

  assert {
    condition     = aws_lambda_function.this.memory_size == 128 && aws_lambda_function.this.timeout == 30 && aws_lambda_function.this.ephemeral_storage[0].size == 512 && aws_lambda_function.this.architectures == tolist(["x86_64"]) && aws_lambda_function.this.tracing_config[0].mode == "PassThrough" && aws_lambda_function.this.reserved_concurrent_executions == -1
    error_message = "Function defaults: 128 MB, 30 s, 512 MB storage, x86_64, PassThrough, unreserved."
  }

  assert {
    condition     = aws_lambda_function.this.logging_config[0].log_format == "JSON" && aws_lambda_function.this.timeouts.delete == "60m" && aws_lambda_function.this.skip_destroy == false
    error_message = "JSON logs, a 60 minute delete timeout and skip_destroy = false."
  }
}

run "b1_mandatory_tags_on_every_resource" {
  command = apply

  variables {
    network = {
      vpc_id       = "vpc-0123456789abcdef0"
      subnet_ids   = ["subnet-0aaaaaaaaaaaaaaaa", "subnet-0bbbbbbbbbbbbbbbb"]
      egress_rules = { https = { from_port = 443, to_port = 443, cidr_ipv4 = "10.0.0.0/16" } }
    }
    event_sources = { orders = { arn = "arn:aws:sqs:us-east-1:111122223333:shop-dev-orders" } }
  }

  assert {
    condition     = aws_security_group.this[0].tags == tomap({ Application = "shop", Environment = "dev", Name = "shop-dev-worker", ManagedBy = "Terraform" })
    error_message = "The security group carries the four mandatory tags."
  }

  assert {
    condition     = aws_lambda_event_source_mapping.this["orders"].tags == tomap({ Application = "shop", Environment = "dev", Name = "shop-dev-worker", ManagedBy = "Terraform" })
    error_message = "The event source mapping carries the four mandatory tags."
  }

  assert {
    condition     = aws_vpc_security_group_egress_rule.this["https"].tags == tomap({ Application = "shop", Environment = "dev", Name = "shop-dev-worker-https", ManagedBy = "Terraform" })
    error_message = "Each egress rule carries the mandatory tags with its own Name."
  }
}

run "b2_caller_tags" {
  command = apply

  variables {
    tags = { Team = "payments", CostCentre = "cc-42" }
    network = {
      vpc_id       = "vpc-0123456789abcdef0"
      subnet_ids   = ["subnet-0aaaaaaaaaaaaaaaa", "subnet-0bbbbbbbbbbbbbbbb"]
      egress_rules = { https = { from_port = 443, to_port = 443, prefix_list_id = "pl-0123456789abcdef0" } }
    }
    event_sources = { orders = { arn = "arn:aws:sqs:us-east-1:111122223333:shop-dev-orders" } }
  }

  assert {
    condition = alltrue([
      for tags in [aws_lambda_function.this.tags, aws_security_group.this[0].tags, aws_lambda_event_source_mapping.this["orders"].tags, aws_vpc_security_group_egress_rule.this["https"].tags] :
      tags["Team"] == "payments" && tags["CostCentre"] == "cc-42" && tags["ManagedBy"] == "Terraform"
    ])
    error_message = "Caller tags reach every taggable resource next to the mandatory tags."
  }
}

run "b3_tag_precedence" {
  command = apply

  variables {
    tags = { Name = "mine", ManagedBy = "Console", Application = "other", Environment = "prod", Team = "payments" }
    network = {
      vpc_id       = "vpc-0123456789abcdef0"
      subnet_ids   = ["subnet-0aaaaaaaaaaaaaaaa", "subnet-0bbbbbbbbbbbbbbbb"]
      egress_rules = { https = { from_port = 443, to_port = 443, cidr_ipv4 = "10.0.0.0/16" } }
    }
    event_sources = { orders = { arn = "arn:aws:sqs:us-east-1:111122223333:shop-dev-orders" } }
  }

  assert {
    condition = alltrue([
      for tags in [aws_lambda_function.this.tags, aws_security_group.this[0].tags, aws_lambda_event_source_mapping.this["orders"].tags] :
      tags == tomap({ Application = "shop", Environment = "dev", Name = "shop-dev-worker", ManagedBy = "Terraform", Team = "payments" })
    ])
    error_message = "Name, ManagedBy, Application and Environment from the caller lose to the governance tags."
  }

  assert {
    condition     = aws_vpc_security_group_egress_rule.this["https"].tags["Name"] == "shop-dev-worker-https" && aws_vpc_security_group_egress_rule.this["https"].tags["Application"] == "shop"
    error_message = "Sub-resources override only Name."
  }
}

run "b4_environment_dev" {
  command = plan

  assert {
    condition     = aws_lambda_function.this.memory_size == 128 && aws_lambda_function.this.timeout == 30 && local.alarm_default_thresholds["duration"] == 24000 && toset(keys(local.inline_policies)) == toset(["logs"]) && aws_lambda_function_recursion_config.this.recursive_loop == "Terminate" && aws_lambda_alias.this[0].name == "live"
    error_message = "dev uses the module defaults."
  }
}

run "b4_environment_prod" {
  command = plan

  variables {
    environment = "prod"
  }

  assert {
    condition     = aws_lambda_function.this.memory_size == 128 && aws_lambda_function.this.timeout == 30 && local.alarm_default_thresholds["duration"] == 24000 && toset(keys(local.inline_policies)) == toset(["logs"]) && aws_lambda_function_recursion_config.this.recursive_loop == "Terminate" && aws_lambda_alias.this[0].name == "live"
    error_message = "prod uses the same defaults as dev; environment is a label only."
  }

  assert {
    condition     = aws_lambda_function.this.function_name == "shop-prod-worker" && aws_lambda_function.this.tags["Environment"] == "prod"
    error_message = "Only the labels differ between dev and prod."
  }
}

run "b5_rendered_name_64" {
  command = plan

  variables {
    name = "nnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnn"
  }

  assert {
    condition     = length(aws_lambda_function.this.function_name) == 64
    error_message = "A rendered name of exactly 64 characters is accepted."
  }
}

run "b6_key_used_everywhere" {
  command = apply

  variables {
    kms_key_arn = "0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
    function    = { durable = { execution_timeout = 3600 } }
    event_sources = {
      orders = { arn = "arn:aws:sqs:us-east-1:111122223333:shop-dev-orders" }
    }
  }

  assert {
    condition     = output.kms_key_arn == "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
    error_message = "A key ID input is read back as the key ARN."
  }

  assert {
    condition     = aws_lambda_function.this.kms_key_arn == output.kms_key_arn && aws_lambda_function.this.source_kms_key_arn == output.kms_key_arn && aws_lambda_function.this.durable_config[0].kms_key_arn == output.kms_key_arn
    error_message = "The function, its source package and its durable state use the key."
  }

  assert {
    condition     = aws_lambda_event_source_mapping.this["orders"].kms_key_arn == output.kms_key_arn
    error_message = "Every event source mapping uses the key."
  }

  assert {
    condition     = module.log_group.kms_key_arn == output.kms_key_arn
    error_message = "The log group child uses the key ARN."
  }
}

run "b6_image_has_no_source_key" {
  command = plan

  variables {
    package = { image_uri = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/worker:1.0" }
  }

  assert {
    condition     = aws_lambda_function.this.source_kms_key_arn == null && aws_lambda_function.this.kms_key_arn == var.kms_key_arn
    error_message = "source_kms_key_arn is for Zip packages only; the function itself still uses the key."
  }
}

run "b7_wildcards_only_where_aws_requires" {
  command = plan

  variables {
    function = { tracing_mode = "Active", durable = { execution_timeout = 3600 } }
    package  = { image_uri = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/worker:1.0" }
    network = {
      vpc_id     = "vpc-0123456789abcdef0"
      subnet_ids = ["subnet-0aaaaaaaaaaaaaaaa", "subnet-0bbbbbbbbbbbbbbbb"]
    }
    event_sources = {
      orders = { arn = "arn:aws:sqs:us-east-1:111122223333:shop-dev-orders" }
      stream = { arn = "arn:aws:dynamodb:us-east-1:111122223333:table/shop-dev-orders/stream/2026-12-01T00:00:00.000" }
      clicks = { arn = "arn:aws:kinesis:us-east-1:111122223333:stream/shop-dev-clicks" }
    }
    failure_destination = { arn = "arn:aws:sqs:us-east-1:111122223333:shop-dev-worker-dlq" }
    async_invoke        = { on_success_arn = "arn:aws:events:us-east-1:111122223333:event-bus/shop-dev" }
  }

  assert {
    condition     = toset(keys(local.generated_policies)) == toset(["async_success", "durable", "ecr_pull", "event_sources", "failure_destination", "logs", "tracing", "vpc"])
    error_message = "Every generated policy is present when its feature is on."
  }

  assert {
    condition = alltrue(flatten([
      for policy in values(local.generated_policies) : [
        for statement in jsondecode(policy).Statement :
        !contains(flatten([statement.Resource]), "*") || contains(["VpcNetworkInterfaces", "XRayWrite", "DynamodbListStreams"], statement.Sid)
      ]
    ]))
    error_message = "Resource * appears only in the vpc, tracing and DynamoDB ListStreams statements (README, Resources with *)."
  }

  assert {
    condition = alltrue(flatten([
      for policy in values(local.generated_policies) : [
        for statement in jsondecode(policy).Statement : [for action in flatten([statement.Action]) : !strcontains(action, "*")]
      ]
    ]))
    error_message = "No generated action contains a wildcard."
  }
}

run "b8_alarms_default_set" {
  command = apply

  variables {
    alarms = { create = true, sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:shop-dev-alerts" }
  }

  assert {
    condition     = toset(keys(output.alarm_arns)) == toset(["async_events_dropped", "duration", "errors", "recursive_invocations_dropped", "throttles"])
    error_message = "With default settings the always-present keys and recursive_invocations_dropped exist."
  }

  assert {
    condition     = local.alarms["duration"].threshold == 24000 && local.alarms["duration"].extended_statistic == "p95" && local.alarms["errors"].threshold == 1 && local.alarms["errors"].dimensions == { FunctionName = "shop-dev-worker" }
    error_message = "duration defaults to 80 percent of the timeout in ms (p95); counts default to 1; the dimension is the function name."
  }

  assert {
    condition     = alltrue([for alarm in values(local.alarms) : alarm.period == 300 && alarm.evaluation_periods == 1 && alarm.treat_missing_data == "notBreaching" && alarm.comparison_operator == "GreaterThanOrEqualToThreshold"])
    error_message = "Fixed alarm settings: period 300, one evaluation period, notBreaching, GreaterThanOrEqualToThreshold."
  }
}

run "b8_alarms_every_key" {
  command = apply

  variables {
    function            = { timeout = 60, reserved_concurrent_executions = 10 }
    event_sources       = { clicks = { arn = "arn:aws:kinesis:us-east-1:111122223333:stream/shop-dev-clicks" } }
    failure_destination = { arn = "arn:aws:sqs:us-east-1:111122223333:shop-dev-worker-dlq" }
    alarms = {
      create     = true
      thresholds = { errors = 5 }
    }
  }

  assert {
    condition     = toset(keys(output.alarm_arns)) == toset(["async_events_dropped", "concurrent_executions", "destination_delivery_failures", "duration", "errors", "iterator_age", "recursive_invocations_dropped", "throttles"])
    error_message = "Every conditional key exists when its condition holds."
  }

  assert {
    condition     = local.alarms["duration"].threshold == 48000 && local.alarms["concurrent_executions"].threshold == 8 && local.alarms["iterator_age"].threshold == 300000 && local.alarms["errors"].threshold == 5
    error_message = "Thresholds: duration 80 percent of 60 s, concurrent_executions 80 percent of 10, iterator_age 300000, errors overridden to 5."
  }
}

run "b8_alarms_disabled_key" {
  command = apply

  variables {
    alarms = { create = true, disabled = ["throttles"] }
  }

  assert {
    condition     = !contains(keys(output.alarm_arns), "throttles") && contains(keys(output.alarm_arns), "errors")
    error_message = "disabled skips a single key."
  }
}

run "b9_role" {
  command = apply

  variables {
    permissions_boundary_arn = "arn:aws:iam::111122223333:policy/boundary"
    role = {
      inline_policies     = { extra = "{\"Version\":\"2012-10-17\",\"Statement\":[]}" }
      managed_policy_arns = { insights = "arn:aws:iam::aws:policy/CloudWatchLambdaInsightsExecutionRolePolicy" }
    }
  }

  assert {
    condition     = local.role_trusted_services == ["lambda.amazonaws.com"]
    error_message = "The execution role trusts lambda.amazonaws.com only."
  }

  assert {
    condition     = toset(keys(local.inline_policies)) == toset(["extra", "logs"])
    error_message = "Caller inline policies pass through next to the generated ones."
  }

  assert {
    condition     = output.role_name == "shop-dev-worker-exec" || output.role_arn == "arn:aws:iam::111122223333:role/shop-dev-worker-exec"
    error_message = "The role is <application>-<environment>-<name>-exec."
  }
}

# ---------------------------------------------------------------------------------------------
# T1 to T9
# ---------------------------------------------------------------------------------------------

run "t1_zip_local" {
  command = plan

  variables {
    package = { filename = "build/worker.zip", source_code_hash = "c2hhMjU2LWV4YW1wbGU=", runtime = "python3.13", handler = "app.handler" }
  }

  assert {
    condition     = aws_lambda_function.this.filename == "build/worker.zip" && aws_lambda_function.this.package_type == "Zip" && aws_lambda_function.this.s3_bucket == null && aws_lambda_function.this.source_kms_key_arn == var.kms_key_arn
    error_message = "A local zip plans as a Zip package with the source key."
  }
}

run "t1_zip_s3" {
  command = plan

  variables {
    package = { s3_bucket = "shop-artifacts", s3_key = "worker.zip", s3_object_version = "3", runtime = "java21", handler = "shop.Handler::handleRequest" }
  }

  assert {
    condition     = aws_lambda_function.this.s3_bucket == "shop-artifacts" && aws_lambda_function.this.s3_object_version == "3" && aws_lambda_function.this.runtime == "java21"
    error_message = "An S3 object version plans as a Zip package."
  }
}

run "t1_image" {
  command = plan

  variables {
    package = {
      image_uri    = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/worker@sha256:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
      image_config = { command = ["app.handler"] }
    }
  }

  assert {
    condition     = aws_lambda_function.this.package_type == "Image" && aws_lambda_function.this.runtime == null && aws_lambda_function.this.handler == null && aws_lambda_function.this.source_kms_key_arn == null
    error_message = "An image sets no runtime, handler or source key."
  }

  assert {
    condition     = jsondecode(local.inline_policies["ecr_pull"]).Statement[0].Resource == "arn:aws:ecr:us-east-1:111122223333:repository/shop/worker" && jsondecode(local.inline_policies["ecr_pull"]).Statement[0].Action == ["ecr:BatchGetImage", "ecr:GetDownloadUrlForLayer"]
    error_message = "ecr_pull names the repository ARN built from the image URI."
  }

  assert {
    condition     = aws_lambda_function.this.image_config[0].command == tolist(["app.handler"])
    error_message = "image_config is passed through."
  }
}

# V18: AWS supports SnapStart for container images; the base image runtime is not checked at plan.
run "t1_image_snap_start" {
  command = plan

  variables {
    package = {
      image_uri = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/worker@sha256:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
    }
    function = { snap_start = true }
  }

  assert {
    condition     = aws_lambda_function.this.package_type == "Image" && aws_lambda_function.this.snap_start[0].apply_on == "PublishedVersions"
    error_message = "A container image function plans with SnapStart on published versions."
  }
}

run "t2_vpc" {
  command = apply

  variables {
    network = {
      vpc_id                        = "vpc-0123456789abcdef0"
      subnet_ids                    = ["subnet-0aaaaaaaaaaaaaaaa", "subnet-0bbbbbbbbbbbbbbbb"]
      additional_security_group_ids = ["sg-0aaaaaaaaaaaaaaaa"]
    }
  }

  assert {
    condition     = length(aws_security_group.this) == 1 && aws_security_group.this[0].name == "shop-dev-worker" && aws_security_group.this[0].vpc_id == "vpc-0123456789abcdef0" && output.security_group_id == aws_security_group.this[0].id
    error_message = "The module owns one security group in the VPC."
  }

  assert {
    condition     = length(aws_security_group.this[0].ingress) == 0 && length(aws_vpc_security_group_egress_rule.this) == 0
    error_message = "The group has no ingress rule and, by default, no egress rule."
  }

  assert {
    condition     = toset(aws_lambda_function.this.vpc_config[0].security_group_ids) == toset([aws_security_group.this[0].id, "sg-0aaaaaaaaaaaaaaaa"]) && toset(aws_lambda_function.this.vpc_config[0].subnet_ids) == toset(var.network.subnet_ids)
    error_message = "The function uses the owned group, the additional groups and the subnets."
  }

  assert {
    condition     = contains(keys(local.inline_policies), "vpc") && jsondecode(local.inline_policies["vpc"]).Statement[0].Resource == "*"
    error_message = "The vpc policy is generated with the AWS-required * resource."
  }

  assert {
    condition     = aws_lambda_function.this.replace_security_groups_on_destroy == false && aws_lambda_function.this.replacement_security_group_ids == null
    error_message = "No replacement groups by default."
  }
}

run "t2_vpc_replacement_groups_and_egress" {
  command = apply

  variables {
    network = {
      vpc_id                         = "vpc-0123456789abcdef0"
      subnet_ids                     = ["subnet-0aaaaaaaaaaaaaaaa", "subnet-0bbbbbbbbbbbbbbbb"]
      replacement_security_group_ids = ["sg-0bbbbbbbbbbbbbbbb"]
      egress_rules = {
        https = { from_port = 443, to_port = 443, prefix_list_id = "pl-0123456789abcdef0", description = "AWS APIs through endpoints" }
        all   = { ip_protocol = "-1", cidr_ipv6 = "2001:db8::/56" }
      }
    }
  }

  assert {
    condition     = aws_lambda_function.this.replace_security_groups_on_destroy == true && aws_lambda_function.this.replacement_security_group_ids == toset(["sg-0bbbbbbbbbbbbbbbb"])
    error_message = "Replacement groups switch replace_security_groups_on_destroy on."
  }

  assert {
    condition     = aws_vpc_security_group_egress_rule.this["https"].prefix_list_id == "pl-0123456789abcdef0" && aws_vpc_security_group_egress_rule.this["https"].from_port == 443 && aws_vpc_security_group_egress_rule.this["all"].ip_protocol == "-1" && aws_vpc_security_group_egress_rule.this["all"].from_port == null
    error_message = "Egress rules are separate resources with the given destination and ports."
  }
}

run "t3_event_sources_each_type" {
  command = plan

  variables {
    event_sources = {
      orders  = { arn = "arn:aws:sqs:us-east-1:111122223333:shop-dev-orders", report_batch_item_failures = true, maximum_concurrency = 5, batch_size = 20, maximum_batching_window_in_seconds = 2, filter_patterns = ["{\"body\":{\"kind\":[\"order\"]}}"], metrics = ["EventCount"] }
      refunds = { arn = "arn:aws:sqs:us-east-1:111122223333:shop-dev-refunds", kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/9b8a7c6d-5e4f-4a3b-8c2d-1e0f9a8b7c6d" }
      stream  = { arn = "arn:aws:dynamodb:us-east-1:111122223333:table/shop-dev-orders/stream/2026-12-01T00:00:00.000" }
      clicks  = { arn = "arn:aws:kinesis:us-east-1:111122223333:stream/shop-dev-clicks", starting_position = "AT_TIMESTAMP", starting_position_timestamp = "2026-12-01T00:00:00Z", parallelization_factor = 2 }
    }
    failure_destination = { arn = "arn:aws:sqs:us-east-1:111122223333:shop-dev-worker-dlq" }
  }

  assert {
    condition     = { for key, source in local.event_sources : key => source.type } == { orders = "sqs", refunds = "sqs", stream = "dynamodb", clicks = "kinesis" }
    error_message = "The source type is derived from the ARN."
  }

  assert {
    condition = { for statement in jsondecode(local.inline_policies["event_sources"]).Statement : statement.Sid => statement.Resource } == {
      Sourceorders        = "arn:aws:sqs:us-east-1:111122223333:shop-dev-orders"
      SourceordersKey     = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      Sourcerefunds       = "arn:aws:sqs:us-east-1:111122223333:shop-dev-refunds"
      SourcerefundsKey    = "arn:aws:kms:us-east-1:111122223333:key/9b8a7c6d-5e4f-4a3b-8c2d-1e0f9a8b7c6d"
      Sourcestream        = "arn:aws:dynamodb:us-east-1:111122223333:table/shop-dev-orders/stream/2026-12-01T00:00:00.000"
      Sourceclicks        = "arn:aws:kinesis:us-east-1:111122223333:stream/shop-dev-clicks"
      SourceclicksKey     = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      DynamodbListStreams = "*"
    }
    error_message = "Each statement names exactly its source ARN; SQS and Kinesis get kms:Decrypt on the default or override key; DynamoDB gets no key statement and ListStreams on *."
  }

  assert {
    condition     = { for statement in jsondecode(local.inline_policies["event_sources"]).Statement : statement.Sid => statement.Action if statement.Sid == "Sourceorders" } == { Sourceorders = ["sqs:ReceiveMessage", "sqs:DeleteMessage", "sqs:GetQueueAttributes"] }
    error_message = "SQS sources get ReceiveMessage, DeleteMessage and GetQueueAttributes."
  }

  assert {
    condition     = aws_lambda_event_source_mapping.this["stream"].maximum_retry_attempts == 5 && aws_lambda_event_source_mapping.this["stream"].maximum_record_age_in_seconds == 86400 && aws_lambda_event_source_mapping.this["stream"].bisect_batch_on_function_error == true && aws_lambda_event_source_mapping.this["stream"].starting_position == "TRIM_HORIZON"
    error_message = "Stream defaults: 5 retries, 86400 s, bisect on, TRIM_HORIZON."
  }

  assert {
    condition     = aws_lambda_event_source_mapping.this["stream"].destination_config[0].on_failure[0].destination_arn == "arn:aws:sqs:us-east-1:111122223333:shop-dev-worker-dlq" && aws_lambda_event_source_mapping.this["clicks"].destination_config[0].on_failure[0].destination_arn == "arn:aws:sqs:us-east-1:111122223333:shop-dev-worker-dlq"
    error_message = "Stream mappings send failed batches to failure_destination."
  }

  assert {
    condition     = length(aws_lambda_event_source_mapping.this["orders"].destination_config) == 0 && aws_lambda_event_source_mapping.this["orders"].starting_position == null && local.event_sources["orders"].maximum_retry_attempts == null && local.event_sources["orders"].bisect_batch_on_function_error == null
    error_message = "SQS mappings carry no destination and no stream settings."
  }

  assert {
    condition     = aws_lambda_event_source_mapping.this["orders"].scaling_config[0].maximum_concurrency == 5 && aws_lambda_event_source_mapping.this["orders"].function_response_types == toset(["ReportBatchItemFailures"]) && length(aws_lambda_event_source_mapping.this["orders"].filter_criteria[0].filter) == 1 && aws_lambda_event_source_mapping.this["orders"].metrics_config[0].metrics == toset(["EventCount"])
    error_message = "SQS settings: maximum concurrency, partial batch responses, filters and metrics."
  }

  assert {
    condition     = aws_lambda_event_source_mapping.this["clicks"].starting_position == "AT_TIMESTAMP" && aws_lambda_event_source_mapping.this["clicks"].starting_position_timestamp == "2026-12-01T00:00:00Z" && aws_lambda_event_source_mapping.this["clicks"].parallelization_factor == 2
    error_message = "Kinesis AT_TIMESTAMP and parallelization are passed through."
  }

  assert {
    condition     = alltrue([for mapping in values(aws_lambda_event_source_mapping.this) : mapping.kms_key_arn == var.kms_key_arn])
    error_message = "Every mapping encrypts its filter criteria with kms_key_arn."
  }
}

run "t3_dynamodb_source_key_when_set" {
  command = plan

  variables {
    event_sources = {
      stream = { arn = "arn:aws:dynamodb:us-east-1:111122223333:table/shop-dev-orders/stream/2026-12-01T00:00:00.000", kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/9b8a7c6d-5e4f-4a3b-8c2d-1e0f9a8b7c6d", on_failure_destination_arn = "arn:aws:sns:us-east-1:111122223333:shop-dev-stream-failures" }
    }
  }

  assert {
    condition     = contains([for statement in jsondecode(local.inline_policies["event_sources"]).Statement : statement.Sid], "SourcestreamKey")
    error_message = "A DynamoDB source gets kms:Decrypt only when its kms_key_arn is set."
  }

  assert {
    condition     = jsondecode(local.inline_policies["failure_destination"]).Statement[0].Sid == "FailureTopics" && jsondecode(local.inline_policies["failure_destination"]).Statement[0].Resource == ["arn:aws:sns:us-east-1:111122223333:shop-dev-stream-failures"]
    error_message = "A stream on_failure_destination_arn override gets publish permission."
  }
}

run "t4_failure_destination_sqs" {
  command = plan

  variables {
    failure_destination = { arn = "arn:aws:sqs:us-east-1:111122223333:shop-dev-worker-dlq" }
  }

  assert {
    condition = { for statement in jsondecode(local.inline_policies["failure_destination"]).Statement : statement.Sid => [statement.Action, statement.Resource] } == {
      FailureQueues         = [["sqs:SendMessage"], ["arn:aws:sqs:us-east-1:111122223333:shop-dev-worker-dlq"]]
      FailureDestinationKey = [["kms:GenerateDataKey", "kms:Decrypt"], "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"]
    }
    error_message = "An SQS failure destination gets sqs:SendMessage and the key actions."
  }

  assert {
    condition     = alltrue([for config in values(aws_lambda_function_event_invoke_config.this) : config.destination_config[0].on_failure[0].destination == "arn:aws:sqs:us-east-1:111122223333:shop-dev-worker-dlq" && length(config.destination_config[0].on_success) == 0])
    error_message = "Both invoke configs (latest and alias) send failures to the destination."
  }
}

run "t4_failure_destination_sns" {
  command = plan

  variables {
    failure_destination = { arn = "arn:aws:sns:us-east-1:111122223333:shop-dev-failures", kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/9b8a7c6d-5e4f-4a3b-8c2d-1e0f9a8b7c6d" }
  }

  assert {
    condition = { for statement in jsondecode(local.inline_policies["failure_destination"]).Statement : statement.Sid => [statement.Action, statement.Resource] } == {
      FailureTopics         = [["sns:Publish"], ["arn:aws:sns:us-east-1:111122223333:shop-dev-failures"]]
      FailureDestinationKey = [["kms:GenerateDataKey", "kms:Decrypt"], "arn:aws:kms:us-east-1:111122223333:key/9b8a7c6d-5e4f-4a3b-8c2d-1e0f9a8b7c6d"]
    }
    error_message = "An SNS failure destination gets sns:Publish and the key actions on its own key."
  }
}

run "t4_success_destination_sqs" {
  command = plan

  variables {
    async_invoke = { on_success_arn = "arn:aws:sqs:us-east-1:111122223333:shop-dev-results" }
  }

  assert {
    condition     = jsondecode(local.inline_policies["async_success"]).Statement[0].Action == ["sqs:SendMessage"] && jsondecode(local.inline_policies["async_success"]).Statement[1].Sid == "SuccessDestinationKey"
    error_message = "An SQS success destination gets sqs:SendMessage and the key actions."
  }

  assert {
    condition     = aws_lambda_function_event_invoke_config.this["alias"].destination_config[0].on_success[0].destination == "arn:aws:sqs:us-east-1:111122223333:shop-dev-results" && length(aws_lambda_function_event_invoke_config.this["alias"].destination_config[0].on_failure) == 0
    error_message = "The success destination is set without a failure destination."
  }
}

run "t4_success_destination_sns" {
  command = plan

  variables {
    async_invoke = { on_success_arn = "arn:aws:sns:us-east-1:111122223333:shop-dev-results" }
  }

  assert {
    condition     = jsondecode(local.inline_policies["async_success"]).Statement[0].Action == ["sns:Publish"]
    error_message = "An SNS success destination gets sns:Publish."
  }
}

run "t4_success_destination_lambda" {
  command = plan

  variables {
    async_invoke = { on_success_arn = "arn:aws:lambda:us-east-1:111122223333:function:shop-dev-audit" }
  }

  assert {
    condition     = jsondecode(local.inline_policies["async_success"]).Statement[0].Action == ["lambda:InvokeFunction"] && length(jsondecode(local.inline_policies["async_success"]).Statement) == 1
    error_message = "A Lambda success destination gets lambda:InvokeFunction and no key statement."
  }
}

run "t4_success_destination_event_bus" {
  command = plan

  variables {
    async_invoke = { on_success_arn = "arn:aws:events:us-east-1:111122223333:event-bus/shop-dev" }
  }

  assert {
    condition     = jsondecode(local.inline_policies["async_success"]).Statement[0].Action == ["events:PutEvents"] && jsondecode(local.inline_policies["async_success"]).Statement[0].Resource == "arn:aws:events:us-east-1:111122223333:event-bus/shop-dev"
    error_message = "An EventBridge bus success destination gets events:PutEvents on the bus."
  }
}

run "t4_no_alias" {
  command = apply

  variables {
    alias         = { create = false }
    event_sources = { orders = { arn = "arn:aws:sqs:us-east-1:111122223333:shop-dev-orders" } }
    invokers      = { topic = { principal = "sns.amazonaws.com", source_arn = "arn:aws:sns:us-east-1:111122223333:shop-dev-alerts" } }
  }

  assert {
    condition     = toset(keys(aws_lambda_function_event_invoke_config.this)) == toset(["latest"]) && output.alias_arn == null && output.invoke_arn == aws_lambda_function.this.invoke_arn
    error_message = "Without an alias there is one invoke config, alias_arn is null and invoke_arn is the function's."
  }

  assert {
    condition     = aws_lambda_event_source_mapping.this["orders"].function_name == aws_lambda_function.this.arn && aws_lambda_permission.invoker["topic"].qualifier == null
    error_message = "Without an alias the mapping and permissions target the function."
  }
}

run "t5_alias_provisioned_concurrency" {
  command = plan

  variables {
    function                = { reserved_concurrent_executions = 10 }
    provisioned_concurrency = { executions = 5 }
    alias                   = { description = "Stable target", additional_version_weights = { "1" = 0.1 } }
  }

  assert {
    condition     = length(aws_lambda_provisioned_concurrency_config.this) == 1 && aws_lambda_provisioned_concurrency_config.this[0].provisioned_concurrent_executions == 5 && aws_lambda_provisioned_concurrency_config.this[0].qualifier == "live"
    error_message = "Fixed provisioned concurrency is configured on the alias."
  }

  assert {
    condition     = aws_lambda_alias.this[0].routing_config[0].additional_version_weights == tomap({ "1" = 0.1 }) && aws_lambda_alias.this[0].description == "Stable target"
    error_message = "Alias routing weights and description are passed through."
  }
}

run "t6_function_url_aws_iam" {
  command = plan

  variables {
    function_url = {
      create       = true
      invoker_arns = ["111122223333", "arn:aws:iam::111122223333:role/shop-dev-frontend"]
      cors         = { allow_origins = ["https://shop.example.com"], allow_methods = ["GET", "POST"], max_age = 600 }
    }
  }

  assert {
    condition     = length(aws_lambda_function_url.this) == 1 && aws_lambda_function_url.this[0].authorization_type == "AWS_IAM" && aws_lambda_function_url.this[0].qualifier == "live" && aws_lambda_function_url.this[0].invoke_mode == "BUFFERED" && aws_lambda_function_url.this[0].cors[0].max_age == 600
    error_message = "The URL uses AWS_IAM on the alias."
  }

  assert {
    condition     = length(aws_lambda_permission.function_url) == 4 && length([for permission in values(aws_lambda_permission.function_url) : permission if permission.action == "lambda:InvokeFunctionUrl" && permission.function_url_auth_type == "AWS_IAM" && permission.invoked_via_function_url == null]) == 2 && length([for permission in values(aws_lambda_permission.function_url) : permission if permission.action == "lambda:InvokeFunction" && permission.invoked_via_function_url == true && permission.function_url_auth_type == null]) == 2
    error_message = "Each invoker gets lambda:InvokeFunctionUrl (auth type AWS_IAM) and lambda:InvokeFunction through the URL."
  }

  assert {
    condition     = toset([for permission in values(aws_lambda_permission.function_url) : permission.principal]) == toset(["111122223333", "arn:aws:iam::111122223333:role/shop-dev-frontend"]) && alltrue([for permission in values(aws_lambda_permission.function_url) : permission.qualifier == "live"])
    error_message = "The URL permissions name the invokers on the alias."
  }
}

run "t6_function_url_public" {
  command = plan

  variables {
    function_url = { create = true, authorization_type = "NONE", invoke_mode = "RESPONSE_STREAM" }
  }

  assert {
    condition     = aws_lambda_function_url.this[0].authorization_type == "NONE" && toset(keys(aws_lambda_permission.function_url)) == toset(["invoke-public", "url-public"])
    error_message = "NONE creates the two public statements."
  }

  assert {
    condition     = aws_lambda_permission.function_url["url-public"].principal == "*" && aws_lambda_permission.function_url["url-public"].function_url_auth_type == "NONE" && aws_lambda_permission.function_url["invoke-public"].invoked_via_function_url == true
    error_message = "The public statements allow * through the URL only."
  }
}

run "t7_invokers" {
  command = plan

  variables {
    invokers = {
      topic   = { principal = "sns.amazonaws.com", source_arn = "arn:aws:sns:us-east-1:111122223333:shop-dev-alerts" }
      rule    = { principal = "events.amazonaws.com", source_arn = "arn:aws:events:us-east-1:111122223333:rule/shop-dev-nightly" }
      uploads = { principal = "s3.amazonaws.com", source_arn = "arn:aws:s3:::shop-dev-uploads", source_account = "111122223333" }
      logs    = { principal = "logs.us-east-1.amazonaws.com", source_arn = "arn:aws:logs:us-east-1:111122223333:log-group:/shop/dev/app:*" }
      partner = { principal = "arn:aws:iam::111122223333:role/shop-dev-partner" }
    }
  }

  assert {
    condition     = alltrue([for permission in values(aws_lambda_permission.invoker) : permission.action == "lambda:InvokeFunction" && permission.qualifier == "live"])
    error_message = "Invoker permissions allow lambda:InvokeFunction on the alias."
  }

  assert {
    condition     = aws_lambda_permission.invoker["uploads"].source_account == "111122223333" && aws_lambda_permission.invoker["uploads"].source_arn == "arn:aws:s3:::shop-dev-uploads" && aws_lambda_permission.invoker["logs"].principal == "logs.us-east-1.amazonaws.com" && aws_lambda_permission.invoker["topic"].statement_id == "topic"
    error_message = "Principals, sources and statement IDs are passed through."
  }
}

run "t8_durable" {
  command = plan

  variables {
    function = { durable = { execution_timeout = 86400 } }
  }

  assert {
    condition     = aws_lambda_function.this.durable_config[0].kms_key_arn == var.kms_key_arn && aws_lambda_function.this.durable_config[0].retention_period == 14 && aws_lambda_function.this.durable_config[0].execution_timeout == 86400
    error_message = "Durable state is encrypted with kms_key_arn; retention defaults to 14 days."
  }

  assert {
    condition     = jsondecode(local.inline_policies["durable"]).Statement[0].Resource == "arn:aws:lambda:us-east-1:111122223333:function:shop-dev-worker:*"
    error_message = "The durable policy is scoped to <function ARN>:*."
  }
}

run "t8_capacity_provider" {
  command = plan

  variables {
    function = { memory_size = 4096, timeout = 3600 }
    capacity_provider = {
      arn                                       = "arn:aws:lambda:us-east-1:111122223333:capacity-provider:shop-dev-fleet"
      execution_environment_memory_gib_per_vcpu = 4
      scaling                                   = { min_execution_environments = 1, max_execution_environments = 4 }
    }
  }

  assert {
    condition     = aws_lambda_function.this.capacity_provider_config[0].lambda_managed_instances_capacity_provider_config[0].capacity_provider_arn == "arn:aws:lambda:us-east-1:111122223333:capacity-provider:shop-dev-fleet" && length(aws_lambda_function.this.vpc_config) == 0 && aws_lambda_function.this.publish_to == "LATEST_PUBLISHED"
    error_message = "A capacity provider sets capacity_provider_config and publish_to, and no vpc_config."
  }

  assert {
    condition     = length(aws_lambda_function_scaling_config.this) == 1 && aws_lambda_function_scaling_config.this[0].qualifier == "$LATEST.PUBLISHED" && aws_lambda_function_scaling_config.this[0].function_scaling_config[0].max_execution_environments == 4
    error_message = "capacity_provider.scaling creates the scaling config on $LATEST.PUBLISHED."
  }
}

run "t8_runtime_management_manual" {
  command = plan

  variables {
    function = { runtime_management = { update_runtime_on = "Manual", runtime_version_arn = "arn:aws:lambda:us-east-1::runtime:bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb" } }
  }

  assert {
    condition     = aws_lambda_runtime_management_config.this[0].update_runtime_on == "Manual" && aws_lambda_runtime_management_config.this[0].runtime_version_arn != null
    error_message = "Runtime management is passed through."
  }
}

run "t9_role_identity" {
  command = apply

  assert {
    condition     = terraform_data.role_identity.input == module.role.unique_id && terraform_data.role_identity.input == "AROAEXAMPLEROLEID0001"
    error_message = "terraform_data.role_identity follows the role child's unique_id, which re-creates the function when the role is re-created."
  }
}

# ---------------------------------------------------------------------------------------------
# Negative runs (each rule fails on its owner; "# expect:" is the error text the rule prints)
# ---------------------------------------------------------------------------------------------

# V01
# expect: application is "shop app"
run "v01_application_characters" {
  command = plan

  variables {
    application = "shop app"
  }

  expect_failures = [var.application]
}

# V01
# expect: name is "work.er"
run "v01_name_characters" {
  command = plan

  variables {
    name = "work.er"
  }

  expect_failures = [var.name]
}

# V01 B4
# expect: environment is "qa"
run "v01_environment_qa" {
  command = plan

  variables {
    environment = "qa"
  }

  expect_failures = [var.environment]
}

# V02 B5
# expect: is 65 characters
run "v02_rendered_name_65" {
  command = plan

  variables {
    name = "nnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnn"
  }

  expect_failures = [var.name]
}

# V03
# expect: tags has 47 entries
run "v03_tags_47" {
  command = plan

  variables {
    tags = { for index in range(47) : "key${index}" => "value" }
  }

  expect_failures = [var.tags]
}

# V04
# expect: sets 0 sources
run "v04_no_package_source" {
  command = plan

  variables {
    package = { runtime = "python3.13", handler = "app.handler" }
  }

  expect_failures = [var.package]
}

# V04
# expect: sets 2 sources
run "v04_two_package_sources" {
  command = plan

  variables {
    package = { filename = "worker.zip", s3_bucket = "shop-artifacts", s3_key = "worker.zip", runtime = "python3.13", handler = "app.handler" }
  }

  expect_failures = [var.package]
}

# V05
# expect: s3_bucket and s3_key together
run "v05_key_without_bucket" {
  command = plan

  variables {
    package = { filename = "worker.zip", s3_key = "worker.zip", runtime = "python3.13", handler = "app.handler" }
  }

  expect_failures = [var.package]
}

# V05
# expect: s3_object_version only with s3_bucket
run "v05_version_without_bucket" {
  command = plan

  variables {
    package = { filename = "worker.zip", s3_object_version = "3", runtime = "python3.13", handler = "app.handler" }
  }

  expect_failures = [var.package]
}

# V06
# expect: is a Zip package with runtime
run "v06_zip_without_handler" {
  command = plan

  variables {
    package = { s3_bucket = "shop-artifacts", s3_key = "worker.zip", runtime = "python3.13" }
  }

  expect_failures = [var.package]
}

# V06
# expect: is a Image package with runtime
run "v06_image_with_runtime" {
  command = plan

  variables {
    package = { image_uri = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/worker@sha256:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa", runtime = "python3.13" }
  }

  expect_failures = [var.package]
}

# V07
# expect: image_config without image_uri
run "v07_image_config_on_zip" {
  command = plan

  variables {
    package = { s3_bucket = "shop-artifacts", s3_key = "worker.zip", runtime = "python3.13", handler = "app.handler", image_config = { command = ["app.handler"] } }
  }

  expect_failures = [var.package]
}

# V07
# expect: source_code_hash with image_uri
run "v07_source_code_hash_on_image" {
  command = plan

  variables {
    package = { image_uri = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/worker@sha256:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa", source_code_hash = "abc=" }
  }

  expect_failures = [var.package]
}

# V08
# expect: private Amazon ECR image URI
run "v08_non_ecr_image" {
  command = plan

  variables {
    package = { image_uri = "docker.io/library/python:3.13" }
  }

  expect_failures = [var.package]
}

# V09
# expect: is in Region eu-west-1
run "v09_image_other_region" {
  command = plan

  variables {
    package = { image_uri = "111122223333.dkr.ecr.eu-west-1.amazonaws.com/shop/worker:1.0" }
  }

  expect_failures = [aws_lambda_function.this]
}

# V10
# expect: function.memory_size is 127
run "v10_memory_127" {
  command = plan

  variables {
    function = { memory_size = 127 }
  }

  expect_failures = [var.function]
}

# V10
# expect: function.memory_size is 10241
run "v10_memory_10241_without_provider" {
  command = plan

  variables {
    function = { memory_size = 10241 }
  }

  expect_failures = [var.function]
}

# V10
# expect: 2048 to 32768 (with capacity_provider)
run "v10_memory_2047_with_provider" {
  command = plan

  variables {
    function          = { memory_size = 2047 }
    capacity_provider = { arn = "arn:aws:lambda:us-east-1:111122223333:capacity-provider:shop-dev-fleet" }
  }

  expect_failures = [var.function]
}

# V11
# expect: function.timeout is 0
run "v11_timeout_0" {
  command = plan

  variables {
    function = { timeout = 0 }
  }

  expect_failures = [var.function]
}

# V11
# expect: function.timeout is 1801
run "v11_timeout_1801_without_provider" {
  command = plan

  variables {
    function = { timeout = 1801 }
  }

  expect_failures = [var.function]
}

# V12
# expect: function.ephemeral_storage_mb is 511
run "v12_ephemeral_storage_511" {
  command = plan

  variables {
    function = { ephemeral_storage_mb = 511 }
  }

  expect_failures = [var.function]
}

# V12
# expect: function.ephemeral_storage_mb is 10241
run "v12_ephemeral_storage_10241" {
  command = plan

  variables {
    function = { ephemeral_storage_mb = 10241 }
  }

  expect_failures = [var.function]
}

# V13
# expect: function.architecture is "arm"
run "v13_architecture" {
  command = plan

  variables {
    function = { architecture = "arm" }
  }

  expect_failures = [var.function]
}

# V14
# expect: function.layers has 6 entries
run "v14_six_layers" {
  command = plan

  variables {
    function = { layers = [for index in range(6) : "arn:aws:lambda:us-east-1:111122223333:layer:shared:${index + 1}"] }
  }

  expect_failures = [var.function]
}

# V14 B7
# expect: function.layers has 1 entries
run "v14_layer_not_version_arn" {
  command = plan

  variables {
    function = { layers = ["arn:aws:lambda:us-east-1:111122223333:function:shop-dev-audit"] }
  }

  expect_failures = [var.function]
}

# V15
# expect: ["AWS_REGION"] are invalid
run "v15_reserved_environment_key" {
  command = plan

  variables {
    function = { environment_variables = { AWS_REGION = "us-east-1" } }
  }

  expect_failures = [var.function]
}

# V15
# expect: ["A"] are invalid
run "v15_one_character_key" {
  command = plan

  variables {
    function = { environment_variables = { A = "x" } }
  }

  expect_failures = [var.function]
}

# V15
# expect: total 4107 characters
run "v15_over_4096" {
  command = plan

  variables {
    function = { environment_variables = { PAYLOAD = format("%04100d", 0) } }
  }

  expect_failures = [var.function]
}

# V16
# expect: reserved_concurrent_executions is -2
run "v16_reserved_concurrency" {
  command = plan

  variables {
    function = { reserved_concurrent_executions = -2 }
  }

  expect_failures = [var.function]
}

# V17
# expect: tracing_mode is "On"
run "v17_tracing_mode" {
  command = plan

  variables {
    function = { tracing_mode = "On" }
  }

  expect_failures = [var.function]
}

# V17
# expect: recursive_loop is "Deny"
run "v17_recursive_loop" {
  command = plan

  variables {
    function = { recursive_loop = "Deny" }
  }

  expect_failures = [var.function]
}

# V18
# expect: snap_start = true with runtime = nodejs22.x
run "v18_snap_start_node_runtime" {
  command = plan

  variables {
    package  = { s3_bucket = "shop-artifacts", s3_key = "worker.zip", runtime = "nodejs22.x", handler = "index.handler" }
    function = { snap_start = true }
  }

  expect_failures = [var.function]
}

# V18 V44
# expect: with function.snap_start = true
run "v18_snap_start_provisioned_concurrency" {
  command = plan

  variables {
    function                = { snap_start = true }
    provisioned_concurrency = { executions = 2 }
  }

  expect_failures = [var.provisioned_concurrency]
}

# V18
# expect: ephemeral_storage_mb = 1024
run "v18_snap_start_ephemeral_storage" {
  command = plan

  variables {
    function = { snap_start = true, ephemeral_storage_mb = 1024 }
  }

  expect_failures = [var.function]
}

# V18
# expect: ephemeral_storage_mb = 1024
run "v18_snap_start_image_ephemeral_storage" {
  command = plan

  variables {
    package  = { image_uri = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/worker@sha256:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa" }
    function = { snap_start = true, ephemeral_storage_mb = 1024 }
  }

  expect_failures = [var.function]
}

# V18 V21
# expect: file_system = set
run "v18_snap_start_file_system" {
  command = plan

  variables {
    function = { snap_start = true, file_system = { access_point_arn = "arn:aws:elasticfilesystem:us-east-1:111122223333:access-point/fsap-0123456789abcdef0", local_mount_path = "/mnt/data" } }
    network  = { vpc_id = "vpc-0123456789abcdef0", subnet_ids = ["subnet-0aaaaaaaaaaaaaaaa", "subnet-0bbbbbbbbbbbbbbbb"] }
  }

  expect_failures = [var.function]
}

# V19
# expect: function.durable is
run "v19_durable_execution_timeout" {
  command = plan

  variables {
    function = { durable = { execution_timeout = 0 } }
  }

  expect_failures = [var.function]
}

# V19
# expect: "retention_period":91
run "v19_durable_retention" {
  command = plan

  variables {
    function = { durable = { execution_timeout = 3600, retention_period = 91 } }
  }

  expect_failures = [var.function]
}

# V20
# expect: "update_runtime_on":"Never"
run "v20_update_runtime_on" {
  command = plan

  variables {
    function = { runtime_management = { update_runtime_on = "Never" } }
  }

  expect_failures = [var.function]
}

# V20
# expect: runtime_version_arn set exactly when update_runtime_on = Manual
run "v20_manual_without_version" {
  command = plan

  variables {
    function = { runtime_management = { update_runtime_on = "Manual" } }
  }

  expect_failures = [var.function]
}

# V20
# expect: runtime_version_arn set exactly when update_runtime_on = Manual
run "v20_version_without_manual" {
  command = plan

  variables {
    function = { runtime_management = { runtime_version_arn = "arn:aws:lambda:us-east-1::runtime:bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb" } }
  }

  expect_failures = [var.function]
}

# V20
# expect: for a Image package
run "v20_runtime_management_on_image" {
  command = plan

  variables {
    package  = { image_uri = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/worker@sha256:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa" }
    function = { runtime_management = { update_runtime_on = "FunctionUpdate" } }
  }

  expect_failures = [var.function]
}

# V20 B7
# expect: a runtime version ARN
run "v20_runtime_version_arn_shape" {
  command = plan

  variables {
    function = { runtime_management = { update_runtime_on = "Manual", runtime_version_arn = "arn:aws:lambda:us-east-1:111122223333:layer:shared:1" } }
  }

  expect_failures = [var.function]
}

# V21
# expect: local_mount_path matching
run "v21_mount_path" {
  command = plan

  variables {
    function = { file_system = { access_point_arn = "arn:aws:elasticfilesystem:us-east-1:111122223333:access-point/fsap-0123456789abcdef0", local_mount_path = "/data" } }
    network  = { vpc_id = "vpc-0123456789abcdef0", subnet_ids = ["subnet-0aaaaaaaaaaaaaaaa", "subnet-0bbbbbbbbbbbbbbbb"] }
  }

  expect_failures = [var.function]
}

# V21
# expect: with network null
run "v21_file_system_without_network" {
  command = plan

  variables {
    function = { file_system = { access_point_arn = "arn:aws:elasticfilesystem:us-east-1:111122223333:access-point/fsap-0123456789abcdef0", local_mount_path = "/mnt/data" } }
  }

  expect_failures = [var.function]
}

# V21 B7
# expect: an EFS access point ARN
run "v21_access_point_arn_shape" {
  command = plan

  variables {
    function = { file_system = { access_point_arn = "arn:aws:elasticfilesystem:us-east-1:111122223333:file-system/fs-0123456789abcdef0", local_mount_path = "/mnt/data" } }
    network  = { vpc_id = "vpc-0123456789abcdef0", subnet_ids = ["subnet-0aaaaaaaaaaaaaaaa", "subnet-0bbbbbbbbbbbbbbbb"] }
  }

  expect_failures = [var.function]
}

# V22
# expect: network.vpc_id is "vpc1"
run "v22_vpc_id" {
  command = plan

  variables {
    network = { vpc_id = "vpc1", subnet_ids = ["subnet-0aaaaaaaaaaaaaaaa", "subnet-0bbbbbbbbbbbbbbbb"] }
  }

  expect_failures = [var.network]
}

# V22
# expect: 1 to 16 distinct subnet IDs
run "v22_no_subnets" {
  command = plan

  variables {
    network = { vpc_id = "vpc-0123456789abcdef0", subnet_ids = [] }
  }

  expect_failures = [var.network]
}

# V22
# expect: 1 to 16 distinct subnet IDs
run "v22_subnet_id" {
  command = plan

  variables {
    network = { vpc_id = "vpc-0123456789abcdef0", subnet_ids = ["sn-1", "subnet-0bbbbbbbbbbbbbbbb"] }
  }

  expect_failures = [var.network]
}

# V22
# expect: network.additional_security_group_ids is ["group"]
run "v22_security_group_id" {
  command = plan

  variables {
    network = { vpc_id = "vpc-0123456789abcdef0", subnet_ids = ["subnet-0aaaaaaaaaaaaaaaa", "subnet-0bbbbbbbbbbbbbbbb"], additional_security_group_ids = ["group"] }
  }

  expect_failures = [var.network]
}

# V22
# expect: do not set exactly one destination
run "v22_two_destinations" {
  command = plan

  variables {
    network = { vpc_id = "vpc-0123456789abcdef0", subnet_ids = ["subnet-0aaaaaaaaaaaaaaaa", "subnet-0bbbbbbbbbbbbbbbb"], egress_rules = { https = { from_port = 443, to_port = 443, cidr_ipv4 = "10.0.0.0/16", prefix_list_id = "pl-0123456789abcdef0" } } }
  }

  expect_failures = [var.network]
}

# V22
# expect: have invalid ports
run "v22_missing_ports" {
  command = plan

  variables {
    network = { vpc_id = "vpc-0123456789abcdef0", subnet_ids = ["subnet-0aaaaaaaaaaaaaaaa", "subnet-0bbbbbbbbbbbbbbbb"], egress_rules = { https = { cidr_ipv4 = "10.0.0.0/16" } } }
  }

  expect_failures = [var.network]
}

# V22
# expect: have an invalid destination
run "v22_invalid_cidr" {
  command = plan

  variables {
    network = { vpc_id = "vpc-0123456789abcdef0", subnet_ids = ["subnet-0aaaaaaaaaaaaaaaa", "subnet-0bbbbbbbbbbbbbbbb"], egress_rules = { https = { from_port = 443, to_port = 443, cidr_ipv4 = "10.0.0.300/16" } } }
  }

  expect_failures = [var.network]
}

# V23
# expect: not in network.vpc_id
run "v23_subnet_other_vpc" {
  command = plan

  variables {
    network = { vpc_id = "vpc-0123456789abcdef0", subnet_ids = ["subnet-0aaaaaaaaaaaaaaaa", "subnet-0bbbbbbbbbbbbbbbb"] }
  }

  override_data {
    target = data.aws_subnet.network["0"]
    values = {
      vpc_id            = "vpc-0fedcba9876543210"
      availability_zone = "us-east-1a"
      ipv6_cidr_block   = ""
      ipv6_native       = false
    }
  }

  expect_failures = [data.aws_subnet.network]
}

# V24
# expect: span 1 Availability Zone(s)
run "v24_one_availability_zone" {
  command = plan

  variables {
    network = { vpc_id = "vpc-0123456789abcdef0", subnet_ids = ["subnet-0aaaaaaaaaaaaaaaa", "subnet-0bbbbbbbbbbbbbbbb"] }
  }

  override_data {
    target = data.aws_subnet.network["1"]
    values = {
      vpc_id            = "vpc-0123456789abcdef0"
      availability_zone = "us-east-1a"
      ipv6_cidr_block   = ""
      ipv6_native       = false
    }
  }

  expect_failures = [aws_lambda_function.this]
}

# V25
# expect: is not dual-stack
run "v25_ipv6_not_dual_stack" {
  command = plan

  variables {
    network = { vpc_id = "vpc-0123456789abcdef0", subnet_ids = ["subnet-0aaaaaaaaaaaaaaaa", "subnet-0bbbbbbbbbbbbbbbb"], ipv6_allowed_for_dual_stack = true }
  }

  expect_failures = [data.aws_subnet.network]
}

# V26
# expect: capacity_provider and network are both set
run "v26_network_and_capacity_provider" {
  command = plan

  variables {
    function          = { memory_size = 2048 }
    network           = { vpc_id = "vpc-0123456789abcdef0", subnet_ids = ["subnet-0aaaaaaaaaaaaaaaa", "subnet-0bbbbbbbbbbbbbbbb"] }
    capacity_provider = { arn = "arn:aws:lambda:us-east-1:111122223333:capacity-provider:shop-dev-fleet" }
  }

  expect_failures = [var.capacity_provider]
}

# V27
# expect: would start with sg-
run "v27_security_group_name_sg_prefix" {
  command = plan

  variables {
    application = "sg-shop"
    network     = { vpc_id = "vpc-0123456789abcdef0", subnet_ids = ["subnet-0aaaaaaaaaaaaaaaa", "subnet-0bbbbbbbbbbbbbbbb"] }
  }

  expect_failures = [var.application]
}

# V28 B7
# expect: a Lambda capacity provider ARN
run "v28_capacity_provider_arn" {
  command = plan

  variables {
    function          = { memory_size = 2048 }
    capacity_provider = { arn = "arn:aws:lambda:us-east-1:111122223333:function:shop-dev-fleet" }
  }

  expect_failures = [var.capacity_provider]
}

# V28
# expect: 0 <= min_execution_environments <= max_execution_environments
run "v28_capacity_provider_scaling" {
  command = plan

  variables {
    function          = { memory_size = 2048 }
    capacity_provider = { arn = "arn:aws:lambda:us-east-1:111122223333:capacity-provider:shop-dev-fleet", scaling = { min_execution_environments = 5, max_execution_environments = 2 } }
  }

  expect_failures = [var.capacity_provider]
}

# V29
# expect: logging.retention_in_days is 8
run "v29_retention_8" {
  command = plan

  variables {
    logging = { retention_in_days = 8 }
  }

  expect_failures = [var.logging]
}

# V29
# expect: levels only with JSON
run "v29_levels_with_text" {
  command = plan

  variables {
    logging = { log_format = "Text", application_log_level = "INFO" }
  }

  expect_failures = [var.logging]
}

# V29
# expect: logging.log_group_class is "DELIVERY"
run "v29_log_group_class" {
  command = plan

  variables {
    logging = { log_group_class = "DELIVERY" }
  }

  expect_failures = [var.logging]
}

# V29
# expect: system_log_level DEBUG, INFO or WARN
run "v29_system_log_level" {
  command = plan

  variables {
    logging = { system_log_level = "ERROR" }
  }

  expect_failures = [var.logging]
}

# V30 B7
# expect: {"alerts":"arn:aws:sns:us-east-1:111122223333:shop-dev-alerts"}
run "v30_wrong_arn_names_key" {
  command = plan

  variables {
    event_sources = { alerts = { arn = "arn:aws:sns:us-east-1:111122223333:shop-dev-alerts" } }
  }

  expect_failures = [var.event_sources]
}

# V30
# expect: ["Orders_1"] are invalid
run "v30_invalid_key" {
  command = plan

  variables {
    event_sources = { Orders_1 = { arn = "arn:aws:sqs:us-east-1:111122223333:shop-dev-orders" } }
  }

  expect_failures = [var.event_sources]
}

# V31
# expect: set fields of another source type
run "v31_stream_field_on_sqs" {
  command = plan

  variables {
    event_sources = { orders = { arn = "arn:aws:sqs:us-east-1:111122223333:shop-dev-orders", starting_position = "LATEST" } }
  }

  expect_failures = [var.event_sources]
}

# V31
# expect: set fields of another source type
run "v31_on_failure_destination_on_sqs" {
  command = plan

  variables {
    event_sources = { orders = { arn = "arn:aws:sqs:us-east-1:111122223333:shop-dev-orders", on_failure_destination_arn = "arn:aws:sqs:us-east-1:111122223333:shop-dev-worker-dlq" } }
  }

  expect_failures = [var.event_sources]
}

# V31
# expect: set fields of another source type
run "v31_maximum_concurrency_on_stream" {
  command = plan

  variables {
    event_sources = { clicks = { arn = "arn:aws:kinesis:us-east-1:111122223333:stream/shop-dev-clicks", maximum_concurrency = 5 } }
  }

  expect_failures = [var.event_sources]
}

# V32
# expect: SQS event_sources
run "v32_fifo_batch_11" {
  command = plan

  variables {
    event_sources = { orders = { arn = "arn:aws:sqs:us-east-1:111122223333:shop-dev-orders.fifo", batch_size = 11 } }
  }

  expect_failures = [var.event_sources]
}

# V32
# expect: SQS event_sources
run "v32_fifo_window_5" {
  command = plan

  variables {
    event_sources = { orders = { arn = "arn:aws:sqs:us-east-1:111122223333:shop-dev-orders.fifo", maximum_batching_window_in_seconds = 5 } }
  }

  expect_failures = [var.event_sources]
}

# V32
# expect: SQS event_sources
run "v32_standard_batch_10001" {
  command = plan

  variables {
    event_sources = { orders = { arn = "arn:aws:sqs:us-east-1:111122223333:shop-dev-orders", batch_size = 10001, maximum_batching_window_in_seconds = 1 } }
  }

  expect_failures = [var.event_sources]
}

# V32
# expect: SQS event_sources
run "v32_batch_11_window_0" {
  command = plan

  variables {
    event_sources = { orders = { arn = "arn:aws:sqs:us-east-1:111122223333:shop-dev-orders", batch_size = 11, maximum_batching_window_in_seconds = 0 } }
  }

  expect_failures = [var.event_sources]
}

# V33
# expect: Stream event_sources
run "v33_stream_batch_10001" {
  command = plan

  variables {
    event_sources = { clicks = { arn = "arn:aws:kinesis:us-east-1:111122223333:stream/shop-dev-clicks", batch_size = 10001 } }
  }

  expect_failures = [var.event_sources]
}

# V33
# expect: Stream event_sources
run "v33_stream_window_301" {
  command = plan

  variables {
    event_sources = { orders = { arn = "arn:aws:dynamodb:us-east-1:111122223333:table/shop-dev-orders/stream/2026-12-01T00:00:00.000", maximum_batching_window_in_seconds = 301 } }
  }

  expect_failures = [var.event_sources]
}

# V34
# expect: have invalid filter_patterns
run "v34_six_filters" {
  command = plan

  variables {
    event_sources = { orders = { arn = "arn:aws:sqs:us-east-1:111122223333:shop-dev-orders", filter_patterns = [for index in range(6) : jsonencode({ body = { kind = ["k${index}"] } })] } }
  }

  expect_failures = [var.event_sources]
}

# V34
# expect: have invalid filter_patterns
run "v34_invalid_json" {
  command = plan

  variables {
    event_sources = { orders = { arn = "arn:aws:sqs:us-east-1:111122223333:shop-dev-orders", filter_patterns = ["{body"] } }
  }

  expect_failures = [var.event_sources]
}

# V35
# expect: set maximum_concurrency
run "v35_maximum_concurrency_1" {
  command = plan

  variables {
    event_sources = { orders = { arn = "arn:aws:sqs:us-east-1:111122223333:shop-dev-orders", maximum_concurrency = 1 } }
  }

  expect_failures = [var.event_sources]
}

# V36
# expect: have out-of-range stream settings
run "v36_parallelization_factor_11" {
  command = plan

  variables {
    event_sources = { clicks = { arn = "arn:aws:kinesis:us-east-1:111122223333:stream/shop-dev-clicks", parallelization_factor = 11 } }
  }

  expect_failures = [var.event_sources]
}

# V36
# expect: have out-of-range stream settings
run "v36_tumbling_window_901" {
  command = plan

  variables {
    event_sources = { clicks = { arn = "arn:aws:kinesis:us-east-1:111122223333:stream/shop-dev-clicks", tumbling_window_in_seconds = 901 } }
  }

  expect_failures = [var.event_sources]
}

# V36
# expect: have out-of-range stream settings
run "v36_retry_attempts_minus_2" {
  command = plan

  variables {
    event_sources = { clicks = { arn = "arn:aws:kinesis:us-east-1:111122223333:stream/shop-dev-clicks", maximum_retry_attempts = -2 } }
  }

  expect_failures = [var.event_sources]
}

# V36
# expect: have out-of-range stream settings
run "v36_record_age_59" {
  command = plan

  variables {
    event_sources = { clicks = { arn = "arn:aws:kinesis:us-east-1:111122223333:stream/shop-dev-clicks", maximum_record_age_in_seconds = 59 } }
  }

  expect_failures = [var.event_sources]
}

# V37
# expect: have an invalid starting position
run "v37_starting_position_value" {
  command = plan

  variables {
    event_sources = { clicks = { arn = "arn:aws:kinesis:us-east-1:111122223333:stream/shop-dev-clicks", starting_position = "EARLIEST" } }
  }

  expect_failures = [var.event_sources]
}

# V37
# expect: have an invalid starting position
run "v37_at_timestamp_on_dynamodb" {
  command = plan

  variables {
    event_sources = { orders = { arn = "arn:aws:dynamodb:us-east-1:111122223333:table/shop-dev-orders/stream/2026-12-01T00:00:00.000", starting_position = "AT_TIMESTAMP", starting_position_timestamp = "2026-12-01T00:00:00Z" } }
  }

  expect_failures = [var.event_sources]
}

# V37
# expect: have an invalid starting position
run "v37_at_timestamp_without_timestamp" {
  command = plan

  variables {
    event_sources = { clicks = { arn = "arn:aws:kinesis:us-east-1:111122223333:stream/shop-dev-clicks", starting_position = "AT_TIMESTAMP" } }
  }

  expect_failures = [var.event_sources]
}

# V37
# expect: have an invalid starting position
run "v37_timestamp_without_at_timestamp" {
  command = plan

  variables {
    event_sources = { clicks = { arn = "arn:aws:kinesis:us-east-1:111122223333:stream/shop-dev-clicks", starting_position_timestamp = "2026-12-01T00:00:00Z" } }
  }

  expect_failures = [var.event_sources]
}

# V38
# expect: request unsupported metrics
run "v38_kafka_metrics" {
  command = plan

  variables {
    event_sources = { orders = { arn = "arn:aws:sqs:us-east-1:111122223333:shop-dev-orders", metrics = ["KafkaMetrics"] } }
  }

  expect_failures = [var.event_sources]
}

# V39
# expect: FIFO destinations are not supported for failure records
run "v39_fifo_failure_destination" {
  command = plan

  variables {
    failure_destination = { arn = "arn:aws:sqs:us-east-1:111122223333:shop-dev-orders.fifo" }
  }

  expect_failures = [var.failure_destination]
}

# V39 B7
# expect: a standard SQS queue ARN or a standard SNS topic ARN
run "v39_failure_destination_wrong_type" {
  command = plan

  variables {
    failure_destination = { arn = "arn:aws:lambda:us-east-1:111122223333:function:shop-dev-audit" }
  }

  expect_failures = [var.failure_destination]
}

# V39
# expect: set on_failure_destination_arn
run "v39_fifo_stream_on_failure_destination" {
  command = plan

  variables {
    event_sources = { clicks = { arn = "arn:aws:kinesis:us-east-1:111122223333:stream/shop-dev-clicks", on_failure_destination_arn = "arn:aws:sqs:us-east-1:111122223333:shop-dev-orders.fifo" } }
  }

  expect_failures = [var.event_sources]
}

# V40
# expect: is also an event source of this function
run "v40_failure_destination_is_source" {
  command = plan

  variables {
    event_sources       = { orders = { arn = "arn:aws:sqs:us-east-1:111122223333:shop-dev-orders" } }
    failure_destination = { arn = "arn:aws:sqs:us-east-1:111122223333:shop-dev-orders" }
  }

  expect_failures = [var.failure_destination]
}

# V40
# expect: is also an event source of this function
run "v40_success_destination_is_source" {
  command = plan

  variables {
    event_sources = { orders = { arn = "arn:aws:sqs:us-east-1:111122223333:shop-dev-orders" } }
    async_invoke  = { on_success_arn = "arn:aws:sqs:us-east-1:111122223333:shop-dev-orders" }
  }

  expect_failures = [var.async_invoke]
}

# V40
# expect: is this function
run "v40_success_destination_is_self" {
  command = plan

  variables {
    async_invoke = { on_success_arn = "arn:aws:lambda:us-east-1:111122223333:function:shop-dev-worker:live" }
  }

  expect_failures = [aws_lambda_function.this]
}

# V41 B7
# expect: S3 buckets are failure-only destinations
run "v41_success_destination_s3" {
  command = plan

  variables {
    async_invoke = { on_success_arn = "arn:aws:s3:::shop-dev-results" }
  }

  expect_failures = [var.async_invoke]
}

# V42
# expect: maximum_event_age_in_seconds = 59
run "v42_event_age_59" {
  command = plan

  variables {
    async_invoke = { maximum_event_age_in_seconds = 59 }
  }

  expect_failures = [var.async_invoke]
}

# V42
# expect: maximum_retry_attempts = 3
run "v42_retry_attempts_3" {
  command = plan

  variables {
    async_invoke = { maximum_retry_attempts = 3 }
  }

  expect_failures = [var.async_invoke]
}

# V43
# expect: alias.name is "123"
run "v43_alias_all_digits" {
  command = plan

  variables {
    alias = { name = "123" }
  }

  expect_failures = [var.alias]
}

# V43
# expect: alias.additional_version_weights is
run "v43_version_weight_key" {
  command = plan

  variables {
    alias = { additional_version_weights = { v1 = 0.1 } }
  }

  expect_failures = [var.alias]
}

# V43
# expect: alias.additional_version_weights is
run "v43_version_weight_value" {
  command = plan

  variables {
    alias = { additional_version_weights = { "3" = 1.5 } }
  }

  expect_failures = [var.alias]
}

# V44
# expect: alias.create = false
run "v44_without_alias" {
  command = plan

  variables {
    alias                   = { create = false }
    provisioned_concurrency = { executions = 5 }
  }

  expect_failures = [var.provisioned_concurrency]
}

# V44
# expect: reserved_concurrent_executions = 4
run "v44_above_reserved" {
  command = plan

  variables {
    function                = { reserved_concurrent_executions = 4 }
    provisioned_concurrency = { executions = 5 }
  }

  expect_failures = [var.provisioned_concurrency]
}

# V44
# expect: provisioned_concurrency.executions is 0
run "v44_executions_0" {
  command = plan

  variables {
    provisioned_concurrency = { executions = 0 }
  }

  expect_failures = [var.provisioned_concurrency]
}

# V45
# expect: authorization_type = PUBLIC
run "v45_authorization_type" {
  command = plan

  variables {
    function_url = { create = true, authorization_type = "PUBLIC" }
  }

  expect_failures = [var.function_url]
}

# V45
# expect: invoke_mode = STREAM
run "v45_invoke_mode" {
  command = plan

  variables {
    function_url = { create = true, invoke_mode = "STREAM" }
  }

  expect_failures = [var.function_url]
}

# V45
# expect: with authorization_type = NONE
run "v45_invokers_with_none" {
  command = plan

  variables {
    function_url = { create = true, authorization_type = "NONE", invoker_arns = ["111122223333"] }
  }

  expect_failures = [var.function_url]
}

# V45 B7
# expect: 12-digit account IDs or IAM role ARNs
run "v45_invoker_not_role" {
  command = plan

  variables {
    function_url = { create = true, invoker_arns = ["arn:aws:iam::111122223333:user/ops"] }
  }

  expect_failures = [var.function_url]
}

# V45
# expect: allow_methods at most 6
run "v45_cors_seven_methods" {
  command = plan

  variables {
    function_url = { create = true, cors = { allow_origins = ["https://shop.example.com"], allow_methods = ["GET", "PUT", "POST", "DELETE", "PATCH", "HEAD", "OPTIONS"] } }
  }

  expect_failures = [var.function_url]
}

# V45
# expect: max_age a whole number from 0 to 86400
run "v45_cors_max_age" {
  command = plan

  variables {
    function_url = { create = true, cors = { allow_origins = ["https://shop.example.com"], max_age = 86401 } }
  }

  expect_failures = [var.function_url]
}

# V45
# expect: allow_origins 1 to 100
run "v45_cors_no_origins" {
  command = plan

  variables {
    function_url = { create = true, cors = { allow_origins = [] } }
  }

  expect_failures = [var.function_url]
}

# V46
# expect: * is never accepted
run "v46_principal_wildcard" {
  command = plan

  variables {
    invokers = { anyone = { principal = "*" } }
  }

  expect_failures = [var.invokers]
}

# V46 B7
# expect: have an unsupported principal
run "v46_principal_user" {
  command = plan

  variables {
    invokers = { ops = { principal = "arn:aws:iam::111122223333:user/ops" } }
  }

  expect_failures = [var.invokers]
}

# V46
# expect: lack a confused-deputy condition
run "v46_service_without_source" {
  command = plan

  variables {
    invokers = { events = { principal = "events.amazonaws.com" } }
  }

  expect_failures = [var.invokers]
}

# V46
# expect: lack a confused-deputy condition
run "v46_s3_without_account" {
  command = plan

  variables {
    invokers = { uploads = { principal = "s3.amazonaws.com", source_arn = "arn:aws:s3:::shop-dev-uploads" } }
  }

  expect_failures = [var.invokers]
}

# V46 B7
# expect: have an invalid source
run "v46_source_arn_shape" {
  command = plan

  variables {
    invokers = { events = { principal = "events.amazonaws.com", source_arn = "rule/shop" } }
  }

  expect_failures = [var.invokers]
}

# V46
# expect: ["Sns_Topic"] are invalid
run "v46_invalid_key" {
  command = plan

  variables {
    invokers = { Sns_Topic = { principal = "sns.amazonaws.com", source_arn = "arn:aws:sns:us-east-1:111122223333:shop-dev-alerts" } }
  }

  expect_failures = [var.invokers]
}

# V47 B7
# expect: code-signing-config:csc-
run "v47_code_signing_pattern" {
  command = plan

  variables {
    code_signing_config_arn = "arn:aws:signer:us-east-1:111122223333:/signing-profiles/shop"
  }

  expect_failures = [var.code_signing_config_arn]
}

# V47
# expect: is set for an Image package
run "v47_code_signing_with_image" {
  command = plan

  variables {
    package                 = { image_uri = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/worker@sha256:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa" }
    code_signing_config_arn = "arn:aws:lambda:us-east-1:111122223333:code-signing-config:csc-0123456789abcdefg"
  }

  expect_failures = [var.code_signing_config_arn]
}

# V48
# expect: are reserved for the policies the module generates
run "v48_reserved_policy_name" {
  command = plan

  variables {
    role = { inline_policies = { logs = jsonencode({ Version = "2012-10-17", Statement = [] }) } }
  }

  expect_failures = [var.role]
}

# V48
# expect: are not JSON objects
run "v48_policy_not_json" {
  command = plan

  variables {
    role = { inline_policies = { extra = "allow everything" } }
  }

  expect_failures = [var.role]
}

# V48 B7
# expect: are not IAM policy ARNs
run "v48_managed_policy_arn" {
  command = plan

  variables {
    role = { managed_policy_arns = { extra = "arn:aws:iam::111122223333:role/shop" } }
  }

  expect_failures = [var.role]
}

# V49 B7
# expect: permissions_boundary_arn is
run "v49_permissions_boundary" {
  command = plan

  variables {
    permissions_boundary_arn = "arn:aws:iam::111122223333:role/boundary"
  }

  expect_failures = [var.permissions_boundary_arn]
}

# V50 B8
# expect: thresholds ["latency"]
run "v50_unknown_threshold_key" {
  command = plan

  variables {
    alarms = { create = true, thresholds = { latency = 5 } }
  }

  expect_failures = [var.alarms]
}

# V50 B8
# expect: disabled ["latency"]
run "v50_unknown_disabled_key" {
  command = plan

  variables {
    alarms = { create = true, disabled = ["latency"] }
  }

  expect_failures = [var.alarms]
}

# V51 B6
# expect: must be a KMS key ARN or key ID
run "v51_alias_arn" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:alias/shop"
  }

  expect_failures = [var.kms_key_arn]
}

# V51 B6
# expect: must be a KMS key ARN or key ID
run "v51_aws_managed_alias" {
  command = plan

  variables {
    kms_key_arn = "alias/aws/lambda"
  }

  expect_failures = [var.kms_key_arn]
}

# V51 B6
# expect: must be a KMS key ARN or key ID
run "v51_empty_key" {
  command = plan

  variables {
    kms_key_arn = ""
  }

  expect_failures = [var.kms_key_arn]
}

# V51 B7
# expect: set kms_key_arn to something other than a key ARN
run "v51_event_source_key_alias" {
  command = plan

  variables {
    event_sources = { orders = { arn = "arn:aws:sqs:us-east-1:111122223333:shop-dev-orders", kms_key_arn = "arn:aws:kms:us-east-1:111122223333:alias/shop" } }
  }

  expect_failures = [var.event_sources]
}

# V51 B7
# expect: failure_destination.kms_key_arn is
run "v51_failure_destination_key_alias" {
  command = plan

  variables {
    failure_destination = { arn = "arn:aws:sqs:us-east-1:111122223333:shop-dev-worker-dlq", kms_key_arn = "alias/shop" }
  }

  expect_failures = [var.failure_destination]
}

# V52
# expect: ARN inputs in another partition than aws
run "v52_layer_other_partition" {
  command = plan

  variables {
    function = { layers = ["arn:aws-cn:lambda:cn-north-1:111122223333:layer:shared:1"] }
  }

  expect_failures = [aws_lambda_function.this]
}

# V52 OQ-10
# expect: is in Region eu-west-1
run "v52_sqs_source_other_region" {
  command = plan

  variables {
    event_sources = { orders = { arn = "arn:aws:sqs:eu-west-1:111122223333:shop-dev-orders" } }
  }

  expect_failures = [aws_lambda_event_source_mapping.this]
}

# B6
# expect: must name an enabled key
run "b6_key_disabled" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      key_state      = "Disabled"
      enabled        = false
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

# B6
# expect: must name a customer managed key
run "b6_key_aws_managed" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "AWS"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

# B6
# expect: must name a key with spec SYMMETRIC_DEFAULT
run "b6_key_wrong_spec" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "RSA_2048"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

# B6
# expect: must name a key with usage ENCRYPT_DECRYPT
run "b6_key_wrong_usage" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "SIGN_VERIFY"
      aws_account_id = "111122223333"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

# B6
# expect: must name a key in the caller's account
run "b6_key_other_account" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "not-the-caller"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

# B6
# expect: and Region us-east-1
run "b6_key_other_region" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

# B6
# expect: must name a key in partition aws
run "b6_key_other_partition" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws-us-gov:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

