variables {
  application = "shop"
  environment = "prod"
  name        = "orders"
  runtime     = "nodejs24.x"
  kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
}

mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws", dns_suffix = "amazonaws.com" }
  }

  mock_data "aws_region" {
    defaults = { region = "us-east-1" }
  }

  mock_data "aws_kms_key" {
    defaults = { enabled = true, key_state = "Enabled", key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_usage = "ENCRYPT_DECRYPT", arn = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e", aws_account_id = "111122223333" }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/mocked" }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = { arn = "arn:aws:logs:us-east-1:111122223333:log-group:/aws/lambda/shop-prod-orders" }
  }

  mock_resource "aws_lambda_function" {
    defaults = { arn = "arn:aws:lambda:us-east-1:111122223333:function:shop-prod-orders", version = "1", invoke_arn = "invoke-function" }
  }

  mock_resource "aws_lambda_alias" {
    defaults = { arn = "arn:aws:lambda:us-east-1:111122223333:function:shop-prod-orders:live", invoke_arn = "invoke-alias" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:mocked" }
  }

  mock_resource "aws_cloudwatch_event_rule" {
    defaults = { arn = "arn:aws:events:us-east-1:111122223333:rule/mocked" }
  }

  mock_resource "aws_lambda_capacity_provider" {
    defaults = { arn = "arn:aws:lambda:us-east-1:111122223333:capacity-provider:shop-prod-orders" }
  }

  mock_resource "aws_lambda_layer_version" {
    defaults = { arn = "arn:aws:lambda:us-east-1:111122223333:layer:shop-prod-orders-shared:3", layer_arn = "arn:aws:lambda:us-east-1:111122223333:layer:shop-prod-orders-shared", version = "3" }
  }
}

mock_provider "aws" {
  alias = "china"

  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws-cn", dns_suffix = "amazonaws.com.cn" }
  }

  mock_data "aws_region" {
    defaults = { region = "cn-north-1" }
  }

  mock_data "aws_kms_key" {
    defaults = { enabled = true, key_state = "Enabled", key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_usage = "ENCRYPT_DECRYPT", arn = "arn:aws-cn:kms:cn-north-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e", aws_account_id = "111122223333" }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws-cn:iam::111122223333:role/mocked" }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = { arn = "arn:aws-cn:logs:cn-north-1:111122223333:log-group:/aws/lambda/shop-prod-orders" }
  }

  mock_resource "aws_lambda_function" {
    defaults = { arn = "arn:aws-cn:lambda:cn-north-1:111122223333:function:shop-prod-orders", version = "1", invoke_arn = "invoke-function" }
  }

  mock_resource "aws_lambda_alias" {
    defaults = { arn = "arn:aws-cn:lambda:cn-north-1:111122223333:function:shop-prod-orders:live", invoke_arn = "invoke-alias" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws-cn:cloudwatch:cn-north-1:111122223333:alarm:mocked" }
  }

  mock_resource "aws_cloudwatch_event_rule" {
    defaults = { arn = "arn:aws-cn:events:cn-north-1:111122223333:rule/mocked" }
  }

  mock_resource "aws_lambda_capacity_provider" {
    defaults = { arn = "arn:aws-cn:lambda:cn-north-1:111122223333:capacity-provider:shop-prod-orders" }
  }

  mock_resource "aws_lambda_layer_version" {
    defaults = { arn = "arn:aws-cn:lambda:cn-north-1:111122223333:layer:shop-prod-orders-shared:3", layer_arn = "arn:aws-cn:lambda:cn-north-1:111122223333:layer:shop-prod-orders-shared", version = "3" }
  }
}

mock_provider "aws" {
  alias = "disabled"

  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws", dns_suffix = "amazonaws.com" }
  }

  mock_data "aws_region" {
    defaults = { region = "us-east-1" }
  }

  mock_data "aws_kms_key" {
    defaults = { enabled = true, key_state = "Disabled", key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_usage = "ENCRYPT_DECRYPT", arn = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e", aws_account_id = "111122223333" }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/mocked" }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = { arn = "arn:aws:logs:us-east-1:111122223333:log-group:/aws/lambda/shop-prod-orders" }
  }

  mock_resource "aws_lambda_function" {
    defaults = { arn = "arn:aws:lambda:us-east-1:111122223333:function:shop-prod-orders", version = "1", invoke_arn = "invoke-function" }
  }

  mock_resource "aws_lambda_alias" {
    defaults = { arn = "arn:aws:lambda:us-east-1:111122223333:function:shop-prod-orders:live", invoke_arn = "invoke-alias" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:mocked" }
  }

  mock_resource "aws_cloudwatch_event_rule" {
    defaults = { arn = "arn:aws:events:us-east-1:111122223333:rule/mocked" }
  }

  mock_resource "aws_lambda_capacity_provider" {
    defaults = { arn = "arn:aws:lambda:us-east-1:111122223333:capacity-provider:shop-prod-orders" }
  }

  mock_resource "aws_lambda_layer_version" {
    defaults = { arn = "arn:aws:lambda:us-east-1:111122223333:layer:shop-prod-orders-shared:3", layer_arn = "arn:aws:lambda:us-east-1:111122223333:layer:shop-prod-orders-shared", version = "3" }
  }
}

mock_provider "aws" {
  alias = "rsa"

  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws", dns_suffix = "amazonaws.com" }
  }

  mock_data "aws_region" {
    defaults = { region = "us-east-1" }
  }

  mock_data "aws_kms_key" {
    defaults = { enabled = true, key_state = "Enabled", key_manager = "CUSTOMER", key_spec = "RSA_2048", key_usage = "ENCRYPT_DECRYPT", arn = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e", aws_account_id = "111122223333" }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/mocked" }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = { arn = "arn:aws:logs:us-east-1:111122223333:log-group:/aws/lambda/shop-prod-orders" }
  }

  mock_resource "aws_lambda_function" {
    defaults = { arn = "arn:aws:lambda:us-east-1:111122223333:function:shop-prod-orders", version = "1", invoke_arn = "invoke-function" }
  }

  mock_resource "aws_lambda_alias" {
    defaults = { arn = "arn:aws:lambda:us-east-1:111122223333:function:shop-prod-orders:live", invoke_arn = "invoke-alias" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:mocked" }
  }

  mock_resource "aws_cloudwatch_event_rule" {
    defaults = { arn = "arn:aws:events:us-east-1:111122223333:rule/mocked" }
  }

  mock_resource "aws_lambda_capacity_provider" {
    defaults = { arn = "arn:aws:lambda:us-east-1:111122223333:capacity-provider:shop-prod-orders" }
  }

  mock_resource "aws_lambda_layer_version" {
    defaults = { arn = "arn:aws:lambda:us-east-1:111122223333:layer:shop-prod-orders-shared:3", layer_arn = "arn:aws:lambda:us-east-1:111122223333:layer:shop-prod-orders-shared", version = "3" }
  }
}

mock_provider "aws" {
  alias = "elsewhere"

  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws", dns_suffix = "amazonaws.com" }
  }

  mock_data "aws_region" {
    defaults = { region = "us-east-1" }
  }

  mock_data "aws_kms_key" {
    defaults = { enabled = true, key_state = "Enabled", key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_usage = "ENCRYPT_DECRYPT", arn = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e", aws_account_id = "111122223333" }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/mocked" }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = { arn = "arn:aws:logs:us-east-1:111122223333:log-group:/aws/lambda/shop-prod-orders" }
  }

  mock_resource "aws_lambda_function" {
    defaults = { arn = "arn:aws:lambda:us-east-1:111122223333:function:shop-prod-orders", version = "1", invoke_arn = "invoke-function" }
  }

  mock_resource "aws_lambda_alias" {
    defaults = { arn = "arn:aws:lambda:us-east-1:111122223333:function:shop-prod-orders:live", invoke_arn = "invoke-alias" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:mocked" }
  }

  mock_resource "aws_cloudwatch_event_rule" {
    defaults = { arn = "arn:aws:events:us-east-1:111122223333:rule/mocked" }
  }

  mock_resource "aws_lambda_capacity_provider" {
    defaults = { arn = "arn:aws:lambda:us-east-1:111122223333:capacity-provider:shop-prod-orders" }
  }

  mock_resource "aws_lambda_layer_version" {
    defaults = { arn = "arn:aws:lambda:us-east-1:111122223333:layer:shop-prod-orders-shared:3", layer_arn = "arn:aws:lambda:us-east-1:111122223333:layer:shop-prod-orders-shared", version = "3" }
  }
}

mock_provider "aws" {
  alias = "one_zone"

  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws", dns_suffix = "amazonaws.com" }
  }

  mock_data "aws_region" {
    defaults = { region = "us-east-1" }
  }

  mock_data "aws_kms_key" {
    defaults = { enabled = true, key_state = "Enabled", key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_usage = "ENCRYPT_DECRYPT", arn = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e", aws_account_id = "111122223333" }
  }

  mock_data "aws_subnet" {
    defaults = { availability_zone = "us-east-1a" }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/mocked" }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = { arn = "arn:aws:logs:us-east-1:111122223333:log-group:/aws/lambda/shop-prod-orders" }
  }

  mock_resource "aws_lambda_function" {
    defaults = { arn = "arn:aws:lambda:us-east-1:111122223333:function:shop-prod-orders", version = "1", invoke_arn = "invoke-function" }
  }

  mock_resource "aws_lambda_alias" {
    defaults = { arn = "arn:aws:lambda:us-east-1:111122223333:function:shop-prod-orders:live", invoke_arn = "invoke-alias" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:mocked" }
  }

  mock_resource "aws_cloudwatch_event_rule" {
    defaults = { arn = "arn:aws:events:us-east-1:111122223333:rule/mocked" }
  }

  mock_resource "aws_lambda_capacity_provider" {
    defaults = { arn = "arn:aws:lambda:us-east-1:111122223333:capacity-provider:shop-prod-orders" }
  }

  mock_resource "aws_lambda_layer_version" {
    defaults = { arn = "arn:aws:lambda:us-east-1:111122223333:layer:shop-prod-orders-shared:3", layer_arn = "arn:aws:lambda:us-east-1:111122223333:layer:shop-prod-orders-shared", version = "3" }
  }
}

mock_provider "archive" {
  mock_data "archive_file" {
    defaults = { output_path = "./starter.zip" }
  }
}

run "own_name" {
  command   = apply
  state_key = "own_name"

  variables {
    application   = "a-long-name-of-an-application-that-would-not-fit"
    name          = "check-of-each-connection"
    function_name = "AWSClientVPN-shop-prod-check"
  }

  assert {
    condition     = aws_lambda_function.pipeline[0].function_name == "AWSClientVPN-shop-prod-check" && aws_lambda_function.pipeline[0].logging_config[0].log_group == "/aws/lambda/AWSClientVPN-shop-prod-check" && strcontains(jsonencode(local.function_arn), "function:AWSClientVPN-shop-prod-check")
    error_message = "The own name must reach the function, its log group and its rights."
  }
}

run "own_name_fails" {
  command = plan

  variables {
    function_name = "AWSClientVPN check"
  }

  expect_failures = [var.function_name]
}

run "defaults" {
  command   = apply
  state_key = "main"

  assert {
    condition     = aws_lambda_function.pipeline[0].function_name == "shop-prod-orders" && aws_lambda_function.pipeline[0].package_type == "Zip" && aws_lambda_function.pipeline[0].runtime == "nodejs24.x" && aws_lambda_function.pipeline[0].handler == "index.handler" && endswith(aws_lambda_function.pipeline[0].filename, "/.terraform/shop-prod-orders-starter.zip") && aws_lambda_function.pipeline[0].description == "shop-prod-orders"
    error_message = "The starter function is wrong."
  }

  assert {
    condition     = aws_lambda_function.pipeline[0].architectures[0] == "arm64" && aws_lambda_function.pipeline[0].memory_size == 128 && aws_lambda_function.pipeline[0].timeout == 30 && aws_lambda_function.pipeline[0].ephemeral_storage[0].size == 512 && aws_lambda_function.pipeline[0].reserved_concurrent_executions == -1 && aws_lambda_function.pipeline[0].publish == true && aws_lambda_function.pipeline[0].publish_to == null
    error_message = "The sizes are wrong."
  }

  assert {
    condition     = aws_lambda_function.pipeline[0].kms_key_arn == "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e" && aws_lambda_function.pipeline[0].source_kms_key_arn == "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
    error_message = "The key is not used."
  }

  assert {
    condition     = aws_lambda_function.pipeline[0].logging_config[0].log_format == "JSON" && aws_lambda_function.pipeline[0].logging_config[0].log_group == "/aws/lambda/shop-prod-orders" && aws_lambda_function.pipeline[0].tracing_config[0].mode == "PassThrough"
    error_message = "Logs or traces are wrong."
  }

  assert {
    condition     = length(aws_lambda_function.pipeline[0].environment) == 0 && length(aws_lambda_function.pipeline[0].vpc_config) == 0 && length(aws_lambda_function.pipeline[0].file_system_config) == 0 && length(aws_lambda_function.pipeline[0].snap_start) == 0 && length(aws_lambda_function.pipeline[0].durable_config) == 0 && length(aws_lambda_function.pipeline[0].tenancy_config) == 0 && length(aws_lambda_function.pipeline[0].capacity_provider_config) == 0 && length(aws_lambda_function.pipeline[0].accelerator_config) == 0 && length(aws_lambda_function.pipeline[0].image_config) == 0 && length(aws_lambda_function.pipeline[0].layers) == 0
    error_message = "An optional block is on."
  }

  assert {
    condition     = jsonencode([for key in ["Application", "Environment", "ManagedBy", "Name"] : aws_lambda_function.pipeline[0].tags[key]]) == jsonencode(["shop", "prod", "Terraform", "shop-prod-orders"])
    error_message = "The tags are wrong."
  }

  assert {
    condition     = length(aws_lambda_function.terraform) == 0 && length(aws_lambda_alias.terraform) == 0 && aws_lambda_alias.pipeline[0].name == "live"
    error_message = "The alias is wrong."
  }

  assert {
    condition     = aws_lambda_function_recursion_config.this.recursive_loop == "Terminate"
    error_message = "Loops are not stopped."
  }

  assert {
    condition     = length(aws_lambda_function_url.this) + length(aws_lambda_permission.invoke) + length(aws_lambda_permission.url) + length(aws_lambda_resource_policy.this) == 0
    error_message = "Somebody may call the function."
  }

  assert {
    condition     = length(aws_lambda_event_source_mapping.this) + length(aws_lambda_function_event_invoke_config.this) + length(aws_lambda_provisioned_concurrency_config.this) + length(aws_lambda_provisioned_concurrency_config.scaled) + length(aws_appautoscaling_target.this) + length(terraform_data.scaling_switch) + length(aws_lambda_invocation.this) + length(aws_lambda_layer_version.this) + length(aws_lambda_capacity_provider.this) + length(aws_lambda_function_scaling_config.this) + length(aws_lambda_runtime_management_config.this) + length(module.deployer_role) + length(module.operator_role) + length(local.alarms) + length(aws_cloudwatch_event_rule.alert) == 0
    error_message = "An optional resource is on."
  }

  assert {
    condition     = jsonencode([for item in local.statements : try(item.Sid, "-")]) == jsonencode(["WriteLogs"]) && one([for item in local.statements : item if try(item.Sid, "-") == "WriteLogs"]).Resource == "${module.log_group.arn}:*"
    error_message = "The role may do more than write logs."
  }
}

run "outputs" {
  command   = apply
  state_key = "main"

  assert {
    condition     = output.id == "shop-prod-orders" && output.arn == "arn:aws:lambda:us-east-1:111122223333:function:shop-prod-orders" && output.alias_arn == "arn:aws:lambda:us-east-1:111122223333:function:shop-prod-orders:live" && output.invoke_arn == "invoke-alias" && output.role_arn == "arn:aws:iam::111122223333:role/mocked"
    error_message = "The main outputs are wrong."
  }

  assert {
    condition     = output.function_url == null && output.deployer_role_arn == null && output.capacity_provider_arn == null && length(output.layer_arns) == 0 && length(output.alarm_arns) == 0
    error_message = "The optional outputs are not empty."
  }
}

run "starter_python" {
  command   = apply
  state_key = "starter_python"

  variables {
    runtime = "python3.14"
    handler = "src/app.main"
  }

  assert {
    condition     = data.archive_file.starter[0].source != null && local.starter_file == "src/app" && local.starter_function == "main"
    error_message = "The starter does not fit the handler."
  }

  assert {
    condition     = one(data.archive_file.starter[0].source).filename == "src/app.py" && strcontains(one(data.archive_file.starter[0].source).content, "def main(event, context)")
    error_message = "The starter file is wrong."
  }
}

run "starter_python_default" {
  command   = apply
  state_key = "starter_python_default"

  variables {
    runtime = "python3.14"
  }

  assert {
    condition     = aws_lambda_function.pipeline[0].handler == "lambda_function.handler" && one(data.archive_file.starter[0].source).filename == "lambda_function.py"
    error_message = "The default handler is wrong."
  }
}

run "starter_node" {
  command   = apply
  state_key = "starter_node"

  assert {
    condition     = one(data.archive_file.starter[0].source).filename == "index.js" && strcontains(one(data.archive_file.starter[0].source).content, "exports.handler")
    error_message = "The starter file is wrong."
  }
}

run "nulls" {
  command   = apply
  state_key = "nulls"

  variables {
    description              = null
    handler                  = null
    tags                     = {}
    reserved_concurrency     = null
    provisioned_concurrency  = null
    network                  = null
    file_system              = null
    async                    = null
    function_url             = null
    deployer                 = null
    durable                  = null
    capacity_provider        = null
    invocation               = null
    resource_policy          = null
    permissions_boundary_arn = null
    code                     = { managed_by = null, file = null, s3 = null, image = null }
    logs                     = { retention_in_days = null, app_level = null }
    alarms                   = { sns_topic_arn = null, disabled = null }
  }

  assert {
    condition     = aws_lambda_function.pipeline[0].handler == "index.handler"
    error_message = "Null changes the result."
  }
}

run "from_s3" {
  command   = apply
  state_key = "terraform"

  variables {
    code = { managed_by = "terraform", s3 = { bucket = "shop-code", key = "orders/1.zip", version = "v1" } }
  }

  assert {
    condition     = aws_lambda_function.terraform[0].s3_bucket == "shop-code" && aws_lambda_function.terraform[0].s3_key == "orders/1.zip" && aws_lambda_function.terraform[0].s3_object_version == "v1" && aws_lambda_function.terraform[0].filename == null && length(aws_lambda_function.pipeline) == 0 && length(data.archive_file.starter) == 0
    error_message = "The code in S3 is wrong."
  }

  assert {
    condition     = aws_lambda_function.terraform[0].handler == "index.handler" && aws_lambda_function.terraform[0].runtime == "nodejs24.x" && aws_lambda_function.terraform[0].kms_key_arn == "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e" && aws_lambda_function.terraform[0].source_kms_key_arn == "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e" && aws_lambda_function.terraform[0].publish == true && aws_lambda_function.terraform[0].publish_to == null && aws_lambda_function.terraform[0].package_type == "Zip" && aws_lambda_function.terraform[0].logging_config[0].log_group == "/aws/lambda/shop-prod-orders"
    error_message = "The settings are wrong."
  }

  assert {
    condition     = length(aws_lambda_alias.terraform) == 1 && length(aws_lambda_alias.pipeline) == 0 && aws_lambda_alias.terraform[0].function_version == "1"
    error_message = "The alias does not follow the version."
  }
}

run "from_file" {
  command   = apply
  state_key = "from_file"

  variables {
    code = { managed_by = "terraform", file = "tests/code.zip" }
  }

  assert {
    condition     = aws_lambda_function.terraform[0].filename == "tests/code.zip" && aws_lambda_function.terraform[0].source_code_hash == filebase64sha256("tests/code.zip")
    error_message = "The zip file is wrong."
  }
}

run "from_file_that_terraform_makes" {
  command   = plan
  state_key = "from_file_that_terraform_makes"

  variables {
    code = { managed_by = "terraform", file = "tests/not-there-yet.zip", file_hash = "47DEQpj8HBSa+/TImW+5JCeuQeRkm5NMpJWZG3hSuFU=" }
  }

  assert {
    condition     = aws_lambda_function.terraform[0].filename == "tests/not-there-yet.zip" && aws_lambda_function.terraform[0].source_code_hash == "47DEQpj8HBSa+/TImW+5JCeuQeRkm5NMpJWZG3hSuFU="
    error_message = "With file_hash the plan must not read the file."
  }
}

run "canary" {
  command   = apply
  state_key = "canary"

  variables {
    code  = { managed_by = "terraform", s3 = { bucket = "shop-code", key = "orders/1.zip", version = "v1" } }
    alias = { name = "stable", description = "For all callers", other_versions = { "4" = 0.1 } }
  }

  assert {
    condition     = aws_lambda_alias.terraform[0].name == "stable" && aws_lambda_alias.terraform[0].description == "For all callers" && aws_lambda_alias.terraform[0].routing_config[0].additional_version_weights["4"] == 0.1
    error_message = "The share of the other version is wrong."
  }
}

run "pipeline_keeps_code_first" {
  command   = apply
  state_key = "keep"

  variables {
    code = { s3 = { bucket = "shop-code", key = "orders/1.zip", version = "v7" } }
  }

  assert {
    condition     = aws_lambda_function.pipeline[0].s3_key == "orders/1.zip" && aws_lambda_function.pipeline[0].s3_object_version == "v7"
    error_message = "The first code is wrong."
  }
}

run "pipeline_keeps_code_second" {
  command   = apply
  state_key = "keep"

  variables {
    code        = { s3 = { bucket = "shop-code", key = "orders/2.zip" } }
    memory_size = 256
  }

  assert {
    condition     = aws_lambda_function.pipeline[0].s3_key == "orders/1.zip" && aws_lambda_function.pipeline[0].memory_size == 256
    error_message = "Terraform changes the code of the pipeline."
  }
}

run "terraform_releases_first" {
  command   = apply
  state_key = "release"

  variables {
    code = { managed_by = "terraform", s3 = { bucket = "shop-code", key = "orders/1.zip", version = "v1" } }
  }

  assert {
    condition     = aws_lambda_function.terraform[0].s3_key == "orders/1.zip"
    error_message = "The first code is wrong."
  }
}

run "terraform_releases_second" {
  command   = apply
  state_key = "release"

  variables {
    code = { managed_by = "terraform", s3 = { bucket = "shop-code", key = "orders/2.zip", version = "v1" } }
  }

  assert {
    condition     = aws_lambda_function.terraform[0].s3_key == "orders/2.zip"
    error_message = "Terraform does not release."
  }
}

run "image" {
  command   = apply
  state_key = "image"

  variables {
    runtime = null
    code    = { image = { uri = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/orders:1.0", command = ["app.handler"], entry_point = ["/run"], working_directory = "/app" } }
  }

  assert {
    condition     = aws_lambda_function.pipeline[0].package_type == "Image" && aws_lambda_function.pipeline[0].image_uri == "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/orders:1.0" && aws_lambda_function.pipeline[0].runtime == null && aws_lambda_function.pipeline[0].handler == null && aws_lambda_function.pipeline[0].source_kms_key_arn == null && aws_lambda_function.pipeline[0].filename == null
    error_message = "The image is wrong."
  }

  assert {
    condition     = aws_lambda_function.pipeline[0].image_config[0].command[0] == "app.handler" && aws_lambda_function.pipeline[0].image_config[0].entry_point[0] == "/run" && aws_lambda_function.pipeline[0].image_config[0].working_directory == "/app"
    error_message = "The start of the image is wrong."
  }

  assert {
    condition     = one([for item in local.statements : item if try(item.Sid, "-") == "PullImage"]).Resource == "arn:aws:ecr:us-east-1:111122223333:repository/shop/orders"
    error_message = "The role may read other images."
  }
}

run "settings" {
  command   = apply
  state_key = "settings"

  variables {
    description             = "Books orders"
    architecture            = "x86_64"
    memory_size             = 10240
    timeout                 = 1800
    ephemeral_storage       = 10240
    environment_variables   = { LOG_LEVEL = "info" }
    reserved_concurrency    = 0
    tracing                 = true
    allow_recursion         = true
    runtime_updates         = { mode = "Manual", version_arn = "arn:aws:lambda:us-east-1::runtime:abc" }
    code_signing_config_arn = "arn:aws:lambda:us-east-1:111122223333:code-signing-config:csc-0123456789abcdef0"
    logs                    = { retention_in_days = 30, infrequent = true, app_level = "DEBUG", system_level = "WARN" }
    tags                    = { Team = "orders", Name = "other" }
  }

  assert {
    condition     = aws_lambda_function.pipeline[0].description == "Books orders" && aws_lambda_function.pipeline[0].architectures[0] == "x86_64" && aws_lambda_function.pipeline[0].memory_size == 10240 && aws_lambda_function.pipeline[0].timeout == 1800 && aws_lambda_function.pipeline[0].ephemeral_storage[0].size == 10240 && aws_lambda_function.pipeline[0].environment[0].variables["LOG_LEVEL"] == "info" && aws_lambda_function.pipeline[0].reserved_concurrent_executions == 0 && aws_lambda_function.pipeline[0].tracing_config[0].mode == "Active"
    error_message = "A setting is lost."
  }

  assert {
    condition     = aws_lambda_function.pipeline[0].logging_config[0].application_log_level == "DEBUG" && aws_lambda_function.pipeline[0].logging_config[0].system_log_level == "WARN" && aws_lambda_function.pipeline[0].code_signing_config_arn != null
    error_message = "A log level or the signing is lost."
  }

  assert {
    condition     = aws_lambda_function_recursion_config.this.recursive_loop == "Allow" && aws_lambda_runtime_management_config.this[0].update_runtime_on == "Manual" && aws_lambda_runtime_management_config.this[0].runtime_version_arn == "arn:aws:lambda:us-east-1::runtime:abc"
    error_message = "Recursion or the runtime updates are wrong."
  }

  assert {
    condition     = aws_lambda_function.pipeline[0].tags["Team"] == "orders" && aws_lambda_function.pipeline[0].tags["Name"] == "shop-prod-orders"
    error_message = "The tags are wrong."
  }

  assert {
    condition     = jsonencode([for item in local.statements : try(item.Sid, "-")]) == jsonencode(["WriteLogs", "WriteTraces"])
    error_message = "The rights for traces are wrong."
  }
}

run "text_logs" {
  command   = apply
  state_key = "text_logs"

  variables {
    logs = { format = "Text" }
  }

  assert {
    condition     = aws_lambda_function.pipeline[0].logging_config[0].log_format == "Text"
    error_message = "The format is wrong."
  }
}

run "aws_key" {
  command   = apply
  state_key = "aws_key"

  variables {
    encryption  = "aws_key"
    kms_key_arn = null
    durable     = { execution_timeout = 60 }
    secrets     = { db = { arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:db-a1b2c3" } }
  }

  assert {
    condition     = aws_lambda_function.pipeline[0].kms_key_arn == null && aws_lambda_function.pipeline[0].source_kms_key_arn == null && length(data.aws_kms_key.this) == 0 && !strcontains(jsonencode(local.statements), "kms:")
    error_message = "A key is still used."
  }
}

run "secrets" {
  command   = apply
  state_key = "secrets"

  variables {
    secrets = { db = { arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:db-a1b2c3", kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/22222222-2222-4222-8222-222222222222" }, flag = { arn = "arn:aws:ssm:us-east-1:111122223333:parameter/shop/flag" } }
  }

  assert {
    condition     = jsonencode([for item in local.statements : try(item.Sid, "-")]) == jsonencode(["WriteLogs", "ReadSecrets", "ReadParameters", "UseKeys"])
    error_message = "The statements are wrong."
  }

  assert {
    condition     = jsonencode(one([for item in local.statements : item if try(item.Sid, "-") == "ReadSecrets"]).Resource) == jsonencode(["arn:aws:secretsmanager:us-east-1:111122223333:secret:db-a1b2c3"]) && jsonencode(one([for item in local.statements : item if try(item.Sid, "-") == "ReadParameters"]).Resource) == jsonencode(["arn:aws:ssm:us-east-1:111122223333:parameter/shop/flag"]) && jsonencode(one([for item in local.statements : item if try(item.Sid, "-") == "UseKeys"]).Resource) == jsonencode(["arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e", "arn:aws:kms:us-east-1:111122223333:key/22222222-2222-4222-8222-222222222222"])
    error_message = "The role reads more or less than the secrets."
  }
}

run "concurrency" {
  command   = apply
  state_key = "concurrency"

  variables {
    reserved_concurrency    = 10
    provisioned_concurrency = 10
  }

  assert {
    condition     = aws_lambda_provisioned_concurrency_config.this[0].provisioned_concurrent_executions == 10 && aws_lambda_provisioned_concurrency_config.this[0].qualifier == "live"
    error_message = "The warm copies are wrong."
  }
}

run "scaling_by_load_and_time" {
  command   = apply
  state_key = "concurrency"

  variables {
    reserved_concurrency    = 50
    provisioned_concurrency = 2
    provisioned_scaling = {
      max            = 20
      target_percent = 60
      schedules = {
        morning = { expression = "cron(0 7 ? * MON-FRI *)", timezone = "Europe/Berlin", min = 5, max = 20 }
        night   = { expression = "cron(0 20 * * ? *)", min = 1, max = 1 }
      }
    }
  }

  assert {
    condition     = length(aws_lambda_provisioned_concurrency_config.this) == 0 && aws_lambda_provisioned_concurrency_config.scaled[0].provisioned_concurrent_executions == 2 && aws_lambda_provisioned_concurrency_config.scaled[0].qualifier == "live"
    error_message = "Scaling must start with provisioned_concurrency."
  }

  assert {
    condition     = [aws_appautoscaling_target.this[0].service_namespace, aws_appautoscaling_target.this[0].scalable_dimension, aws_appautoscaling_target.this[0].resource_id] == ["lambda", "lambda:function:ProvisionedConcurrency", "function:${local.name}:live"] && aws_appautoscaling_target.this[0].min_capacity == 2 && aws_appautoscaling_target.this[0].max_capacity == 20
    error_message = "The target must be the alias, with the limits of the inputs."
  }

  assert {
    condition     = aws_appautoscaling_policy.this[0].policy_type == "TargetTrackingScaling" && aws_appautoscaling_policy.this[0].target_tracking_scaling_policy_configuration[0].target_value == 0.6 && aws_appautoscaling_policy.this[0].target_tracking_scaling_policy_configuration[0].predefined_metric_specification[0].predefined_metric_type == "LambdaProvisionedConcurrencyUtilization"
    error_message = "AWS takes the share of busy copies as 0.6, not as 60."
  }

  assert {
    condition     = { for label, action in aws_appautoscaling_scheduled_action.this : label => [action.schedule, action.timezone, tostring(action.scalable_target_action[0].min_capacity), tostring(action.scalable_target_action[0].max_capacity)] } == { morning = ["cron(0 7 ? * MON-FRI *)", "Europe/Berlin", "5", "20"], night = ["cron(0 20 * * ? *)", "UTC", "1", "1"] }
    error_message = "The schedules are wrong."
  }
}

run "scaling_only_by_time" {
  command   = apply
  state_key = "concurrency"

  variables {
    provisioned_concurrency = 2
    provisioned_scaling     = { max = 4, by_load = false, schedules = { morning = { expression = "cron(0 7 * * ? *)", min = 4, max = 4 } } }
  }

  assert {
    condition     = length(aws_appautoscaling_policy.this) == 0 && length(aws_appautoscaling_scheduled_action.this) == 1 && aws_appautoscaling_target.this[0].max_capacity == 4
    error_message = "by_load = false must leave only the schedules, and a new max must count."
  }
}

run "scaling_off_again" {
  command   = apply
  state_key = "concurrency"

  variables {
    provisioned_concurrency = 3
  }

  assert {
    condition     = length(aws_appautoscaling_target.this) + length(aws_appautoscaling_policy.this) + length(aws_appautoscaling_scheduled_action.this) + length(aws_lambda_provisioned_concurrency_config.scaled) == 0 && aws_lambda_provisioned_concurrency_config.this[0].provisioned_concurrent_executions == 3
    error_message = "Without provisioned_scaling the number must be fixed again."
  }
}

run "snap_start" {
  command   = apply
  state_key = "snap_start"

  variables {
    runtime    = "java25"
    handler    = "shop.Handler::run"
    snap_start = true
    code       = { managed_by = "terraform", s3 = { bucket = "shop-code", key = "orders/1.zip", version = "v1" } }
  }

  assert {
    condition     = aws_lambda_function.terraform[0].snap_start[0].apply_on == "PublishedVersions"
    error_message = "SnapStart is off."
  }
}

run "durable" {
  command   = apply
  state_key = "durable"

  variables {
    durable = { execution_timeout = 31622400, retention_days = 90 }
    alerts  = { failed = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:on-call" }, all = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:on-call", events = ["RUNNING"], enabled = false } }
  }

  assert {
    condition     = aws_lambda_function.pipeline[0].durable_config[0].execution_timeout == 31622400 && aws_lambda_function.pipeline[0].durable_config[0].retention_period == 90 && aws_lambda_function.pipeline[0].durable_config[0].kms_key_arn == "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
    error_message = "The durable settings are wrong."
  }

  assert {
    condition     = one([for item in local.statements : item if try(item.Sid, "-") == "SaveProgress"]).Resource == "arn:aws:lambda:us-east-1:111122223333:function:shop-prod-orders:*" && jsonencode(one([for item in local.statements : item if try(item.Sid, "-") == "UseKeys"]).Resource) == jsonencode(["arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"])
    error_message = "The rights for durable runs are wrong."
  }

  assert {
    condition     = aws_cloudwatch_event_rule.alert["failed"].event_pattern == jsonencode({ source = ["aws.lambda"], detail-type = ["Durable Execution Status Change"], detail = { functionArn = ["arn:aws:lambda:us-east-1:111122223333:function:shop-prod-orders", { prefix = "arn:aws:lambda:us-east-1:111122223333:function:shop-prod-orders:" }], status = ["FAILED", "TIMED_OUT"] } })
    error_message = "The alert takes events of other functions."
  }

  assert {
    condition     = aws_cloudwatch_event_rule.alert["failed"].state == "ENABLED" && aws_cloudwatch_event_rule.alert["all"].state == "DISABLED" && aws_cloudwatch_event_target.alert["failed"].arn == "arn:aws:sns:us-east-1:111122223333:on-call"
    error_message = "The alert goes to the wrong place."
  }
}

run "tenant_isolation" {
  command   = apply
  state_key = "tenant_isolation"

  variables {
    tenant_isolation = true
  }

  assert {
    condition     = aws_lambda_function.pipeline[0].tenancy_config[0].tenant_isolation_mode == "PER_TENANT"
    error_message = "Tenants are not kept apart."
  }
}

run "layers" {
  command   = apply
  state_key = "layers"

  variables {
    layer_arns                    = ["arn:aws:lambda:us-east-1:444455556666:layer:tools:7"]
    insights_layer_arn            = "arn:aws:lambda:us-east-1:580247275435:layer:LambdaInsightsExtension-Arm64:31"
    application_signals_layer_arn = "arn:aws:lambda:us-east-1:444455556666:layer:Otel:5"
    layers                        = { shared = { s3 = { bucket = "shop-code", key = "shared.zip", version = "v2" }, description = "Shared", license = "MIT", accounts = ["444455556666"], organization_id = "o-a1b2c3d4e5" }, more = { file = "tests/code.zip", runtimes = ["nodejs22.x", "nodejs24.x"] } }
  }

  assert {
    condition     = length(aws_lambda_function.pipeline[0].layers) == 5 && aws_lambda_function.pipeline[0].layers[2] == "arn:aws:lambda:us-east-1:444455556666:layer:tools:7" && aws_lambda_function.pipeline[0].environment[0].variables["AWS_LAMBDA_EXEC_WRAPPER"] == "/opt/otel-instrument"
    error_message = "The layers are wrong."
  }

  assert {
    condition     = aws_lambda_layer_version.this["shared"].layer_name == "shop-prod-orders-shared" && aws_lambda_layer_version.this["shared"].s3_bucket == "shop-code" && aws_lambda_layer_version.this["shared"].s3_key == "shared.zip" && aws_lambda_layer_version.this["shared"].s3_object_version == "v2" && aws_lambda_layer_version.this["shared"].license_info == "MIT" && aws_lambda_layer_version.this["shared"].description == "Shared" && jsonencode(aws_lambda_layer_version.this["shared"].compatible_runtimes) == jsonencode(["nodejs24.x"])
    error_message = "The layer from S3 is wrong."
  }

  assert {
    condition     = aws_lambda_layer_version.this["more"].source_code_hash == filebase64sha256("tests/code.zip") && aws_lambda_layer_version.this["more"].filename == "tests/code.zip" && length(aws_lambda_layer_version.this["more"].compatible_runtimes) == 2 && jsonencode(aws_lambda_layer_version.this["more"].compatible_architectures) == jsonencode(["arm64"])
    error_message = "The layer from a file is wrong."
  }

  assert {
    condition     = length(aws_lambda_layer_version_permission.this) == 2 && aws_lambda_layer_version_permission.this["shared/444455556666"].principal == "444455556666" && aws_lambda_layer_version_permission.this["shared/444455556666"].organization_id == null && aws_lambda_layer_version_permission.this["shared/organization"].principal == "*" && aws_lambda_layer_version_permission.this["shared/organization"].organization_id == "o-a1b2c3d4e5"
    error_message = "The layer is shared with the wrong accounts."
  }

  assert {
    condition     = length(output.layer_arns) == 2
    error_message = "The layer ARNs are missing."
  }

  assert {
    condition     = length(module.role.policy_arns) == 0 && contains([for item in local.statements : try(item.Sid, "-")], "WriteTraces")
    error_message = "The rights for Application Signals are missing."
  }
}

run "network" {
  command   = apply
  state_key = "network"

  variables {
    network     = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"] }
    file_system = { arn = "arn:aws:elasticfilesystem:us-east-1:111122223333:access-point/fsap-0123456789abcdef0", path = "/mnt/data" }
  }

  assert {
    condition     = length(aws_lambda_function.pipeline[0].vpc_config[0].subnet_ids) == 2 && length(aws_lambda_function.pipeline[0].vpc_config[0].security_group_ids) == 1 && aws_lambda_function.pipeline[0].vpc_config[0].ipv6_allowed_for_dual_stack == false
    error_message = "The network is wrong."
  }

  assert {
    condition     = aws_lambda_function.pipeline[0].file_system_config[0].local_mount_path == "/mnt/data" && aws_lambda_function.pipeline[0].file_system_config[0].arn == "arn:aws:elasticfilesystem:us-east-1:111122223333:access-point/fsap-0123456789abcdef0"
    error_message = "The file system is wrong."
  }

  assert {
    condition     = jsonencode([for item in local.statements : try(item.Sid, "-")]) == jsonencode(["WriteLogs", "UseNetwork", "MountFiles"])
    error_message = "The statements are wrong."
  }

  assert {
    condition     = jsonencode(one([for item in local.statements : item if try(item.Sid, "-") == "MountFiles"]).Action) == jsonencode(["elasticfilesystem:ClientMount", "elasticfilesystem:ClientWrite"]) && one([for item in local.statements : item if try(item.Sid, "-") == "MountFiles"]).Condition.StringEquals["elasticfilesystem:AccessPointArn"] == "arn:aws:elasticfilesystem:us-east-1:111122223333:access-point/fsap-0123456789abcdef0"
    error_message = "The role mounts more than the access point."
  }
}

run "network_one_zone_allowed" {
  command   = apply
  state_key = "network_one_zone_allowed"

  providers = {
    aws     = aws.one_zone
    archive = archive
  }

  variables {
    network = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"], multi_az = false, ipv6 = true }
  }

  assert {
    condition     = aws_lambda_function.pipeline[0].vpc_config[0].ipv6_allowed_for_dual_stack == true
    error_message = "IPv6 is off."
  }
}

run "s3_files" {
  command   = apply
  state_key = "s3_files"

  variables {
    network     = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"] }
    file_system = { arn = "arn:aws:s3files:us-east-1:111122223333:file-system/fs-0123456789abcdef0/access-point/fsap-0123456789abcdef0", path = "/mnt/data", read_only = true, bucket_arn = "arn:aws:s3:::shop-files", bucket_kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/33333333-3333-4333-8333-333333333333" }
  }

  assert {
    condition     = contains(local.read_keys, "arn:aws:kms:us-east-1:111122223333:key/33333333-3333-4333-8333-333333333333")
    error_message = "A bucket with its own key can be read directly only with a right on this key."
  }

  assert {
    condition     = jsonencode(one([for item in local.statements : item if try(item.Sid, "-") == "MountS3Files"]).Action) == jsonencode(["s3files:ClientMount"]) && one([for item in local.statements : item if try(item.Sid, "-") == "MountS3Files"]).Resource == "arn:aws:s3files:us-east-1:111122223333:file-system/fs-0123456789abcdef0" && one([for item in local.statements : item if try(item.Sid, "-") == "ReadBucket"]).Resource == "arn:aws:s3:::shop-files/*"
    error_message = "The rights for S3 Files are wrong."
  }
}

run "capacity_own" {
  command   = apply
  state_key = "capacity"

  variables {
    memory_size       = 4096
    capacity_provider = { create = { subnet_ids = ["subnet-0a1b2c3d4e5f60001"], security_group_ids = ["sg-0a1b2c3d4e5f60001"], max_vcpus = 16, instance_types = ["m8g.*"], cpu_target = 60 }, min_copies = 1, max_copies = 5, memory_per_vcpu = 4, max_concurrency = 20, gpu_memory = 6 }
  }

  assert {
    condition     = aws_lambda_function.pipeline[0].publish_to == "LATEST_PUBLISHED" && aws_lambda_function.pipeline[0].capacity_provider_config[0].lambda_managed_instances_capacity_provider_config[0].capacity_provider_arn == "arn:aws:lambda:us-east-1:111122223333:capacity-provider:shop-prod-orders" && aws_lambda_function.pipeline[0].capacity_provider_config[0].lambda_managed_instances_capacity_provider_config[0].per_execution_environment_max_concurrency == 20 && aws_lambda_function.pipeline[0].capacity_provider_config[0].lambda_managed_instances_capacity_provider_config[0].execution_environment_memory_gib_per_vcpu == 4 && aws_lambda_function.pipeline[0].accelerator_config[0].accelerator_memory_size == 6
    error_message = "The function does not use the servers."
  }

  assert {
    condition     = aws_lambda_capacity_provider.this[0].name == "shop-prod-orders" && aws_lambda_capacity_provider.this[0].kms_key_arn == "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e" && aws_lambda_capacity_provider.this[0].instance_requirements[0].architectures[0] == "arm64" && aws_lambda_capacity_provider.this[0].instance_requirements[0].allowed_instance_types[0] == "m8g.*" && aws_lambda_capacity_provider.this[0].capacity_provider_scaling_config[0].max_vcpu_count == 16 && aws_lambda_capacity_provider.this[0].capacity_provider_scaling_config[0].scaling_mode == "Manual" && aws_lambda_capacity_provider.this[0].capacity_provider_scaling_config[0].scaling_policies[0].target_value == 60
    error_message = "The capacity provider is wrong."
  }

  assert {
    condition     = aws_lambda_function_scaling_config.this[0].qualifier == "$LATEST.PUBLISHED" && aws_lambda_function_scaling_config.this[0].function_scaling_config[0].min_execution_environments == 1 && aws_lambda_function_scaling_config.this[0].function_scaling_config[0].max_execution_environments == 5
    error_message = "The copies are wrong."
  }

  assert {
    condition     = length(aws_lambda_alias.pipeline) == 0 && output.alias_arn == "arn:aws:lambda:us-east-1:111122223333:function:shop-prod-orders" && output.invoke_arn == "invoke-function" && output.capacity_provider_arn != null
    error_message = "The callers use the wrong ARN."
  }

  assert {
    condition     = module.capacity_log_group[0].name == "/aws/lambda/capacity-provider/shop-prod-orders"
    error_message = "Lambda would make the log group of the servers by itself, without the key and an end date."
  }
}

run "capacity_auto" {
  command   = apply
  state_key = "capacity_auto"

  variables {
    memory_size       = 4096
    capacity_provider = { create = { subnet_ids = ["subnet-0a1b2c3d4e5f60001"], security_group_ids = ["sg-0a1b2c3d4e5f60001"], max_vcpus = 16 } }
  }

  assert {
    condition     = aws_lambda_capacity_provider.this[0].capacity_provider_scaling_config[0].scaling_mode == "Auto"
    error_message = "The scaling is wrong."
  }
}

run "capacity_existing" {
  command   = apply
  state_key = "capacity_existing"

  variables {
    memory_size       = 32768
    timeout           = 5400
    async             = {}
    capacity_provider = { arn = "arn:aws:lambda:us-east-1:111122223333:capacity-provider:shared" }
  }

  assert {
    condition     = length(aws_lambda_capacity_provider.this) == 0 && length(module.operator_role) == 0 && length(module.capacity_log_group) == 0 && local.capacity_provider_arn == "arn:aws:lambda:us-east-1:111122223333:capacity-provider:shared" && length(aws_lambda_function_event_invoke_config.this) == 1
    error_message = "The existing capacity provider is not used."
  }
}

run "source_sqs" {
  command   = apply
  state_key = "sqs"

  variables {
    event_sources = { orders = { type = "sqs", arn = "arn:aws:sqs:us-east-1:111122223333:orders", batch_size = 100, window_seconds = 5, max_concurrency = 5, metrics = ["EventCount"], filters = [jsonencode({ body = { kind = ["order"] } })] } }
  }

  assert {
    condition     = aws_lambda_event_source_mapping.this["orders"].function_name == "arn:aws:lambda:us-east-1:111122223333:function:shop-prod-orders:live" && aws_lambda_event_source_mapping.this["orders"].event_source_arn == "arn:aws:sqs:us-east-1:111122223333:orders" && aws_lambda_event_source_mapping.this["orders"].batch_size == 100 && aws_lambda_event_source_mapping.this["orders"].maximum_batching_window_in_seconds == 5 && aws_lambda_event_source_mapping.this["orders"].scaling_config[0].maximum_concurrency == 5 && aws_lambda_event_source_mapping.this["orders"].kms_key_arn == "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e" && aws_lambda_event_source_mapping.this["orders"].enabled == true
    error_message = "The queue is wrong."
  }

  assert {
    condition     = jsonencode(aws_lambda_event_source_mapping.this["orders"].function_response_types) == jsonencode(["ReportBatchItemFailures"]) && one(aws_lambda_event_source_mapping.this["orders"].filter_criteria[0].filter).pattern == jsonencode({ body = { kind = ["order"] } }) && length(aws_lambda_event_source_mapping.this["orders"].metrics_config) == 1 && aws_lambda_event_source_mapping.this["orders"].starting_position == null
    error_message = "The queue options are wrong."
  }

  assert {
    condition     = jsonencode([for item in local.statements : try(item.Sid, "-")]) == jsonencode(["WriteLogs", "ReadSqs", "UseKeys"]) && jsonencode(one([for item in local.statements : item if try(item.Sid, "-") == "ReadSqs"]).Resource) == jsonencode(["arn:aws:sqs:us-east-1:111122223333:orders"])
    error_message = "The role reads other queues."
  }
}

run "source_removed" {
  command   = apply
  state_key = "sqs"

  assert {
    condition     = length(aws_lambda_event_source_mapping.this) == 0 && jsonencode([for item in local.statements : try(item.Sid, "-")]) == jsonencode(["WriteLogs"])
    error_message = "The queue or its rights stay."
  }
}

run "source_sqs_pollers" {
  command   = apply
  state_key = "source_sqs_pollers"

  variables {
    event_sources = { orders = { type = "sqs", arn = "arn:aws:sqs:us-east-1:111122223333:orders.fifo", batch_size = 100, window_seconds = 1, partial_failures = false, enabled = false, pollers = { min = 2, max = 2000 } } }
  }

  assert {
    condition     = aws_lambda_event_source_mapping.this["orders"].provisioned_poller_config[0].minimum_pollers == 2 && aws_lambda_event_source_mapping.this["orders"].provisioned_poller_config[0].maximum_pollers == 2000 && aws_lambda_event_source_mapping.this["orders"].function_response_types == null && aws_lambda_event_source_mapping.this["orders"].enabled == false && aws_lambda_event_source_mapping.this["orders"].kms_key_arn == null
    error_message = "The pollers are wrong."
  }
}

run "source_streams" {
  command   = apply
  state_key = "source_streams"

  variables {
    event_sources = {
      table  = { type = "dynamodb", arn = "arn:aws:dynamodb:us-east-1:111122223333:table/orders/stream/2026" }
      clicks = { type = "kinesis", arn = "arn:aws:kinesis:us-east-1:111122223333:stream/clicks", kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/22222222-2222-4222-8222-222222222222", start = "AT_TIMESTAMP", start_time = "2026-01-31T08:00:00Z", split_on_error = false, retries = 2, max_age_seconds = 60, parallel = 10, tumbling_window_seconds = 900, on_failure = { arn = "arn:aws:sqs:us-east-1:111122223333:failed" } }
    }
  }

  assert {
    condition     = aws_lambda_event_source_mapping.this["table"].starting_position == "TRIM_HORIZON" && aws_lambda_event_source_mapping.this["table"].bisect_batch_on_function_error == true && aws_lambda_event_source_mapping.this["table"].maximum_retry_attempts == -1 && aws_lambda_event_source_mapping.this["table"].maximum_record_age_in_seconds == -1
    error_message = "Records could get lost without a target for failures."
  }

  assert {
    condition     = aws_lambda_event_source_mapping.this["clicks"].starting_position == "AT_TIMESTAMP" && aws_lambda_event_source_mapping.this["clicks"].starting_position_timestamp == "2026-01-31T08:00:00Z" && aws_lambda_event_source_mapping.this["clicks"].bisect_batch_on_function_error == false && aws_lambda_event_source_mapping.this["clicks"].maximum_retry_attempts == 2 && aws_lambda_event_source_mapping.this["clicks"].maximum_record_age_in_seconds == 60 && aws_lambda_event_source_mapping.this["clicks"].parallelization_factor == 10 && aws_lambda_event_source_mapping.this["clicks"].tumbling_window_in_seconds == 900 && aws_lambda_event_source_mapping.this["clicks"].destination_config[0].on_failure[0].destination_arn == "arn:aws:sqs:us-east-1:111122223333:failed"
    error_message = "The stream options are wrong."
  }

  assert {
    condition     = jsonencode([for item in local.statements : try(item.Sid, "-")]) == jsonencode(["WriteLogs", "ReadDynamodb", "ReadKinesis", "FindStreams", "SendSqs", "UseKeys", "UseTargetKeys"])
    error_message = "The statements are wrong."
  }

  assert {
    condition     = jsonencode(one([for item in local.statements : item if try(item.Sid, "-") == "UseKeys"]).Resource) == jsonencode(["arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e", "arn:aws:kms:us-east-1:111122223333:key/22222222-2222-4222-8222-222222222222"]) && jsonencode(one([for item in local.statements : item if try(item.Sid, "-") == "UseTargetKeys"]).Resource) == jsonencode(["arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"])
    error_message = "The keys are wrong."
  }
}

run "stream_retries_with_target" {
  command   = apply
  state_key = "stream_retries_with_target"

  variables {
    event_sources = { table = { type = "dynamodb", arn = "arn:aws:dynamodb:us-east-1:111122223333:table/orders/stream/2026", on_failure = { arn = "arn:aws:sns:us-east-1:111122223333:failed" } } }
  }

  assert {
    condition     = aws_lambda_event_source_mapping.this["table"].maximum_retry_attempts == 5
    error_message = "The retries are wrong."
  }
}

run "source_msk" {
  command   = apply
  state_key = "source_msk"

  variables {
    event_sources = {
      iam   = { type = "msk", arn = "arn:aws:kafka:us-east-1:111122223333:cluster/shop/abc-1", topic = "orders", consumer_group_id = "shop", metrics = ["KafkaMetrics"], pollers = { min = 1, max = 5, group = "shared" }, on_failure = { arn = "arn:aws:s3:::shop-failed" } }
      scram = { type = "msk", arn = "arn:aws:kafka:us-east-1:111122223333:cluster/shop/abc-1", topic = "orders", login = "SASL_SCRAM_512_AUTH", secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:AmazonMSK_a-a1b2c3", secret_kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/22222222-2222-4222-8222-222222222222" }
    }
  }

  assert {
    condition     = jsonencode(aws_lambda_event_source_mapping.this["iam"].topics) == jsonencode(["orders"]) && aws_lambda_event_source_mapping.this["iam"].amazon_managed_kafka_event_source_config[0].consumer_group_id == "shop" && length(aws_lambda_event_source_mapping.this["iam"].source_access_configuration) == 0 && aws_lambda_event_source_mapping.this["iam"].provisioned_poller_config[0].poller_group_name == "shared"
    error_message = "MSK with IAM is wrong."
  }

  assert {
    condition     = one(aws_lambda_event_source_mapping.this["scram"].source_access_configuration).type == "SASL_SCRAM_512_AUTH" && one(aws_lambda_event_source_mapping.this["scram"].source_access_configuration).uri == "arn:aws:secretsmanager:us-east-1:111122223333:secret:AmazonMSK_a-a1b2c3"
    error_message = "MSK with a password is wrong."
  }

  assert {
    condition     = jsonencode([for item in local.statements : item.Resource if item.Action[0] == "kafka-cluster:ReadData"]) == jsonencode(["arn:aws:kafka:us-east-1:111122223333:topic/shop/abc-1/orders"]) && jsonencode([for item in local.statements : item.Resource if item.Action[0] == "kafka-cluster:AlterGroup"]) == jsonencode(["arn:aws:kafka:us-east-1:111122223333:group/shop/abc-1/shop"])
    error_message = "The role reads other topics."
  }

  assert {
    condition     = one([for item in local.statements : item if try(item.Sid, "-") == "FindLoginScram"]).Resource == "arn:aws:kafka:us-east-1:111122223333:cluster/shop/abc-1" && one([for item in local.statements : item if try(item.Sid, "-") == "ReachSources"]).Resource == "*" && one([for item in local.statements : item if try(item.Sid, "-") == "SendS3"]).Condition.StringEquals["s3:ResourceAccount"] == "111122223333" && jsonencode(one([for item in local.statements : item if try(item.Sid, "-") == "SendS3"]).Resource) == jsonencode(["arn:aws:s3:::shop-failed", "arn:aws:s3:::shop-failed/*"])
    error_message = "The rights for MSK are wrong."
  }
}

run "source_kafka" {
  command   = apply
  state_key = "source_kafka"

  variables {
    event_sources = { own = { type = "kafka", topic = "orders", brokers = ["b1.example.com:9096", "b2.example.com:9096"], login = "SASL_SCRAM_256_AUTH", secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:kafka-a1b2c3", root_ca_secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:ca-a1b2c3", subnet_ids = ["subnet-0a1b2c3d4e5f60001"], security_group_ids = ["sg-0a1b2c3d4e5f60001"], consumer_group_id = "shop" } }
  }

  assert {
    condition     = aws_lambda_event_source_mapping.this["own"].self_managed_event_source[0].endpoints["KAFKA_BOOTSTRAP_SERVERS"] == "b1.example.com:9096,b2.example.com:9096" && length(aws_lambda_event_source_mapping.this["own"].source_access_configuration) == 4 && aws_lambda_event_source_mapping.this["own"].self_managed_kafka_event_source_config[0].consumer_group_id == "shop" && aws_lambda_event_source_mapping.this["own"].event_source_arn == null
    error_message = "Own Kafka is wrong."
  }

  assert {
    condition     = contains([for item in aws_lambda_event_source_mapping.this["own"].source_access_configuration : item.uri], "subnet:subnet-0a1b2c3d4e5f60001") && contains([for item in aws_lambda_event_source_mapping.this["own"].source_access_configuration : item.uri], "security_group:sg-0a1b2c3d4e5f60001")
    error_message = "The network of Kafka is wrong."
  }

  assert {
    condition     = jsonencode([for item in local.statements : try(item.Sid, "-")]) == jsonencode(["WriteLogs", "ReachSources", "ReadSecrets", "UseKeys"]) && length(one([for item in local.statements : item if try(item.Sid, "-") == "ReadSecrets"]).Resource) == 2
    error_message = "The rights for Kafka are wrong."
  }
}

run "source_mq_documentdb" {
  command   = apply
  state_key = "source_mq_documentdb"

  variables {
    timeout = 840
    event_sources = {
      rabbit = { type = "mq", arn = "arn:aws:mq:us-east-1:111122223333:broker:shop:b-1", queue = "orders", virtual_host = "/shop", secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:mq-a1b2c3" }
      docs   = { type = "documentdb", arn = "arn:aws:rds:us-east-1:111122223333:cluster:shop", database = "shop", collection = "orders", full_document = true, secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:docs-a1b2c3" }
    }
  }

  assert {
    condition     = jsonencode(aws_lambda_event_source_mapping.this["rabbit"].queues) == jsonencode(["orders"]) && length(aws_lambda_event_source_mapping.this["rabbit"].source_access_configuration) == 2 && aws_lambda_event_source_mapping.this["rabbit"].starting_position == null
    error_message = "The broker is wrong."
  }

  assert {
    condition     = aws_lambda_event_source_mapping.this["docs"].document_db_event_source_config[0].database_name == "shop" && aws_lambda_event_source_mapping.this["docs"].document_db_event_source_config[0].collection_name == "orders" && aws_lambda_event_source_mapping.this["docs"].document_db_event_source_config[0].full_document == "UpdateLookup" && aws_lambda_event_source_mapping.this["docs"].starting_position == "TRIM_HORIZON" && one(aws_lambda_event_source_mapping.this["docs"].source_access_configuration).type == "BASIC_AUTH"
    error_message = "DocumentDB is wrong."
  }

  assert {
    condition     = jsonencode([for item in local.statements : try(item.Sid, "-")]) == jsonencode(["WriteLogs", "ReadMq", "FindClusters", "ReachSources", "ReadSecrets", "UseKeys"])
    error_message = "The statements are wrong."
  }
}

run "async" {
  command   = apply
  state_key = "async"

  variables {
    async = { max_age_seconds = 60, retries = 0, on_failure = { arn = "arn:aws:s3:::shop-failed", kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/22222222-2222-4222-8222-222222222222" }, on_success = { arn = "arn:aws:events:us-east-1:111122223333:event-bus/shop" } }
  }

  assert {
    condition     = length(aws_lambda_function_event_invoke_config.this) == 2 && aws_lambda_function_event_invoke_config.this["alias"].qualifier == "live" && aws_lambda_function_event_invoke_config.this["function"].qualifier == null
    error_message = "The function without the alias has other settings."
  }

  assert {
    condition     = aws_lambda_function_event_invoke_config.this["alias"].maximum_event_age_in_seconds == 60 && aws_lambda_function_event_invoke_config.this["alias"].maximum_retry_attempts == 0 && aws_lambda_function_event_invoke_config.this["alias"].destination_config[0].on_failure[0].destination == "arn:aws:s3:::shop-failed" && aws_lambda_function_event_invoke_config.this["alias"].destination_config[0].on_success[0].destination == "arn:aws:events:us-east-1:111122223333:event-bus/shop"
    error_message = "The settings are wrong."
  }

  assert {
    condition     = jsonencode([for item in local.statements : try(item.Sid, "-")]) == jsonencode(["WriteLogs", "SendEvents", "SendS3", "UseKeys", "UseTargetKeys"]) && jsonencode(one([for item in local.statements : item if try(item.Sid, "-") == "UseTargetKeys"]).Resource) == jsonencode(["arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e", "arn:aws:kms:us-east-1:111122223333:key/22222222-2222-4222-8222-222222222222"])
    error_message = "The rights are wrong."
  }
}

run "async_function_and_topic" {
  command   = apply
  state_key = "async_function_and_topic"

  variables {
    async = { on_failure = { arn = "arn:aws:sns:us-east-1:111122223333:failed" }, on_success = { arn = "arn:aws:lambda:us-east-1:111122223333:function:next:live" } }
  }

  assert {
    condition     = jsonencode([for item in local.statements : try(item.Sid, "-")]) == jsonencode(["WriteLogs", "SendLambda", "SendSns", "UseKeys", "UseTargetKeys"])
    error_message = "The rights are wrong."
  }
}

run "async_plain" {
  command   = apply
  state_key = "async_plain"

  variables {
    async = {}
  }

  assert {
    condition     = length(aws_lambda_function_event_invoke_config.this["alias"].destination_config) == 0 && aws_lambda_function_event_invoke_config.this["alias"].maximum_event_age_in_seconds == 21600 && aws_lambda_function_event_invoke_config.this["alias"].maximum_retry_attempts == 2
    error_message = "The defaults are wrong."
  }
}

run "permissions" {
  command   = apply
  state_key = "permissions"

  variables {
    invoke_permissions = {
      rule    = { principal = "events.amazonaws.com", source_arn = "arn:aws:events:us-east-1:111122223333:rule/new" }
      bucket  = { principal = "s3.amazonaws.com", source_arn = "arn:aws:s3:::shop", source_account = "111122223333" }
      partner = { principal = "444455556666" }
      company = { principal = "*", organization_id = "o-a1b2c3d4e5" }
    }
  }

  assert {
    condition     = length(aws_lambda_permission.invoke) == 4 && aws_lambda_permission.invoke["rule"].action == "lambda:InvokeFunction" && aws_lambda_permission.invoke["rule"].qualifier == "live" && aws_lambda_permission.invoke["rule"].principal == "events.amazonaws.com" && aws_lambda_permission.invoke["rule"].source_arn == "arn:aws:events:us-east-1:111122223333:rule/new" && aws_lambda_permission.invoke["rule"].statement_id == "rule"
    error_message = "The rule may not call the alias."
  }

  assert {
    condition     = aws_lambda_permission.invoke["bucket"].source_account == "111122223333" && aws_lambda_permission.invoke["partner"].principal == "444455556666" && aws_lambda_permission.invoke["company"].principal == "*" && aws_lambda_permission.invoke["company"].principal_org_id == "o-a1b2c3d4e5"
    error_message = "The other callers are wrong."
  }
}

run "resource_policy" {
  command   = apply
  state_key = "policy"

  variables {
    resource_policy = jsonencode({ Version = "2012-10-17", Statement = [] })
  }

  assert {
    condition     = aws_lambda_resource_policy.this[0].resource_arn == "arn:aws:lambda:us-east-1:111122223333:function:shop-prod-orders:live" && length(aws_lambda_permission.invoke) == 0
    error_message = "The policy is on the wrong resource."
  }
}

run "url_private" {
  command   = apply
  state_key = "url_private"

  variables {
    function_url = { principals = { web = "arn:aws:iam::111122223333:role/web" }, stream = true, cors = { allow_origins = ["https://shop.example.com"], allow_methods = ["GET"], allow_headers = ["x-a"], expose_headers = ["x-b"], allow_credentials = true, max_age = 86400 } }
  }

  assert {
    condition     = aws_lambda_function_url.this[0].authorization_type == "AWS_IAM" && aws_lambda_function_url.this[0].invoke_mode == "RESPONSE_STREAM" && aws_lambda_function_url.this[0].qualifier == "live" && aws_lambda_function_url.this[0].cors[0].allow_credentials == true && aws_lambda_function_url.this[0].cors[0].max_age == 86400 && length(aws_lambda_function_url.this[0].cors[0].allow_origins) == 1 && length(aws_lambda_function_url.this[0].cors[0].allow_methods) == 1 && length(aws_lambda_function_url.this[0].cors[0].allow_headers) == 1 && length(aws_lambda_function_url.this[0].cors[0].expose_headers) == 1
    error_message = "The address is wrong."
  }

  assert {
    condition     = aws_lambda_permission.url["web"].qualifier == "live" && aws_lambda_permission.url_invoke["web"].qualifier == "live" && aws_lambda_permission.url["web"].action == "lambda:InvokeFunctionUrl" && aws_lambda_permission.url["web"].function_url_auth_type == "AWS_IAM" && aws_lambda_permission.url["web"].principal == "arn:aws:iam::111122223333:role/web" && aws_lambda_permission.url_invoke["web"].action == "lambda:InvokeFunction" && aws_lambda_permission.url_invoke["web"].invoked_via_function_url == true
    error_message = "The caller needs both permissions."
  }
}

run "url_default" {
  command   = apply
  state_key = "url_default"

  variables {
    function_url = {}
  }

  assert {
    condition     = aws_lambda_function_url.this[0].authorization_type == "AWS_IAM" && aws_lambda_function_url.this[0].invoke_mode == "BUFFERED" && length(aws_lambda_function_url.this[0].cors) == 0 && length(aws_lambda_permission.url) == 0
    error_message = "The address is open."
  }
}

run "url_public" {
  command   = apply
  state_key = "url_public"

  variables {
    function_url = { public = true }
  }

  assert {
    condition     = aws_lambda_function_url.this[0].authorization_type == "NONE"
    error_message = "The address is not public."
  }
}

run "invocation" {
  command   = apply
  state_key = "invocation"

  variables {
    invocation = { input = jsonencode({ job = "seed" }), triggers = { version = "1" } }
  }

  assert {
    condition     = aws_lambda_invocation.this[0].lifecycle_scope == "CREATE_ONLY" && aws_lambda_invocation.this[0].qualifier == "live" && aws_lambda_invocation.this[0].triggers["version"] == "1" && aws_lambda_invocation.this[0].input == jsonencode({ job = "seed" })
    error_message = "The call is wrong."
  }
}

run "invocation_every_change" {
  command   = apply
  state_key = "invocation_every_change"

  variables {
    invocation = { every_change = true }
  }

  assert {
    condition     = aws_lambda_invocation.this[0].lifecycle_scope == "CRUD" && aws_lambda_invocation.this[0].input == "{}"
    error_message = "The call is wrong."
  }
}

run "deployer" {
  command   = apply
  state_key = "deployer"

  variables {
    deployer = { principal_arns = { ci = "arn:aws:iam::111122223333:role/ci" }, artifacts = { bucket_arn = "arn:aws:s3:::shop-code", kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/22222222-2222-4222-8222-222222222222" }, repository_arn = { arn = "arn:aws:ecr:us-east-1:111122223333:repository/shop/orders" } }
  }

  assert {
    condition     = jsonencode(one([for item in local.deployer_statements : item if item.Sid == "ReleaseCode"]).Resource) == jsonencode(["arn:aws:lambda:us-east-1:111122223333:function:shop-prod-orders", "arn:aws:lambda:us-east-1:111122223333:function:shop-prod-orders:*"]) && jsonencode(one([for item in local.deployer_statements : item if item.Sid == "DeleteOldVersions"]).Resource) == jsonencode(["arn:aws:lambda:us-east-1:111122223333:function:shop-prod-orders:*"]) && !contains(one([for item in local.deployer_statements : item if item.Sid == "ReleaseCode"]).Action, "lambda:DeleteFunction") && !contains(one([for item in local.deployer_statements : item if item.Sid == "ReleaseCode"]).Action, "lambda:UpdateFunctionConfiguration")
    error_message = "The pipeline may do too much."
  }

  assert {
    condition     = one([for item in local.deployer_statements : item if item.Sid == "StoreZips"]).Resource == "arn:aws:s3:::shop-code/shop-prod-orders/*" && jsonencode(one([for item in local.deployer_statements : item if item.Sid == "FindZips"]).Condition.StringLike["s3:prefix"]) == jsonencode(["shop-prod-orders/*"]) && one([for item in local.deployer_statements : item if item.Sid == "PushImages"]).Resource == "arn:aws:ecr:us-east-1:111122223333:repository/shop/orders"
    error_message = "The pipeline reaches other files or images."
  }

  assert {
    condition     = jsonencode(one([for item in local.deployer_statements : item if item.Sid == "UseKeys"]).Resource) == jsonencode(["arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e", "arn:aws:kms:us-east-1:111122223333:key/22222222-2222-4222-8222-222222222222"]) && jsonencode(one([for item in local.deployer_statements : item if item.Sid == "UseKeys"]).Condition.StringEquals["kms:ViaService"]) == jsonencode(["lambda.us-east-1.amazonaws.com", "s3.us-east-1.amazonaws.com"])
    error_message = "The keys are wrong."
  }

  assert {
    condition     = output.deployer_role_arn == "arn:aws:iam::111122223333:role/mocked"
    error_message = "The role is missing."
  }
}

run "deployer_small" {
  command   = apply
  state_key = "deployer_small"

  variables {
    encryption  = "aws_key"
    kms_key_arn = null
    deployer    = { principal_arns = { ci = "arn:aws:iam::111122223333:role/ci" } }
  }

  assert {
    condition     = jsonencode(local.deployer_statements[*].Sid) == jsonencode(["ReleaseCode", "DeleteOldVersions"])
    error_message = "The pipeline may do too much."
  }
}

run "deployer_prefix" {
  command   = apply
  state_key = "deployer_prefix"

  variables {
    deployer = { principal_arns = { ci = "arn:aws:iam::111122223333:role/ci" }, artifacts = { bucket_arn = "arn:aws:s3:::shop-code", prefix = "apps/orders" } }
  }

  assert {
    condition     = one([for item in local.deployer_statements : item if item.Sid == "StoreZips"]).Resource == "arn:aws:s3:::shop-code/apps/orders/*"
    error_message = "The folder is wrong."
  }
}

run "release_canary" {
  command   = apply
  state_key = "release"

  variables {
    release  = { alarm_names = ["shop-prod-orders-lambda-errors"], hook_arns = { smoke = "arn:aws:lambda:us-east-1:111122223333:function:shop-prod-smoke" } }
    deployer = { principal_arns = { ci = "arn:aws:iam::111122223333:role/ci" } }
  }

  assert {
    condition     = aws_codedeploy_app.this[0].name == "shop-prod-orders" && aws_codedeploy_app.this[0].compute_platform == "Lambda" && aws_codedeploy_app.this[0].tags["Application"] == "shop" && aws_codedeploy_deployment_config.this[0].compute_platform == "Lambda" && aws_codedeploy_deployment_config.this[0].deployment_config_name == "shop-prod-orders-canary-10-10" && aws_codedeploy_deployment_config.this[0].traffic_routing_config[0].type == "TimeBasedCanary" && aws_codedeploy_deployment_config.this[0].traffic_routing_config[0].time_based_canary[0].percentage == 10 && aws_codedeploy_deployment_config.this[0].traffic_routing_config[0].time_based_canary[0].interval == 10 && length(aws_codedeploy_deployment_config.this[0].traffic_routing_config[0].time_based_linear) == 0
    error_message = "By default 10 percent of the calls go first, and the rest after 10 minutes."
  }

  assert {
    condition     = aws_codedeploy_deployment_group.this[0].app_name == "shop-prod-orders" && aws_codedeploy_deployment_group.this[0].deployment_config_name == "shop-prod-orders-canary-10-10" && aws_codedeploy_deployment_group.this[0].service_role_arn == module.release_role[0].arn && aws_codedeploy_deployment_group.this[0].deployment_style[0].deployment_option == "WITH_TRAFFIC_CONTROL" && aws_codedeploy_deployment_group.this[0].deployment_style[0].deployment_type == "BLUE_GREEN" && aws_codedeploy_deployment_group.this[0].tags["Name"] == "shop-prod-orders" && output.release_name == "shop-prod-orders"
    error_message = "The group must move traffic with the settings of the module."
  }

  assert {
    condition     = aws_codedeploy_deployment_group.this[0].auto_rollback_configuration[0].enabled && length(aws_codedeploy_deployment_group.this[0].auto_rollback_configuration[0].events) == 3 && aws_codedeploy_deployment_group.this[0].alarm_configuration[0].enabled && contains(aws_codedeploy_deployment_group.this[0].alarm_configuration[0].alarms, "shop-prod-orders-lambda-errors")
    error_message = "A failed release or an alarm must take the old version back."
  }

  assert {
    condition = jsonencode(local.release_statements) == jsonencode([
      { Sid = "MoveAlias", Effect = "Allow", Action = ["lambda:GetAlias", "lambda:UpdateAlias", "lambda:GetProvisionedConcurrencyConfig"], Resource = ["arn:aws:lambda:us-east-1:111122223333:function:shop-prod-orders", "arn:aws:lambda:us-east-1:111122223333:function:shop-prod-orders:*"] },
      { Sid = "ReadAlarms", Effect = "Allow", Action = ["cloudwatch:DescribeAlarms"], Resource = "*" },
      { Sid = "RunTests", Effect = "Allow", Action = ["lambda:InvokeFunction"], Resource = ["arn:aws:lambda:us-east-1:111122223333:function:shop-prod-smoke", "arn:aws:lambda:us-east-1:111122223333:function:shop-prod-smoke:*"] },
    ])
    error_message = "The role of the release may only move this alias, read alarms and call the test functions."
  }

  assert {
    condition     = !contains(one([for item in local.deployer_statements : item if item.Sid == "ReleaseCode"]).Action, "lambda:UpdateAlias") && one([for item in local.deployer_statements : item if item.Sid == "StartRelease"]).Resource == "arn:aws:codedeploy:us-east-1:111122223333:deploymentgroup:shop-prod-orders/shop-prod-orders" && one([for item in local.deployer_statements : item if item.Sid == "RegisterRelease"]).Resource == "arn:aws:codedeploy:us-east-1:111122223333:application:shop-prod-orders" && jsonencode(one([for item in local.deployer_statements : item if item.Sid == "ReadReleaseType"]).Resource) == jsonencode(["arn:aws:codedeploy:us-east-1:111122223333:deploymentconfig:CodeDeployDefault.LambdaAllAtOnce", "arn:aws:codedeploy:us-east-1:111122223333:deploymentconfig:shop-prod-orders-*"])
    error_message = "The pipeline must go through the release, and not move the alias by itself."
  }
}

run "release_linear" {
  command   = apply
  state_key = "release"

  variables {
    release = { type = "linear", step_percent = 25, wait_minutes = 3, auto_rollback = false }
  }

  assert {
    condition     = aws_codedeploy_deployment_config.this[0].deployment_config_name == "shop-prod-orders-linear-25-3" && aws_codedeploy_deployment_config.this[0].traffic_routing_config[0].type == "TimeBasedLinear" && aws_codedeploy_deployment_config.this[0].traffic_routing_config[0].time_based_linear[0].percentage == 25 && aws_codedeploy_deployment_config.this[0].traffic_routing_config[0].time_based_linear[0].interval == 3 && length(aws_codedeploy_deployment_config.this[0].traffic_routing_config[0].time_based_canary) == 0 && aws_codedeploy_deployment_group.this[0].deployment_config_name == "shop-prod-orders-linear-25-3"
    error_message = "Linear must move 25 percent every 3 minutes."
  }

  assert {
    condition     = !aws_codedeploy_deployment_group.this[0].auto_rollback_configuration[0].enabled && length(aws_codedeploy_deployment_group.this[0].alarm_configuration) == 0 && jsonencode(local.release_statements[*].Sid) == jsonencode(["MoveAlias", "ReadAlarms"]) && aws_lambda_alias.pipeline[0].name == "live"
    error_message = "Rollback and alarms must go away, and the alias stays."
  }
}

run "release_blue_green" {
  command   = apply
  state_key = "release"

  variables {
    release = { type = "blue_green" }
  }

  assert {
    condition     = length(aws_codedeploy_deployment_config.this) == 0 && aws_codedeploy_deployment_group.this[0].deployment_config_name == "CodeDeployDefault.LambdaAllAtOnce"
    error_message = "Blue/green moves all calls at once."
  }
}

run "release_off" {
  command   = apply
  state_key = "release"

  variables {
    deployer = { principal_arns = { ci = "arn:aws:iam::111122223333:role/ci" } }
  }

  assert {
    condition     = length(aws_codedeploy_app.this) + length(aws_codedeploy_deployment_group.this) + length(module.release_role) == 0 && output.release_name == null && contains(one([for item in local.deployer_statements : item if item.Sid == "ReleaseCode"]).Action, "lambda:UpdateAlias") && length(aws_lambda_alias.pipeline) == 1
    error_message = "Without release the pipeline moves the alias again."
  }
}

run "wrong_release_terraform_code" {
  command = plan

  variables {
    release = {}
    code    = { managed_by = "terraform", file = "tests/code.zip" }
  }

  expect_failures = [var.release]
}

run "wrong_release_type" {
  command = plan

  variables {
    release = { type = "rolling" }
  }

  expect_failures = [var.release]
}

run "wrong_release_foreign_field" {
  command = plan

  variables {
    release = { type = "linear", canary_percent = 5 }
  }

  expect_failures = [var.release]
}

run "wrong_release_foreign_step" {
  command = plan

  variables {
    release = { type = "canary", step_percent = 5 }
  }

  expect_failures = [var.release]
}

run "wrong_release_foreign_wait" {
  command = plan

  variables {
    release = { type = "blue_green", wait_minutes = 5 }
  }

  expect_failures = [var.release]
}

run "wrong_release_percent" {
  command = plan

  variables {
    release = { canary_percent = 100 }
  }

  expect_failures = [var.release]
}

run "wrong_release_step" {
  command = plan

  variables {
    release = { type = "linear", step_percent = 0 }
  }

  expect_failures = [var.release]
}

run "wrong_release_wait_zero" {
  command = plan

  variables {
    release = { wait_minutes = 0 }
  }

  expect_failures = [var.release]
}

run "wrong_release_wait_long" {
  command = plan

  variables {
    release = { type = "linear", step_percent = 10, wait_minutes = 321 }
  }

  expect_failures = [var.release]
}

run "wrong_release_alarm" {
  command = plan

  variables {
    release = { alarm_names = ["arn:aws:cloudwatch:us-east-1:111122223333:alarm:errors"] }
  }

  expect_failures = [var.release]
}

run "wrong_release_hook" {
  command = plan

  variables {
    release = { hook_arns = { a = "arn:aws:lambda:us-east-1:111122223333:function:smoke:live" } }
  }

  expect_failures = [var.release]
}

run "own_policies" {
  command   = apply
  state_key = "own_policies"

  variables {
    managed_policy_arns      = ["arn:aws:iam::aws:policy/ReadOnlyAccess"]
    inline_policies          = { read = jsonencode({ Version = "2012-10-17", Statement = [] }) }
    permissions_boundary_arn = "arn:aws:iam::111122223333:policy/limit"
  }

  assert {
    condition     = aws_lambda_function.pipeline[0].function_name == "shop-prod-orders"
    error_message = "The function is not made."
  }
}

run "alarms_all" {
  command   = apply
  state_key = "alarms"

  variables {
    timeout                 = 100
    reserved_concurrency    = 10
    provisioned_concurrency = 1
    function_url            = {}
    async                   = { on_failure = { arn = "arn:aws:sqs:us-east-1:111122223333:failed" } }
    event_sources           = { s = { type = "kinesis", arn = "arn:aws:kinesis:us-east-1:111122223333:stream/clicks" } }
    alarms                  = { create = true, sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:on-call", thresholds = { errors = 7 } }
  }

  assert {
    condition     = length(output.alarm_arns) == 10 && length(setsubtract(keys(local.alarm_catalog), local.alarm_keys)) == 0 && length(local.alarm_keys) == 10
    error_message = "An alarm is missing."
  }

  assert {
    condition     = local.alarms["errors"].threshold == 7 && local.alarms["duration"].threshold == 80000 && local.alarms["concurrency"].threshold == 8 && local.alarms["errors"].dimensions["FunctionName"] == "shop-prod-orders"
    error_message = "A threshold is wrong."
  }
}

run "alarms_disabled" {
  command   = apply
  state_key = "alarms_disabled"

  variables {
    allow_recursion = true
    alarms          = { create = true, disabled = ["errors"], thresholds = { errors = 7 } }
  }

  assert {
    condition     = jsonencode(keys(local.alarms)) == jsonencode(["async_dropped", "duration", "throttles"])
    error_message = "The wrong alarms are on."
  }
}

run "alarms_off" {
  command   = apply
  state_key = "alarms"

  assert {
    condition     = length(output.alarm_arns) == 0
    error_message = "The alarms stay."
  }
}

run "china" {
  command   = apply
  state_key = "china"

  variables {
    kms_key_arn = "0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
  }

  providers = {
    aws     = aws.china
    archive = archive
  }

  assert {
    condition     = local.function_arn == "arn:aws-cn:lambda:cn-north-1:111122223333:function:shop-prod-orders" && local.aws_policy == "arn:aws-cn:iam::aws:policy"
    error_message = "The partition is wrong."
  }
}

run "key_by_id" {
  command   = apply
  state_key = "key_by_id"

  variables {
    kms_key_arn = "0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
  }

  assert {
    condition     = aws_lambda_function.pipeline[0].kms_key_arn == "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
    error_message = "The ARN of the key is not used."
  }
}

run "key_disabled" {
  command = plan

  providers = {
    aws     = aws.disabled
    archive = archive
  }

  expect_failures = [data.aws_kms_key.this]
}

run "key_rsa" {
  command = plan

  providers = {
    aws     = aws.rsa
    archive = archive
  }

  expect_failures = [data.aws_kms_key.this]
}

run "key_elsewhere" {
  command = plan

  providers = {
    aws     = aws.elsewhere
    archive = archive
  }

  expect_failures = [data.aws_kms_key.this]
}

run "network_one_zone" {
  command = plan

  providers = {
    aws     = aws.one_zone
    archive = archive
  }

  variables {
    network = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"] }
  }

  expect_failures = [aws_lambda_function.pipeline]
}

run "network_one_zone_terraform" {
  command = plan

  providers = {
    aws     = aws.one_zone
    archive = archive
  }

  variables {
    network = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"] }
    code    = { managed_by = "terraform", s3 = { bucket = "shop-code", key = "orders/1.zip", version = "v1" } }
  }

  expect_failures = [aws_lambda_function.terraform]
}

run "image_elsewhere" {
  command = plan

  variables {
    runtime = null
    code    = { image = { uri = "111122223333.dkr.ecr.eu-west-1.amazonaws.com/shop/orders:1.0" } }
  }

  expect_failures = [aws_lambda_function.pipeline]
}

run "image_elsewhere_terraform" {
  command = plan

  variables {
    runtime = null
    code    = { managed_by = "terraform", image = { uri = "111122223333.dkr.ecr.eu-west-1.amazonaws.com/shop/orders:1.0" } }
  }

  expect_failures = [aws_lambda_function.terraform]
}

run "image_terraform" {
  command   = apply
  state_key = "image_terraform"

  variables {
    runtime = null
    code    = { managed_by = "terraform", image = { uri = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/orders:1.0", command = ["app.handler"], entry_point = ["/run"], working_directory = "/app" } }
  }

  assert {
    condition     = aws_lambda_function.terraform[0].package_type == "Image" && aws_lambda_function.terraform[0].image_uri == "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/orders:1.0" && aws_lambda_function.terraform[0].runtime == null && aws_lambda_function.terraform[0].handler == null && aws_lambda_function.terraform[0].source_kms_key_arn == null && aws_lambda_function.terraform[0].filename == null
    error_message = "The image is wrong."
  }

  assert {
    condition     = aws_lambda_function.terraform[0].image_config[0].command[0] == "app.handler" && aws_lambda_function.terraform[0].image_config[0].entry_point[0] == "/run" && aws_lambda_function.terraform[0].image_config[0].working_directory == "/app"
    error_message = "The start of the image is wrong."
  }
}

run "settings_terraform" {
  command   = apply
  state_key = "settings_terraform"

  variables {
    description             = "Books orders"
    architecture            = "x86_64"
    memory_size             = 10240
    timeout                 = 1800
    ephemeral_storage       = 10240
    environment_variables   = { LOG_LEVEL = "info" }
    reserved_concurrency    = 0
    tracing                 = true
    allow_recursion         = true
    runtime_updates         = { mode = "Manual", version_arn = "arn:aws:lambda:us-east-1::runtime:abc" }
    code_signing_config_arn = "arn:aws:lambda:us-east-1:111122223333:code-signing-config:csc-0123456789abcdef0"
    logs                    = { retention_in_days = 30, infrequent = true, app_level = "DEBUG", system_level = "WARN" }
    tags                    = { Team = "orders", Name = "other" }
    code                    = { managed_by = "terraform", s3 = { bucket = "shop-code", key = "orders/1.zip", version = "v1" } }
  }

  assert {
    condition     = aws_lambda_function.terraform[0].description == "Books orders" && aws_lambda_function.terraform[0].architectures[0] == "x86_64" && aws_lambda_function.terraform[0].memory_size == 10240 && aws_lambda_function.terraform[0].timeout == 1800 && aws_lambda_function.terraform[0].ephemeral_storage[0].size == 10240 && aws_lambda_function.terraform[0].environment[0].variables["LOG_LEVEL"] == "info" && aws_lambda_function.terraform[0].reserved_concurrent_executions == 0 && aws_lambda_function.terraform[0].tracing_config[0].mode == "Active"
    error_message = "A setting is lost."
  }

  assert {
    condition     = aws_lambda_function.terraform[0].logging_config[0].application_log_level == "DEBUG" && aws_lambda_function.terraform[0].logging_config[0].system_log_level == "WARN" && aws_lambda_function.terraform[0].code_signing_config_arn != null
    error_message = "A log level or the signing is lost."
  }

  assert {
    condition     = aws_lambda_function.terraform[0].tags["Team"] == "orders" && aws_lambda_function.terraform[0].tags["Name"] == "shop-prod-orders"
    error_message = "The tags are wrong."
  }
}

run "text_logs_terraform" {
  command   = apply
  state_key = "text_logs_terraform"

  variables {
    logs = { format = "Text" }
    code = { managed_by = "terraform", s3 = { bucket = "shop-code", key = "orders/1.zip", version = "v1" } }
  }

  assert {
    condition     = aws_lambda_function.terraform[0].logging_config[0].log_format == "Text"
    error_message = "The format is wrong."
  }
}

run "concurrency_terraform" {
  command   = apply
  state_key = "concurrency_terraform"

  variables {
    reserved_concurrency    = 10
    provisioned_concurrency = 10
    code                    = { managed_by = "terraform", s3 = { bucket = "shop-code", key = "orders/1.zip", version = "v1" } }
  }
}

run "durable_terraform" {
  command   = apply
  state_key = "durable_terraform"

  variables {
    durable = { execution_timeout = 31622400, retention_days = 90 }
    alerts  = { failed = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:on-call" }, all = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:on-call", events = ["RUNNING"], enabled = false } }
    code    = { managed_by = "terraform", s3 = { bucket = "shop-code", key = "orders/1.zip", version = "v1" } }
  }

  assert {
    condition     = aws_lambda_function.terraform[0].durable_config[0].execution_timeout == 31622400 && aws_lambda_function.terraform[0].durable_config[0].retention_period == 90 && aws_lambda_function.terraform[0].durable_config[0].kms_key_arn == "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
    error_message = "The durable settings are wrong."
  }
}

run "tenant_isolation_terraform" {
  command   = apply
  state_key = "tenant_isolation_terraform"

  variables {
    tenant_isolation = true
    code             = { managed_by = "terraform", s3 = { bucket = "shop-code", key = "orders/1.zip", version = "v1" } }
  }

  assert {
    condition     = aws_lambda_function.terraform[0].tenancy_config[0].tenant_isolation_mode == "PER_TENANT"
    error_message = "Tenants are not kept apart."
  }
}

run "layers_terraform" {
  command   = apply
  state_key = "layers_terraform"

  variables {
    layer_arns                    = ["arn:aws:lambda:us-east-1:444455556666:layer:tools:7"]
    insights_layer_arn            = "arn:aws:lambda:us-east-1:580247275435:layer:LambdaInsightsExtension-Arm64:31"
    application_signals_layer_arn = "arn:aws:lambda:us-east-1:444455556666:layer:Otel:5"
    layers                        = { shared = { s3 = { bucket = "shop-code", key = "shared.zip", version = "v2" }, description = "Shared", license = "MIT", accounts = ["444455556666"], organization_id = "o-a1b2c3d4e5" }, more = { file = "tests/code.zip", runtimes = ["nodejs22.x", "nodejs24.x"] } }
    code                          = { managed_by = "terraform", s3 = { bucket = "shop-code", key = "orders/1.zip", version = "v1" } }
  }

  assert {
    condition     = length(aws_lambda_function.terraform[0].layers) == 5 && aws_lambda_function.terraform[0].layers[2] == "arn:aws:lambda:us-east-1:444455556666:layer:tools:7" && aws_lambda_function.terraform[0].environment[0].variables["AWS_LAMBDA_EXEC_WRAPPER"] == "/opt/otel-instrument"
    error_message = "The layers are wrong."
  }
}

run "network_terraform" {
  command   = apply
  state_key = "network_terraform"

  variables {
    network     = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"] }
    file_system = { arn = "arn:aws:elasticfilesystem:us-east-1:111122223333:access-point/fsap-0123456789abcdef0", path = "/mnt/data" }
    code        = { managed_by = "terraform", s3 = { bucket = "shop-code", key = "orders/1.zip", version = "v1" } }
  }

  assert {
    condition     = length(aws_lambda_function.terraform[0].vpc_config[0].subnet_ids) == 2 && length(aws_lambda_function.terraform[0].vpc_config[0].security_group_ids) == 1 && aws_lambda_function.terraform[0].vpc_config[0].ipv6_allowed_for_dual_stack == false
    error_message = "The network is wrong."
  }

  assert {
    condition     = aws_lambda_function.terraform[0].file_system_config[0].local_mount_path == "/mnt/data" && aws_lambda_function.terraform[0].file_system_config[0].arn == "arn:aws:elasticfilesystem:us-east-1:111122223333:access-point/fsap-0123456789abcdef0"
    error_message = "The file system is wrong."
  }
}

run "network_one_zone_allowed_terraform" {
  command   = apply
  state_key = "network_one_zone_allowed_terraform"

  providers = {
    aws     = aws.one_zone
    archive = archive
  }

  variables {
    network = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"], multi_az = false, ipv6 = true }
    code    = { managed_by = "terraform", s3 = { bucket = "shop-code", key = "orders/1.zip", version = "v1" } }
  }

  assert {
    condition     = aws_lambda_function.terraform[0].vpc_config[0].ipv6_allowed_for_dual_stack == true
    error_message = "IPv6 is off."
  }
}

run "capacity_own_terraform" {
  command   = apply
  state_key = "capacity_own_terraform"

  variables {
    memory_size       = 4096
    capacity_provider = { create = { subnet_ids = ["subnet-0a1b2c3d4e5f60001"], security_group_ids = ["sg-0a1b2c3d4e5f60001"], max_vcpus = 16, instance_types = ["m8g.*"], cpu_target = 60 }, min_copies = 1, max_copies = 5, memory_per_vcpu = 4, max_concurrency = 20, gpu_memory = 6 }
    code              = { managed_by = "terraform", s3 = { bucket = "shop-code", key = "orders/1.zip", version = "v1" } }
  }

  assert {
    condition     = aws_lambda_function.terraform[0].publish_to == "LATEST_PUBLISHED" && aws_lambda_function.terraform[0].capacity_provider_config[0].lambda_managed_instances_capacity_provider_config[0].capacity_provider_arn == "arn:aws:lambda:us-east-1:111122223333:capacity-provider:shop-prod-orders" && aws_lambda_function.terraform[0].capacity_provider_config[0].lambda_managed_instances_capacity_provider_config[0].per_execution_environment_max_concurrency == 20 && aws_lambda_function.terraform[0].capacity_provider_config[0].lambda_managed_instances_capacity_provider_config[0].execution_environment_memory_gib_per_vcpu == 4 && aws_lambda_function.terraform[0].accelerator_config[0].accelerator_memory_size == 6
    error_message = "The function does not use the servers."
  }
}

run "from_jar" {
  command   = apply
  state_key = "from_jar"

  variables {
    runtime = "java25"
    handler = "shop.Orders::handleRequest"
    code    = { file = "tests/orders.jar" }
  }

  assert {
    condition     = aws_lambda_function.pipeline[0].filename == "tests/orders.jar"
    error_message = "A .jar must be possible for Java."
  }
}

run "durable_dead_letter_queue" {
  command   = apply
  state_key = "durable_dead_letter_queue"

  variables {
    durable = { execution_timeout = 604800 }
    async   = { retries = 1, on_failure = { arn = "arn:aws:sqs:us-east-1:111122223333:failed" } }
    alarms  = { create = true }
  }

  assert {
    condition     = aws_lambda_function.pipeline[0].dead_letter_config[0].target_arn == "arn:aws:sqs:us-east-1:111122223333:failed" && length(aws_lambda_function_event_invoke_config.this["alias"].destination_config) == 0 && aws_lambda_function_event_invoke_config.this["alias"].maximum_retry_attempts == 1
    error_message = "A durable function needs a dead-letter queue and no destination."
  }

  assert {
    condition     = jsonencode(one([for item in local.statements : item if try(item.Sid, "-") == "SendSqs"]).Resource) == jsonencode(["arn:aws:sqs:us-east-1:111122223333:failed"]) && contains([for item in local.statements : try(item.Sid, "-")], "UseTargetKeys")
    error_message = "The role cannot send to the dead-letter queue."
  }

  assert {
    condition     = local.alarms["delivery_failures"].metric_name == "DeadLetterErrors"
    error_message = "The alarm watches destinations, which a durable function does not have."
  }
}

run "durable_dead_letter_topic_terraform" {
  command   = apply
  state_key = "durable_dead_letter_topic_terraform"

  variables {
    code    = { managed_by = "terraform", file = "tests/code.zip" }
    durable = { execution_timeout = 604800 }
    async   = { on_failure = { arn = "arn:aws:sns:us-east-1:111122223333:failed" } }
  }

  assert {
    condition     = aws_lambda_function.terraform[0].dead_letter_config[0].target_arn == "arn:aws:sns:us-east-1:111122223333:failed"
    error_message = "The dead-letter queue is missing when Terraform releases the code."
  }
}

run "async_without_durable_has_no_dead_letter_queue" {
  command   = apply
  state_key = "async_without_durable"

  variables {
    async = { on_failure = { arn = "arn:aws:sqs:us-east-1:111122223333:failed" } }
  }

  assert {
    condition     = length(aws_lambda_function.pipeline[0].dead_letter_config) == 0 && aws_lambda_function_event_invoke_config.this["alias"].destination_config[0].on_failure[0].destination == "arn:aws:sqs:us-east-1:111122223333:failed"
    error_message = "A normal function must use a destination."
  }
}

run "durable_with_a_queue" {
  command   = apply
  state_key = "durable_with_a_queue"

  variables {
    durable       = { execution_timeout = 1800 }
    function_url  = {}
    event_sources = { orders = { type = "sqs", arn = "arn:aws:sqs:us-east-1:111122223333:orders" } }
  }

  assert {
    condition     = length(aws_lambda_event_source_mapping.this) == 1
    error_message = "A durable run of 30 minutes must be possible from a queue."
  }
}

run "durable_with_a_queue_on_servers" {
  command   = apply
  state_key = "durable_with_a_queue_on_servers"

  variables {
    memory_size       = 2048
    capacity_provider = { arn = "arn:aws:lambda:us-east-1:111122223333:capacity-provider:shared" }
    durable           = { execution_timeout = 5400 }
    event_sources     = { orders = { type = "sqs", arn = "arn:aws:sqs:us-east-1:111122223333:orders" } }
  }

  assert {
    condition     = length(aws_lambda_event_source_mapping.this) == 1
    error_message = "A durable run of 90 minutes must be possible from a queue on servers."
  }
}

run "stream_failures_to_a_bucket" {
  command   = apply
  state_key = "stream_failures_to_a_bucket"

  variables {
    event_sources = { table = { type = "dynamodb", arn = "arn:aws:dynamodb:us-east-1:111122223333:table/orders/stream/2026", on_failure = { arn = "arn:aws:s3:::shop-failed" } } }
    alarms        = { create = true }
  }

  assert {
    condition     = aws_lambda_event_source_mapping.this["table"].destination_config[0].on_failure[0].destination_arn == "arn:aws:s3:::shop-failed" && jsonencode(one([for item in local.statements : item if try(item.Sid, "-") == "SendS3"]).Resource) == jsonencode(["arn:aws:s3:::shop-failed", "arn:aws:s3:::shop-failed/*"])
    error_message = "A stream must be able to keep failed records in a bucket."
  }

  assert {
    condition     = local.alarms["delivery_failures"].metric_name == "DestinationDeliveryFailures"
    error_message = "Nobody hears that failed records did not reach the bucket."
  }
}

run "kafka_retries" {
  command   = apply
  state_key = "kafka_retries"

  variables {
    event_sources = {
      own     = { type = "msk", arn = "arn:aws:kafka:us-east-1:111122223333:cluster/shop/abc-1", topic = "orders", pollers = { min = 1, max = 5 }, retries = 0, max_age_seconds = 3600, split_on_error = true, partial_failures = true }
      default = { type = "msk", arn = "arn:aws:kafka:us-east-1:111122223333:cluster/shop/abc-1", topic = "prices", pollers = { min = 1, max = 5 } }
    }
  }

  assert {
    condition     = aws_lambda_event_source_mapping.this["own"].maximum_retry_attempts == 0 && aws_lambda_event_source_mapping.this["own"].maximum_record_age_in_seconds == 3600 && aws_lambda_event_source_mapping.this["own"].bisect_batch_on_function_error == true && jsonencode(aws_lambda_event_source_mapping.this["own"].function_response_types) == jsonencode(["ReportBatchItemFailures"])
    error_message = "The retries of Kafka are wrong."
  }

  assert {
    condition     = aws_lambda_event_source_mapping.this["default"].maximum_retry_attempts == -1 && aws_lambda_event_source_mapping.this["default"].maximum_record_age_in_seconds == -1 && local.event_sources["default"].split_on_error == null && !local.event_sources["default"].partial_failures
    error_message = "Kafka must repeat until the records expire by default."
  }
}

run "wrong_application_1" {
  command = plan

  variables {
    application = "a b"
  }

  expect_failures = [var.application]
}

run "wrong_environment_1" {
  command = plan

  variables {
    environment = "production"
  }

  expect_failures = [var.environment]
}

run "wrong_name_1" {
  command = plan

  variables {
    name = "a.b"
  }

  expect_failures = [var.name]
}

run "wrong_name_2" {
  command = plan

  variables {
    name = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
  }

  expect_failures = [var.name]
}

run "wrong_tags_1" {
  command = plan

  variables {
    tags = { for i in range(47) : "k${i}" => "v" }
  }

  expect_failures = [var.tags]
}

run "wrong_tags_2" {
  command = plan

  variables {
    tags = { "aws:x" = "v" }
  }

  expect_failures = [var.tags]
}

run "wrong_description_1" {
  command = plan

  variables {
    description = join("", [for i in range(257) : "a"])
  }

  expect_failures = [var.description]
}

run "wrong_code_hash_1" {
  command = plan

  variables {
    code = { managed_by = "terraform", file = "tests/code.zip", file_hash = "abc" }
  }

  expect_failures = [var.code]
}

run "wrong_code_hash_2" {
  command = plan

  variables {
    code = { file = "tests/code.zip", file_hash = "47DEQpj8HBSa+/TImW+5JCeuQeRkm5NMpJWZG3hSuFU=" }
  }

  expect_failures = [var.code]
}

run "wrong_code_hash_3" {
  command = plan

  variables {
    code = { managed_by = "terraform", s3 = { bucket = "b", key = "k" }, file_hash = "47DEQpj8HBSa+/TImW+5JCeuQeRkm5NMpJWZG3hSuFU=" }
  }

  expect_failures = [var.code]
}

run "wrong_code_1" {
  command = plan

  variables {
    code = { managed_by = "me", s3 = { bucket = "b", key = "k" } }
  }

  expect_failures = [var.code]
}

run "wrong_code_2" {
  command = plan

  variables {
    code = { file = "a.zip", s3 = { bucket = "b", key = "k" } }
  }

  expect_failures = [var.code]
}

run "wrong_code_3" {
  command = plan

  variables {
    code = { managed_by = "terraform" }
  }

  expect_failures = [var.code]
}

run "wrong_code_4" {
  command = plan

  variables {
    code = { file = "a.tar" }
  }

  expect_failures = [var.code]
}

run "wrong_code_5" {
  command = plan

  variables {
    runtime = null
    code    = { image = { uri = "docker.io/x:1" } }
  }

  expect_failures = [var.code]
}

run "wrong_runtime_1" {
  command = plan

  variables {
    runtime = null
  }

  expect_failures = [var.runtime]
}

run "wrong_runtime_2" {
  command = plan

  variables {
    runtime = "python3.10"
  }

  expect_failures = [var.runtime]
}

run "wrong_runtime_3" {
  command = plan

  variables {
    runtime = "nodejs20.x"
  }

  expect_failures = [var.runtime]
}

run "wrong_runtime_4" {
  command = plan

  variables {
    runtime = "provided.al2"
  }

  expect_failures = [var.runtime]
}

run "wrong_runtime_5" {
  command = plan

  variables {
    runtime = "dotnet8"
    handler = "a.b"
    code    = { managed_by = "terraform", s3 = { bucket = "shop-code", key = "orders/1.zip", version = "v1" } }
  }

  expect_failures = [var.runtime]
}

run "wrong_runtime_6" {
  command = plan

  variables {
    runtime = "nodejs24.x"
    code    = { image = { uri = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/orders:1.0" } }
  }

  expect_failures = [var.runtime]
}

run "wrong_runtime_7" {
  command = plan

  variables {
    runtime = "java25"
    handler = "a.b"
  }

  expect_failures = [var.runtime]
}

run "wrong_handler_1" {
  command = plan

  variables {
    runtime = "java25"
    code    = { managed_by = "terraform", s3 = { bucket = "shop-code", key = "orders/1.zip", version = "v1" } }
  }

  expect_failures = [var.handler]
}

run "wrong_handler_2" {
  command = plan

  variables {
    runtime = null
    code    = { image = { uri = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/orders:1.0" } }
    handler = "a.b"
  }

  expect_failures = [var.handler]
}

run "wrong_architecture_1" {
  command = plan

  variables {
    architecture = "arm"
  }

  expect_failures = [var.architecture]
}

run "wrong_memory_size_1" {
  command = plan

  variables {
    memory_size = 127
  }

  expect_failures = [var.memory_size]
}

run "wrong_memory_size_2" {
  command = plan

  variables {
    memory_size = 10241
  }

  expect_failures = [var.memory_size]
}

run "wrong_memory_size_3" {
  command = plan

  variables {
    capacity_provider = { arn = "arn:aws:lambda:us-east-1:111122223333:capacity-provider:x" }
  }

  expect_failures = [var.memory_size]
}

run "wrong_timeout_1" {
  command = plan

  variables {
    timeout = 0
  }

  expect_failures = [var.timeout]
}

run "wrong_timeout_2" {
  command = plan

  variables {
    timeout = 1801
  }

  expect_failures = [var.timeout]
}

run "wrong_timeout_3" {
  command = plan

  variables {
    memory_size       = 4096
    capacity_provider = { arn = "arn:aws:lambda:us-east-1:111122223333:capacity-provider:x" }
    timeout           = 5401
  }

  expect_failures = [var.timeout]
}

run "wrong_ephemeral_storage_1" {
  command = plan

  variables {
    ephemeral_storage = 511
  }

  expect_failures = [var.ephemeral_storage]
}

run "wrong_ephemeral_storage_2" {
  command = plan

  variables {
    ephemeral_storage = 10241
  }

  expect_failures = [var.ephemeral_storage]
}

run "wrong_environment_variables_1" {
  command = plan

  variables {
    environment_variables = { "1A" = "x" }
  }

  expect_failures = [var.environment_variables]
}

run "wrong_environment_variables_2" {
  command = plan

  variables {
    environment_variables = { AWS_REGION = "x" }
  }

  expect_failures = [var.environment_variables]
}

run "wrong_secrets_1" {
  command = plan

  variables {
    secrets = { a = { arn = "my-secret" } }
  }

  expect_failures = [var.secrets]
}

run "wrong_secrets_2" {
  command = plan

  variables {
    secrets = { a = { arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:x-a1b2c3", kms_key_arn = "alias/x" } }
  }

  expect_failures = [var.secrets]
}

run "wrong_reserved_concurrency_1" {
  command = plan

  variables {
    reserved_concurrency = -1
  }

  expect_failures = [var.reserved_concurrency]
}

run "wrong_alias_1" {
  command = plan

  variables {
    alias = { name = "1" }
  }

  expect_failures = [var.alias]
}

run "wrong_alias_2" {
  command = plan

  variables {
    code  = { managed_by = "terraform", s3 = { bucket = "shop-code", key = "orders/1.zip", version = "v1" } }
    alias = { other_versions = { "1" = 0.1, "2" = 0.1 } }
  }

  expect_failures = [var.alias]
}

run "wrong_alias_3" {
  command = plan

  variables {
    code  = { managed_by = "terraform", s3 = { bucket = "shop-code", key = "orders/1.zip", version = "v1" } }
    alias = { other_versions = { "1" = 2 } }
  }

  expect_failures = [var.alias]
}

run "wrong_alias_4" {
  command = plan

  variables {
    alias = { other_versions = { "1" = 0.1 } }
  }

  expect_failures = [var.alias]
}

run "wrong_provisioned_concurrency_1" {
  command = plan

  variables {
    provisioned_concurrency = 0
  }

  expect_failures = [var.provisioned_concurrency]
}

run "wrong_provisioned_concurrency_2" {
  command = plan

  variables {
    provisioned_concurrency = 5
    reserved_concurrency    = 4
  }

  expect_failures = [var.provisioned_concurrency]
}

run "wrong_provisioned_concurrency_3" {
  command = plan

  variables {
    provisioned_concurrency = 1
    memory_size             = 4096
    capacity_provider       = { arn = "arn:aws:lambda:us-east-1:111122223333:capacity-provider:x" }
  }

  expect_failures = [var.provisioned_concurrency]
}

run "wrong_provisioned_concurrency_4" {
  command = plan

  variables {
    provisioned_concurrency = 1
    runtime                 = "python3.14"
    snap_start              = true
  }

  expect_failures = [var.provisioned_concurrency]
}

run "wrong_snap_start_1" {
  command = plan

  variables {
    snap_start = true
  }

  expect_failures = [var.snap_start]
}

run "wrong_snap_start_2" {
  command = plan

  variables {
    runtime           = "python3.14"
    snap_start        = true
    ephemeral_storage = 600
  }

  expect_failures = [var.snap_start]
}

run "wrong_snap_start_3" {
  command = plan

  variables {
    runtime           = "python3.14"
    snap_start        = true
    memory_size       = 4096
    capacity_provider = { arn = "arn:aws:lambda:us-east-1:111122223333:capacity-provider:x" }
  }

  expect_failures = [var.snap_start]
}

run "wrong_durable_1" {
  command = plan

  variables {
    durable = { execution_timeout = 0 }
  }

  expect_failures = [var.durable]
}

run "wrong_durable_2" {
  command = plan

  variables {
    durable = { execution_timeout = 60, retention_days = 91 }
  }

  expect_failures = [var.durable]
}

run "wrong_tenant_isolation_1" {
  command = plan

  variables {
    tenant_isolation = true
    function_url     = {}
  }

  expect_failures = [var.tenant_isolation]
}

run "wrong_tenant_isolation_2" {
  command = plan

  variables {
    tenant_isolation        = true
    provisioned_concurrency = 1
  }

  expect_failures = [var.tenant_isolation]
}

run "wrong_tenant_isolation_3" {
  command = plan

  variables {
    tenant_isolation = true
    event_sources    = { s = { type = "sqs", arn = "arn:aws:sqs:us-east-1:111122223333:q" } }
  }

  expect_failures = [var.tenant_isolation]
}

run "wrong_runtime_updates_1" {
  command = plan

  variables {
    runtime_updates = { mode = "Never" }
  }

  expect_failures = [var.runtime_updates]
}

run "wrong_runtime_updates_2" {
  command = plan

  variables {
    runtime_updates = { mode = "Manual" }
  }

  expect_failures = [var.runtime_updates]
}

run "wrong_runtime_updates_3" {
  command = plan

  variables {
    runtime         = null
    code            = { image = { uri = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/orders:1.0" } }
    runtime_updates = { mode = "Auto" }
  }

  expect_failures = [var.runtime_updates]
}

run "wrong_code_signing_config_arn_1" {
  command = plan

  variables {
    code_signing_config_arn = "csc-1"
  }

  expect_failures = [var.code_signing_config_arn]
}

run "wrong_layers_1" {
  command = plan

  variables {
    layers = { "A B" = { file = "tests/code.zip" } }
  }

  expect_failures = [var.layers]
}

run "wrong_layers_2" {
  command = plan

  variables {
    layers = { a = {} }
  }

  expect_failures = [var.layers]
}

run "wrong_layers_3" {
  command = plan

  variables {
    layers = { a = { file = "tests/code.zip", runtimes = [for i in range(16) : "r${i}"] } }
  }

  expect_failures = [var.layers]
}

run "wrong_layers_4" {
  command = plan

  variables {
    layers = { a = { file = "tests/code.zip", accounts = ["1"] } }
  }

  expect_failures = [var.layers]
}

run "wrong_layers_5" {
  command = plan

  variables {
    layers = { a = { file = "tests/code.zip", organization_id = "x" } }
  }

  expect_failures = [var.layers]
}

run "wrong_layer_arns_1" {
  command = plan

  variables {
    layer_arns = ["arn:aws:lambda:us-east-1:444455556666:layer:tools"]
  }

  expect_failures = [var.layer_arns]
}

run "wrong_layer_arns_2" {
  command = plan

  variables {
    layer_arns = [for i in range(6) : "arn:aws:lambda:us-east-1:444455556666:layer:tools:${i}"]
  }

  expect_failures = [var.layer_arns]
}

run "wrong_layer_arns_3" {
  command = plan

  variables {
    runtime    = null
    code       = { image = { uri = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/orders:1.0" } }
    layer_arns = ["arn:aws:lambda:us-east-1:444455556666:layer:tools:1"]
  }

  expect_failures = [var.layer_arns]
}

run "wrong_insights_layer_arn_1" {
  command = plan

  variables {
    architecture       = "x86_64"
    insights_layer_arn = "arn:aws:lambda:us-east-1:580247275435:layer:Other:1"
  }

  expect_failures = [var.insights_layer_arn]
}

run "wrong_insights_layer_arn_2" {
  command = plan

  variables {
    insights_layer_arn = "arn:aws:lambda:us-east-1:580247275435:layer:LambdaInsightsExtension:66"
  }

  expect_failures = [var.insights_layer_arn]
}

run "wrong_application_signals_layer_arn_1" {
  command = plan

  variables {
    application_signals_layer_arn = "x"
  }

  expect_failures = [var.application_signals_layer_arn]
}

run "wrong_network_1" {
  command = plan

  variables {
    network = { subnet_ids = [], security_group_ids = ["sg-0a1b2c3d4e5f60001"] }
  }

  expect_failures = [var.network]
}

run "wrong_network_2" {
  command = plan

  variables {
    network = { subnet_ids = ["subnet-0a1b2c3d4e5f60001"], security_group_ids = [] }
  }

  expect_failures = [var.network]
}

run "wrong_network_3" {
  command = plan

  variables {
    memory_size       = 4096
    capacity_provider = { arn = "arn:aws:lambda:us-east-1:111122223333:capacity-provider:x" }
    network           = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"] }
  }

  expect_failures = [var.network]
}

run "wrong_file_system_1" {
  command = plan

  variables {
    network     = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"] }
    file_system = { arn = "fs-1", path = "/mnt/a" }
  }

  expect_failures = [var.file_system]
}

run "wrong_file_system_2" {
  command = plan

  variables {
    network     = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"] }
    file_system = { arn = "arn:aws:elasticfilesystem:us-east-1:111122223333:access-point/fsap-0123456789abcdef0", path = "/data" }
  }

  expect_failures = [var.file_system]
}

run "wrong_file_system_3" {
  command = plan

  variables {
    network     = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"] }
    file_system = { arn = "arn:aws:elasticfilesystem:us-east-1:111122223333:access-point/fsap-0123456789abcdef0", path = "/mnt/a", bucket_arn = "arn:aws:s3:::b" }
  }

  expect_failures = [var.file_system]
}

run "wrong_file_system_4" {
  command = plan

  variables {
    file_system = { arn = "arn:aws:elasticfilesystem:us-east-1:111122223333:access-point/fsap-0123456789abcdef0", path = "/mnt/a" }
  }

  expect_failures = [var.file_system]
}

run "wrong_capacity_provider_1" {
  command = plan

  variables {
    memory_size       = 4096
    capacity_provider = {}
  }

  expect_failures = [var.capacity_provider]
}

run "wrong_capacity_provider_2" {
  command = plan

  variables {
    memory_size       = 4096
    capacity_provider = { arn = "x" }
  }

  expect_failures = [var.capacity_provider]
}

run "wrong_capacity_provider_3" {
  command = plan

  variables {
    memory_size       = 4096
    capacity_provider = { create = { subnet_ids = [], security_group_ids = ["sg-0a1b2c3d4e5f60001"], max_vcpus = 4 } }
  }

  expect_failures = [var.capacity_provider]
}

run "wrong_capacity_provider_4" {
  command = plan

  variables {
    memory_size       = 4096
    capacity_provider = { create = { subnet_ids = ["subnet-0a1b2c3d4e5f60001"], security_group_ids = ["sg-0a1b2c3d4e5f60001"], max_vcpus = 1 } }
  }

  expect_failures = [var.capacity_provider]
}

run "wrong_capacity_provider_5" {
  command = plan

  variables {
    memory_size       = 4096
    capacity_provider = { create = { subnet_ids = ["subnet-0a1b2c3d4e5f60001"], security_group_ids = ["sg-0a1b2c3d4e5f60001"], max_vcpus = 4, cpu_target = 0 } }
  }

  expect_failures = [var.capacity_provider]
}

run "wrong_capacity_provider_6" {
  command = plan

  variables {
    memory_size       = 4096
    capacity_provider = { arn = "arn:aws:lambda:us-east-1:111122223333:capacity-provider:x", memory_per_vcpu = 9 }
  }

  expect_failures = [var.capacity_provider]
}

run "wrong_capacity_provider_7" {
  command = plan

  variables {
    memory_size       = 4096
    capacity_provider = { arn = "arn:aws:lambda:us-east-1:111122223333:capacity-provider:x", min_copies = 1 }
  }

  expect_failures = [var.capacity_provider]
}

run "wrong_capacity_provider_8" {
  command = plan

  variables {
    memory_size       = 4096
    capacity_provider = { arn = "arn:aws:lambda:us-east-1:111122223333:capacity-provider:x", gpu_memory = 5 }
  }

  expect_failures = [var.capacity_provider]
}

run "wrong_event_sources_1" {
  command = plan

  variables {
    event_sources = { "A B" = { type = "sqs", arn = "arn:aws:sqs:us-east-1:111122223333:q" } }
  }

  expect_failures = [var.event_sources]
}

run "wrong_event_sources_2" {
  command = plan

  variables {
    event_sources = { s = { type = "sns", arn = "arn:aws:sqs:us-east-1:111122223333:q" } }
  }

  expect_failures = [var.event_sources]
}

run "wrong_event_sources_3" {
  command = plan

  variables {
    event_sources = { s = { type = "sqs", arn = "arn:aws:sns:us-east-1:111122223333:q" } }
  }

  expect_failures = [var.event_sources]
}

run "wrong_event_sources_4" {
  command = plan

  variables {
    event_sources = { s = { type = "sqs", batch_size = 0, arn = "arn:aws:sqs:us-east-1:111122223333:q" } }
  }

  expect_failures = [var.event_sources]
}

run "wrong_event_sources_5" {
  command = plan

  variables {
    event_sources = { s = { type = "sqs", window_seconds = 301, arn = "arn:aws:sqs:us-east-1:111122223333:q" } }
  }

  expect_failures = [var.event_sources]
}

run "wrong_event_sources_6" {
  command = plan

  variables {
    event_sources = { s = { type = "sqs", batch_size = 11, arn = "arn:aws:sqs:us-east-1:111122223333:q" } }
  }

  expect_failures = [var.event_sources]
}

run "wrong_event_sources_7" {
  command = plan

  variables {
    event_sources = { s = { type = "sqs", filters = ["x"], arn = "arn:aws:sqs:us-east-1:111122223333:q" } }
  }

  expect_failures = [var.event_sources]
}

run "wrong_event_sources_8" {
  command = plan

  variables {
    event_sources = { s = { type = "sqs", metrics = ["ErrorCount"], arn = "arn:aws:sqs:us-east-1:111122223333:q" } }
  }

  expect_failures = [var.event_sources]
}

run "wrong_event_sources_9" {
  command = plan

  variables {
    event_sources = { s = { type = "sqs", max_concurrency = 1, arn = "arn:aws:sqs:us-east-1:111122223333:q" } }
  }

  expect_failures = [var.event_sources]
}

run "wrong_event_sources_10" {
  command = plan

  variables {
    event_sources = { s = { type = "sqs", pollers = { min = 1, max = 5 }, arn = "arn:aws:sqs:us-east-1:111122223333:q" } }
  }

  expect_failures = [var.event_sources]
}

run "wrong_event_sources_11" {
  command = plan

  variables {
    event_sources = { s = { type = "sqs", start = "LATEST", arn = "arn:aws:sqs:us-east-1:111122223333:q" } }
  }

  expect_failures = [var.event_sources]
}

run "wrong_event_sources_12" {
  command = plan

  variables {
    event_sources = { s = { type = "dynamodb", arn = "arn:aws:dynamodb:us-east-1:111122223333:table/o/stream/1", start = "AT_TIMESTAMP", start_time = "2026-01-31T08:00:00Z" } }
  }

  expect_failures = [var.event_sources]
}

run "wrong_event_sources_13" {
  command = plan

  variables {
    event_sources = { s = { type = "msk", arn = "arn:aws:kafka:us-east-1:111122223333:cluster/shop/abc-1", topic = "t", start = "AT_TIMESTAMP" } }
  }

  expect_failures = [var.event_sources]
}

run "wrong_event_sources_14" {
  command = plan

  variables {
    event_sources = { s = { type = "sqs", retries = 1, arn = "arn:aws:sqs:us-east-1:111122223333:q" } }
  }

  expect_failures = [var.event_sources]
}

run "wrong_event_sources_15" {
  command = plan

  variables {
    event_sources = { s = { type = "dynamodb", arn = "arn:aws:dynamodb:us-east-1:111122223333:table/o/stream/1", parallel = 11 } }
  }

  expect_failures = [var.event_sources]
}

run "wrong_event_sources_16" {
  command = plan

  variables {
    event_sources = { s = { type = "msk", arn = "arn:aws:kafka:us-east-1:111122223333:cluster/shop/abc-1", topic = "t", partial_failures = true } }
  }

  expect_failures = [var.event_sources]
}

run "wrong_event_sources_17" {
  command = plan

  variables {
    event_sources = { s = { type = "sqs", on_failure = { arn = "arn:aws:sqs:us-east-1:111122223333:f" }, arn = "arn:aws:sqs:us-east-1:111122223333:q" } }
  }

  expect_failures = [var.event_sources]
}

run "wrong_event_sources_18" {
  command = plan

  variables {
    event_sources = { s = { type = "dynamodb", arn = "arn:aws:dynamodb:us-east-1:111122223333:table/o/stream/1", on_failure = { arn = "arn:aws:lambda:us-east-1:111122223333:function:f" } } }
  }

  expect_failures = [var.event_sources]
}

run "wrong_event_sources_19" {
  command = plan

  variables {
    event_sources = { s = { type = "msk", arn = "arn:aws:kafka:us-east-1:111122223333:cluster/shop/abc-1" } }
  }

  expect_failures = [var.event_sources]
}

run "wrong_event_sources_20" {
  command = plan

  variables {
    event_sources = { s = { type = "kafka", topic = "t", login = "BASIC_AUTH", secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:x-a1b2c3" } }
  }

  expect_failures = [var.event_sources]
}

run "wrong_event_sources_21" {
  command = plan

  variables {
    event_sources = { s = { type = "kafka", topic = "t", brokers = ["b"], login = "BASIC_AUTH", secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:x-a1b2c3" } }
  }

  expect_failures = [var.event_sources]
}

run "wrong_event_sources_22" {
  command = plan

  variables {
    event_sources = { s = { type = "kafka", topic = "t", brokers = ["b:9096"], login = "BASIC_AUTH", secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:x-a1b2c3", subnet_ids = ["subnet-0a1b2c3d4e5f60001"] } }
  }

  expect_failures = [var.event_sources]
}

run "wrong_event_sources_23" {
  command = plan

  variables {
    event_sources = { s = { type = "kafka", topic = "t", brokers = ["b:9096"], login = null, secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:x-a1b2c3" } }
  }

  expect_failures = [var.event_sources]
}

run "wrong_event_sources_24" {
  command = plan

  variables {
    event_sources = { s = { type = "kafka", topic = "t", brokers = ["b:9096"], login = "BASIC_AUTH" } }
  }

  expect_failures = [var.event_sources]
}

run "wrong_event_sources_25" {
  command = plan

  variables {
    event_sources = { s = { type = "kafka", topic = "t", brokers = ["b:9096"], login = "BASIC_AUTH", secret_arn = "x" } }
  }

  expect_failures = [var.event_sources]
}

run "wrong_event_sources_26" {
  command = plan

  variables {
    event_sources = { s = { type = "mq", arn = "arn:aws:mq:us-east-1:111122223333:broker:shop:b-1", secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:x-a1b2c3" } }
  }

  expect_failures = [var.event_sources]
}

run "wrong_event_sources_27" {
  command = plan

  variables {
    event_sources = { s = { type = "documentdb", arn = "arn:aws:rds:us-east-1:111122223333:cluster:shop", secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:x-a1b2c3" } }
  }

  expect_failures = [var.event_sources]
}

run "wrong_event_sources_28" {
  command = plan

  variables {
    event_sources = { s = { type = "sqs", database = "x", arn = "arn:aws:sqs:us-east-1:111122223333:q" } }
  }

  expect_failures = [var.event_sources]
}

run "wrong_event_sources_29" {
  command = plan

  variables {
    timeout       = 841
    event_sources = { s = { type = "documentdb", arn = "arn:aws:rds:us-east-1:111122223333:cluster:shop", secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:x-a1b2c3", database = "x" } }
  }

  expect_failures = [var.event_sources]
}

run "wrong_async_1" {
  command = plan

  variables {
    async = { max_age_seconds = 59 }
  }

  expect_failures = [var.async]
}

run "wrong_async_2" {
  command = plan

  variables {
    async = { retries = 3 }
  }

  expect_failures = [var.async]
}

run "wrong_async_3" {
  command = plan

  variables {
    async = { on_failure = { arn = "arn:aws:sqs:us-east-1:111122223333:q.fifo" } }
  }

  expect_failures = [var.async]
}

run "wrong_async_4" {
  command = plan

  variables {
    async = { on_success = { arn = "arn:aws:s3:::b" } }
  }

  expect_failures = [var.async]
}

run "wrong_invoke_permissions_1" {
  command = plan

  variables {
    invoke_permissions = { "A B" = { principal = "111122223333" } }
  }

  expect_failures = [var.invoke_permissions]
}

run "wrong_invoke_permissions_2" {
  command = plan

  variables {
    invoke_permissions = { a = { principal = "me" } }
  }

  expect_failures = [var.invoke_permissions]
}

run "wrong_invoke_permissions_3" {
  command = plan

  variables {
    invoke_permissions = { a = { principal = "*" } }
  }

  expect_failures = [var.invoke_permissions]
}

run "wrong_invoke_permissions_4" {
  command = plan

  variables {
    invoke_permissions = { a = { principal = "events.amazonaws.com" } }
  }

  expect_failures = [var.invoke_permissions]
}

run "wrong_invoke_permissions_5" {
  command = plan

  variables {
    invoke_permissions = { a = { principal = "s3.amazonaws.com", source_arn = "arn:aws:s3:::b" } }
  }

  expect_failures = [var.invoke_permissions]
}

run "wrong_invoke_permissions_6" {
  command = plan

  variables {
    invoke_permissions = { a = { principal = "events.amazonaws.com", source_account = "1" } }
  }

  expect_failures = [var.invoke_permissions]
}

run "wrong_resource_policy_1" {
  command = plan

  variables {
    resource_policy = "x"
  }

  expect_failures = [var.resource_policy]
}

run "wrong_resource_policy_2" {
  command = plan

  variables {
    resource_policy    = jsonencode({ Statement = [] })
    invoke_permissions = { a = { principal = "111122223333" } }
  }

  expect_failures = [var.resource_policy]
}

run "wrong_resource_policy_3" {
  command = plan

  variables {
    resource_policy = jsonencode({ Statement = [] })
    function_url    = { public = true }
  }

  expect_failures = [var.resource_policy]
}

run "wrong_function_url_1" {
  command = plan

  variables {
    function_url = { principals = { a = "*" } }
  }

  expect_failures = [var.function_url]
}

run "wrong_function_url_2" {
  command = plan

  variables {
    function_url = { public = true, principals = { a = "111122223333" } }
  }

  expect_failures = [var.function_url]
}

run "wrong_function_url_3" {
  command = plan

  variables {
    function_url = { cors = { allow_origins = [] } }
  }

  expect_failures = [var.function_url]
}

run "wrong_function_url_4" {
  command = plan

  variables {
    function_url = { cors = { allow_origins = ["*"], allow_credentials = true } }
  }

  expect_failures = [var.function_url]
}

run "wrong_invocation_1" {
  command = plan

  variables {
    invocation = { input = "x{" }
  }

  expect_failures = [var.invocation]
}

run "wrong_invocation_2" {
  command = plan

  variables {
    invocation       = {}
    tenant_isolation = true
  }

  expect_failures = [var.invocation]
}

run "wrong_invocation_tenant_without_isolation" {
  command = plan

  variables {
    invocation = { tenant_id = "blue" }
  }

  expect_failures = [var.invocation]
}

run "wrong_invocation_tenant_name" {
  command = plan

  variables {
    invocation       = { tenant_id = "blue#1" }
    tenant_isolation = true
  }

  expect_failures = [var.invocation]
}

run "wrong_deployer_1" {
  command = plan

  variables {
    deployer = { principal_arns = {} }
  }

  expect_failures = [var.deployer]
}

run "wrong_deployer_2" {
  command = plan

  variables {
    deployer = { principal_arns = { a = "arn:aws:iam::111122223333:role/*" } }
  }

  expect_failures = [var.deployer]
}

run "wrong_deployer_3" {
  command = plan

  variables {
    deployer = { principal_arns = { a = "arn:aws:iam::111122223333:role/ci" }, artifacts = { bucket_arn = "arn:aws:s3:::b", prefix = "a/*" } }
  }

  expect_failures = [var.deployer]
}

run "wrong_managed_policy_arns_1" {
  command = plan

  variables {
    managed_policy_arns = ["x"]
  }

  expect_failures = [var.managed_policy_arns]
}

run "wrong_inline_policies_1" {
  command = plan

  variables {
    inline_policies = { lambda = "{}" }
  }

  expect_failures = [var.inline_policies]
}

run "wrong_inline_policies_2" {
  command = plan

  variables {
    inline_policies = { a = "x" }
  }

  expect_failures = [var.inline_policies]
}

run "wrong_permissions_boundary_arn_1" {
  command = plan

  variables {
    permissions_boundary_arn = "x"
  }

  expect_failures = [var.permissions_boundary_arn]
}

run "wrong_encryption_1" {
  command = plan

  variables {
    encryption  = "off"
    kms_key_arn = null
  }

  expect_failures = [var.encryption]
}

run "wrong_kms_key_arn_1" {
  command = plan

  variables {
    kms_key_arn = "alias/x"
  }

  expect_failures = [var.kms_key_arn]
}

run "wrong_kms_key_arn_2" {
  command = plan

  variables {
    kms_key_arn = null
  }

  expect_failures = [var.kms_key_arn]
}

run "wrong_kms_key_arn_3" {
  command = plan

  variables {
    encryption = "aws_key"
  }

  expect_failures = [var.kms_key_arn]
}

run "wrong_logs_1" {
  command = plan

  variables {
    logs = { retention_in_days = 2 }
  }

  expect_failures = [var.logs]
}

run "wrong_logs_2" {
  command = plan

  variables {
    logs = { format = "Text", app_level = "INFO" }
  }

  expect_failures = [var.logs]
}

run "wrong_logs_3" {
  command = plan

  variables {
    logs = { app_level = "ALL" }
  }

  expect_failures = [var.logs]
}

run "wrong_alarms_1" {
  command = plan

  variables {
    alarms = { sns_topic_arn = "x" }
  }

  expect_failures = [var.alarms]
}

run "wrong_alarms_2" {
  command = plan

  variables {
    alarms = { disabled = ["x"] }
  }

  expect_failures = [var.alarms]
}

run "wrong_alarms_3" {
  command = plan

  variables {
    alarms = { thresholds = { errors = 0 } }
  }

  expect_failures = [var.alarms]
}

run "wrong_alerts_1" {
  command = plan

  variables {
    durable = { execution_timeout = 60 }
    alerts  = { "A" = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:t" } }
  }

  expect_failures = [var.alerts]
}

run "wrong_alerts_2" {
  command = plan

  variables {
    durable = { execution_timeout = 60 }
    alerts  = { a = { sns_topic_arn = "x" } }
  }

  expect_failures = [var.alerts]
}

run "wrong_alerts_3" {
  command = plan

  variables {
    durable = { execution_timeout = 60 }
    alerts  = { a = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:t", events = ["X"] } }
  }

  expect_failures = [var.alerts]
}

run "wrong_alerts_4" {
  command = plan

  variables {
    alerts = { a = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:t" } }
  }

  expect_failures = [var.alerts]
}

run "wrong_scaling_without_copies" {
  command = plan

  variables {
    provisioned_scaling = { max = 5 }
  }

  expect_failures = [var.provisioned_scaling]
}

run "wrong_scaling_max_too_small" {
  command = plan

  variables {
    provisioned_concurrency = 5
    provisioned_scaling     = { max = 4 }
  }

  expect_failures = [var.provisioned_scaling]
}

run "wrong_scaling_max_above_reserved" {
  command = plan

  variables {
    reserved_concurrency    = 10
    provisioned_concurrency = 5
    provisioned_scaling     = { max = 11 }
  }

  expect_failures = [var.provisioned_scaling]
}

run "wrong_scaling_target_too_high" {
  command = plan

  variables {
    provisioned_concurrency = 1
    provisioned_scaling     = { max = 5, target_percent = 91 }
  }

  expect_failures = [var.provisioned_scaling]
}

run "wrong_scaling_nothing_to_do" {
  command = plan

  variables {
    provisioned_concurrency = 1
    provisioned_scaling     = { max = 5, by_load = false }
  }

  expect_failures = [var.provisioned_scaling]
}

run "wrong_scaling_label" {
  command = plan

  variables {
    provisioned_concurrency = 1
    provisioned_scaling     = { max = 5, schedules = { "Day 1" = { expression = "cron(0 7 * * ? *)", min = 1, max = 5 } } }
  }

  expect_failures = [var.provisioned_scaling]
}

run "wrong_scaling_expression" {
  command = plan

  variables {
    provisioned_concurrency = 1
    provisioned_scaling     = { max = 5, schedules = { day = { expression = "0 7 * * *", min = 1, max = 5 } } }
  }

  expect_failures = [var.provisioned_scaling]
}

run "wrong_scaling_schedule_zero" {
  command = plan

  variables {
    provisioned_concurrency = 1
    provisioned_scaling     = { max = 5, schedules = { night = { expression = "cron(0 20 * * ? *)", min = 0, max = 0 } } }
  }

  expect_failures = [var.provisioned_scaling]
}

run "wrong_code_6" {
  command = plan

  variables {
    code = { file = "orders-jar" }
  }

  expect_failures = [var.code]
}

run "wrong_durable_with_a_queue" {
  command = plan

  variables {
    durable       = { execution_timeout = 1801 }
    event_sources = { orders = { type = "sqs", arn = "arn:aws:sqs:us-east-1:111122223333:orders" } }
  }

  expect_failures = [var.durable]
}

run "wrong_durable_with_a_queue_on_servers" {
  command = plan

  variables {
    memory_size       = 2048
    capacity_provider = { arn = "arn:aws:lambda:us-east-1:111122223333:capacity-provider:x" }
    durable           = { execution_timeout = 5401 }
    event_sources     = { orders = { type = "sqs", arn = "arn:aws:sqs:us-east-1:111122223333:orders" } }
  }

  expect_failures = [var.durable]
}

run "wrong_durable_with_an_address" {
  command = plan

  variables {
    durable      = { execution_timeout = 1801 }
    function_url = {}
  }

  expect_failures = [var.durable]
}

run "wrong_durable_with_an_invocation" {
  command = plan

  variables {
    durable    = { execution_timeout = 1801 }
    invocation = {}
  }

  expect_failures = [var.durable]
}

run "wrong_durable_source_on_failure" {
  command = plan

  variables {
    durable       = { execution_timeout = 60 }
    event_sources = { table = { type = "dynamodb", arn = "arn:aws:dynamodb:us-east-1:111122223333:table/orders/stream/2026", on_failure = { arn = "arn:aws:sqs:us-east-1:111122223333:failed" } } }
  }

  expect_failures = [var.durable]
}

run "wrong_async_durable_on_failure" {
  command = plan

  variables {
    durable = { execution_timeout = 60 }
    async   = { on_failure = { arn = "arn:aws:s3:::shop-failed" } }
  }

  expect_failures = [var.async]
}

run "wrong_async_durable_on_success" {
  command = plan

  variables {
    durable = { execution_timeout = 60 }
    async   = { on_success = { arn = "arn:aws:sqs:us-east-1:111122223333:done" } }
  }

  expect_failures = [var.async]
}

run "wrong_capacity_provider_runtime" {
  command = plan

  variables {
    runtime           = "python3.12"
    memory_size       = 2048
    capacity_provider = { arn = "arn:aws:lambda:us-east-1:111122223333:capacity-provider:x" }
  }

  expect_failures = [var.capacity_provider]
}

run "wrong_event_sources_max_concurrency" {
  command = plan

  variables {
    event_sources = { s = { type = "sqs", max_concurrency = 1001, arn = "arn:aws:sqs:us-east-1:111122223333:q" } }
  }

  expect_failures = [var.event_sources]
}

run "wrong_event_sources_kafka_retries_without_pollers" {
  command = plan

  variables {
    event_sources = { s = { type = "msk", arn = "arn:aws:kafka:us-east-1:111122223333:cluster/shop/abc-1", topic = "t", retries = 3 } }
  }

  expect_failures = [var.event_sources]
}

run "wrong_event_sources_kafka_parallel" {
  command = plan

  variables {
    event_sources = { s = { type = "msk", arn = "arn:aws:kafka:us-east-1:111122223333:cluster/shop/abc-1", topic = "t", pollers = { min = 1, max = 5 }, parallel = 2 } }
  }

  expect_failures = [var.event_sources]
}

run "bucket_key_without_bucket_fails" {
  command = plan

  variables {
    file_system = { arn = "arn:aws:s3files:us-east-1:111122223333:file-system/fs-0123456789abcdef0/access-point/fsap-0123456789abcdef0", path = "/mnt/data", bucket_kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/33333333-3333-4333-8333-333333333333" }
    network     = { subnet_ids = ["subnet-0123456789abcdef0"], security_group_ids = ["sg-0123456789abcdef0"] }
  }

  expect_failures = [var.file_system]
}

run "scaling_waits_and_seasons" {
  command   = apply
  state_key = "scaling_waits"

  variables {
    provisioned_concurrency = 2
    provisioned_scaling = {
      max                         = 20
      wait_after_adding_seconds   = 60
      wait_after_removing_seconds = 600
      schedules                   = { sale = { expression = "cron(0 7 * * ? *)", min = 10, max = 20, start_time = "2026-11-20T00:00:00Z", end_time = "2026-12-01T00:00:00Z" } }
    }
  }

  assert {
    condition     = aws_appautoscaling_policy.this[0].target_tracking_scaling_policy_configuration[0].scale_out_cooldown == 60 && aws_appautoscaling_policy.this[0].target_tracking_scaling_policy_configuration[0].scale_in_cooldown == 600
    error_message = "The pauses must reach the policy."
  }

  assert {
    condition     = aws_appautoscaling_scheduled_action.this["sale"].start_time == "2026-11-20T00:00:00Z" && aws_appautoscaling_scheduled_action.this["sale"].end_time == "2026-12-01T00:00:00Z"
    error_message = "The season must reach the schedule."
  }
}

run "scaling_without_waits_and_seasons" {
  command   = apply
  state_key = "scaling_waits"

  variables {
    provisioned_concurrency = 2
    provisioned_scaling     = { max = 20, schedules = { sale = { expression = "cron(0 7 * * ? *)", min = 10, max = 20 } } }
  }

  assert {
    condition     = aws_appautoscaling_policy.this[0].target_tracking_scaling_policy_configuration[0].scale_out_cooldown == null && aws_appautoscaling_policy.this[0].target_tracking_scaling_policy_configuration[0].scale_in_cooldown == null && aws_appautoscaling_scheduled_action.this["sale"].start_time == null && aws_appautoscaling_scheduled_action.this["sale"].end_time == null
    error_message = "Without the fields nothing is sent."
  }
}

run "layers_keep_old_versions" {
  command = apply

  variables {
    layers = {
      kept    = { file = "tests/code.zip", accounts = ["444455556666"], keep_old_versions = true }
      deleted = { file = "tests/code.zip", accounts = ["444455556666"] }
    }
  }

  assert {
    condition     = aws_lambda_layer_version.this["kept"].skip_destroy && aws_lambda_layer_version_permission.this["kept/444455556666"].skip_destroy && !aws_lambda_layer_version.this["deleted"].skip_destroy && !aws_lambda_layer_version_permission.this["deleted/444455556666"].skip_destroy
    error_message = "Only the layer that asks for it keeps its old versions, and who may use them."
  }
}

run "groups_on_destroy" {
  command = apply

  variables {
    network = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"], security_group_ids_on_destroy = ["sg-0a1b2c3d4e5f60009"] }
  }

  assert {
    condition     = aws_lambda_function.pipeline[0].replace_security_groups_on_destroy && one(aws_lambda_function.pipeline[0].replacement_security_group_ids) == "sg-0a1b2c3d4e5f60009" && one(aws_lambda_function.pipeline[0].vpc_config[0].security_group_ids) == "sg-0a1b2c3d4e5f60001"
    error_message = "The groups for the end must reach the function."
  }
}

run "groups_on_destroy_terraform" {
  command = apply

  variables {
    code    = { managed_by = "terraform", s3 = { bucket = "shop-code", key = "orders/1.zip" } }
    network = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"], security_group_ids_on_destroy = ["sg-0a1b2c3d4e5f60009"] }
  }

  assert {
    condition     = aws_lambda_function.terraform[0].replace_security_groups_on_destroy && one(aws_lambda_function.terraform[0].replacement_security_group_ids) == "sg-0a1b2c3d4e5f60009"
    error_message = "The groups for the end must reach the function."
  }
}

run "groups_on_destroy_left_out" {
  command = apply

  variables {
    network = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"] }
  }

  assert {
    condition     = aws_lambda_function.pipeline[0].replace_security_groups_on_destroy == null && aws_lambda_function.pipeline[0].replacement_security_group_ids == null
    error_message = "Without the field nothing is sent."
  }
}

run "source_schema_registry" {
  command   = apply
  state_key = "source_schema_registry"

  variables {
    event_sources = {
      glue      = { type = "msk", arn = "arn:aws:kafka:us-east-1:111122223333:cluster/shop/abc-1", topic = "orders", pollers = { min = 1, max = 2 }, schema_registry = { uri = "arn:aws:glue:us-east-1:111122223333:registry/shop" } }
      confluent = { type = "kafka", topic = "clicks", brokers = ["b1.example.com:9096"], login = "BASIC_AUTH", secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:kafka-a1b2c3", consumer_group_id = "shop", pollers = { min = 1, max = 2 }, schema_registry = { uri = "https://schemas.example.com", validate = ["KEY", "VALUE"], format = "SOURCE", login = "BASIC_AUTH", secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:schemas-a1b2c3", root_ca_secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:ca-a1b2c3" } }
    }
  }

  assert {
    condition     = aws_lambda_event_source_mapping.this["glue"].amazon_managed_kafka_event_source_config[0].schema_registry_config[0].schema_registry_uri == "arn:aws:glue:us-east-1:111122223333:registry/shop" && aws_lambda_event_source_mapping.this["glue"].amazon_managed_kafka_event_source_config[0].schema_registry_config[0].event_record_format == "JSON" && one(aws_lambda_event_source_mapping.this["glue"].amazon_managed_kafka_event_source_config[0].schema_registry_config[0].schema_validation_config).attribute == "VALUE" && length(aws_lambda_event_source_mapping.this["glue"].amazon_managed_kafka_event_source_config[0].schema_registry_config[0].access_config) == 0
    error_message = "The Glue registry is wrong."
  }

  assert {
    condition     = aws_lambda_event_source_mapping.this["confluent"].self_managed_kafka_event_source_config[0].consumer_group_id == "shop" && aws_lambda_event_source_mapping.this["confluent"].self_managed_kafka_event_source_config[0].schema_registry_config[0].event_record_format == "SOURCE" && length(aws_lambda_event_source_mapping.this["confluent"].self_managed_kafka_event_source_config[0].schema_registry_config[0].schema_validation_config) == 2 && { for item in aws_lambda_event_source_mapping.this["confluent"].self_managed_kafka_event_source_config[0].schema_registry_config[0].access_config : item.type => item.uri } == { BASIC_AUTH = "arn:aws:secretsmanager:us-east-1:111122223333:secret:schemas-a1b2c3", SERVER_ROOT_CA_CERTIFICATE = "arn:aws:secretsmanager:us-east-1:111122223333:secret:ca-a1b2c3" }
    error_message = "The Confluent registry is wrong."
  }

  assert {
    condition     = jsonencode(one([for item in local.statements : item if try(item.Sid, "-") == "ReadSchemaRegistry"]).Resource) == jsonencode(["arn:aws:glue:us-east-1:111122223333:registry/shop"]) && jsonencode(one([for item in local.statements : item if try(item.Sid, "-") == "ReadSchemas"]).Action) == jsonencode(["glue:GetSchemaVersion"]) && length(one([for item in local.statements : item if try(item.Sid, "-") == "ReadSecrets"]).Resource) == 3
    error_message = "The rights for the registries are wrong."
  }
}

run "source_schema_registry_other_logins" {
  command = apply

  variables {
    event_sources = {
      token       = { type = "msk", arn = "arn:aws:kafka:us-east-1:111122223333:cluster/shop/abc-1", topic = "orders", pollers = { min = 1, max = 2 }, schema_registry = { uri = "https://schemas.example.com", login = "OAUTHBEARER_AUTH", secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:token-a1b2c3" } }
      certificate = { type = "msk", arn = "arn:aws:kafka:us-east-1:111122223333:cluster/shop/abc-1", topic = "orders", pollers = { min = 1, max = 2 }, schema_registry = { uri = "https://schemas.example.com", login = "CLIENT_CERTIFICATE_TLS_AUTH", secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:certificate-a1b2c3" } }
    }
  }

  assert {
    condition     = { for label, source in aws_lambda_event_source_mapping.this : label => one(source.amazon_managed_kafka_event_source_config[0].schema_registry_config[0].access_config).type } == { token = "OAUTHBEARER_AUTH", certificate = "CLIENT_CERTIFICATE_TLS_AUTH" }
    error_message = "Each login must reach the registry."
  }
}

run "source_without_schema_registry" {
  command   = apply
  state_key = "source_schema_registry"

  variables {
    event_sources = { glue = { type = "msk", arn = "arn:aws:kafka:us-east-1:111122223333:cluster/shop/abc-1", topic = "orders", consumer_group_id = "shop" }, plain = { type = "msk", arn = "arn:aws:kafka:us-east-1:111122223333:cluster/shop/abc-1", topic = "orders" } }
  }

  assert {
    condition     = length(aws_lambda_event_source_mapping.this["glue"].amazon_managed_kafka_event_source_config[0].schema_registry_config) == 0 && !contains([for item in local.statements : try(item.Sid, "-")], "ReadSchemaRegistry") && !contains([for item in local.statements : try(item.Sid, "-")], "ReadSchemas")
    error_message = "Without a registry there is no block and no right."
  }
}

run "invocation_for_a_tenant" {
  command = apply

  variables {
    tenant_isolation = true
    invocation       = { tenant_id = "blue" }
  }

  assert {
    condition     = aws_lambda_invocation.this[0].tenant_id == "blue"
    error_message = "The call must name its tenant."
  }
}

run "invocation_without_a_tenant" {
  command = apply

  variables {
    invocation = {}
  }

  assert {
    condition     = aws_lambda_invocation.this[0].tenant_id == null
    error_message = "Without the field nothing is sent."
  }
}

run "release_alerts" {
  command   = apply
  state_key = "release_alerts"

  variables {
    release = {
      alerts = {
        team = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:on-call", kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/22222222-2222-4222-8222-222222222222" }
        chat = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:chat", events = ["started", "succeeded"] }
      }
    }
  }

  assert {
    condition     = { for item in aws_codedeploy_deployment_group.this[0].trigger_configuration : item.trigger_name => [item.trigger_target_arn, join(",", sort(item.trigger_events))] } == { team = ["arn:aws:sns:us-east-1:111122223333:on-call", "DeploymentFailure,DeploymentRollback,DeploymentStop"], chat = ["arn:aws:sns:us-east-1:111122223333:chat", "DeploymentStart,DeploymentSuccess"] }
    error_message = "Each alert must have its topic and events."
  }

  assert {
    condition     = jsonencode(one([for item in local.release_statements : item if item.Sid == "SendAlerts"]).Resource) == jsonencode(["arn:aws:sns:us-east-1:111122223333:chat", "arn:aws:sns:us-east-1:111122223333:on-call"]) && jsonencode(one([for item in local.release_statements : item if item.Sid == "UseAlertKeys"]).Resource) == jsonencode(["arn:aws:kms:us-east-1:111122223333:key/22222222-2222-4222-8222-222222222222"])
    error_message = "The role of the release may only send to these topics."
  }
}

run "release_without_alerts" {
  command   = apply
  state_key = "release_alerts"

  variables {
    release = {}
  }

  assert {
    condition     = length(aws_codedeploy_deployment_group.this[0].trigger_configuration) == 0 && jsonencode(local.release_statements[*].Sid) == jsonencode(["MoveAlias", "ReadAlarms"])
    error_message = "Without alerts there is no trigger and no right to send."
  }
}

run "wrong_scaling_wait" {
  command = plan

  variables {
    provisioned_concurrency = 2
    provisioned_scaling     = { max = 20, wait_after_adding_seconds = 3601 }
  }

  expect_failures = [var.provisioned_scaling]
}

run "wrong_scaling_wait_by_time_only" {
  command = plan

  variables {
    provisioned_concurrency = 2
    provisioned_scaling     = { max = 20, by_load = false, wait_after_removing_seconds = 60, schedules = { day = { expression = "cron(0 7 * * ? *)", min = 2, max = 3 } } }
  }

  expect_failures = [var.provisioned_scaling]
}

run "wrong_scaling_start_time" {
  command = plan

  variables {
    provisioned_concurrency = 2
    provisioned_scaling     = { max = 20, schedules = { day = { expression = "cron(0 7 * * ? *)", min = 2, max = 3, start_time = "tomorrow" } } }
  }

  expect_failures = [var.provisioned_scaling]
}

run "wrong_scaling_end_before_start" {
  command = plan

  variables {
    provisioned_concurrency = 2
    provisioned_scaling     = { max = 20, schedules = { day = { expression = "cron(0 7 * * ? *)", min = 2, max = 3, start_time = "2026-12-01T00:00:00Z", end_time = "2026-11-01T00:00:00Z" } } }
  }

  expect_failures = [var.provisioned_scaling]
}

run "wrong_network_groups_on_destroy" {
  command = plan

  variables {
    network = { subnet_ids = ["subnet-0a1b2c3d4e5f60001"], security_group_ids = ["sg-0a1b2c3d4e5f60001"], multi_az = false, security_group_ids_on_destroy = ["default"] }
  }

  expect_failures = [var.network]
}

run "wrong_schema_registry_without_pollers" {
  command = plan

  variables {
    event_sources = { a = { type = "msk", arn = "arn:aws:kafka:us-east-1:111122223333:cluster/shop/abc-1", topic = "orders", schema_registry = { uri = "arn:aws:glue:us-east-1:111122223333:registry/shop" } } }
  }

  expect_failures = [var.event_sources]
}

run "wrong_schema_registry_address" {
  command = plan

  variables {
    event_sources = { a = { type = "msk", arn = "arn:aws:kafka:us-east-1:111122223333:cluster/shop/abc-1", topic = "orders", pollers = { min = 1, max = 2 }, schema_registry = { uri = "http://schemas.example.com" } } }
  }

  expect_failures = [var.event_sources]
}

run "wrong_schema_registry_validate" {
  command = plan

  variables {
    event_sources = { a = { type = "msk", arn = "arn:aws:kafka:us-east-1:111122223333:cluster/shop/abc-1", topic = "orders", pollers = { min = 1, max = 2 }, schema_registry = { uri = "arn:aws:glue:us-east-1:111122223333:registry/shop", validate = [] } } }
  }

  expect_failures = [var.event_sources]
}

run "wrong_schema_registry_format" {
  command = plan

  variables {
    event_sources = { a = { type = "msk", arn = "arn:aws:kafka:us-east-1:111122223333:cluster/shop/abc-1", topic = "orders", pollers = { min = 1, max = 2 }, schema_registry = { uri = "arn:aws:glue:us-east-1:111122223333:registry/shop", format = "AVRO" } } }
  }

  expect_failures = [var.event_sources]
}

run "wrong_schema_registry_login_for_glue" {
  command = plan

  variables {
    event_sources = { a = { type = "msk", arn = "arn:aws:kafka:us-east-1:111122223333:cluster/shop/abc-1", topic = "orders", pollers = { min = 1, max = 2 }, schema_registry = { uri = "arn:aws:glue:us-east-1:111122223333:registry/shop", login = "BASIC_AUTH", secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:a-a1b2c3" } } }
  }

  expect_failures = [var.event_sources]
}

run "wrong_schema_registry_login_without_secret" {
  command = plan

  variables {
    event_sources = { a = { type = "msk", arn = "arn:aws:kafka:us-east-1:111122223333:cluster/shop/abc-1", topic = "orders", pollers = { min = 1, max = 2 }, schema_registry = { uri = "https://schemas.example.com", login = "BASIC_AUTH" } } }
  }

  expect_failures = [var.event_sources]
}

run "wrong_schema_registry_secret" {
  command = plan

  variables {
    event_sources = { a = { type = "msk", arn = "arn:aws:kafka:us-east-1:111122223333:cluster/shop/abc-1", topic = "orders", pollers = { min = 1, max = 2 }, schema_registry = { uri = "https://schemas.example.com", root_ca_secret_arn = "ca" } } }
  }

  expect_failures = [var.event_sources]
}

run "wrong_release_alert_event" {
  command = plan

  variables {
    release = { alerts = { team = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:on-call", events = ["ready"] } } }
  }

  expect_failures = [var.release]
}

run "wrong_release_alert_topic" {
  command = plan

  variables {
    release = { alerts = { team = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:on-call.fifo" } } }
  }

  expect_failures = [var.release]
}
