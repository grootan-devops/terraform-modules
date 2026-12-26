variables {
  application = "shop"
  environment = "prod"
  name        = "web"
  kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
  revisions   = { app = { code = { bucket = "shop-releases", key = "web/1.zip" } } }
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
    defaults = { arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111", aws_account_id = "111122223333", enabled = true, key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_state = "Enabled", key_usage = "ENCRYPT_DECRYPT" }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/mocked" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:mocked" }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = { arn = "arn:aws:logs:us-east-1:111122223333:log-group:mocked" }
  }

  mock_resource "aws_lambdacore_network_connector" {
    defaults = { latest_version_arn = "arn:aws:lambda:us-east-1:111122223333:network-connector:nc-0a1b2c3d:4" }
  }

  mock_resource "aws_lambdaweb_function" {
    defaults = { arn = "arn:aws:lambda:us-east-1:111122223333:web-function/shop-prod-web" }
  }

  mock_resource "aws_lambdaweb_function_endpoint" {
    defaults = { arn = "arn:aws:lambda:us-east-1:111122223333:web-function/shop-prod-web/endpoint/live", domain_name = "abc.b7t.lambda-web.us-east-1.on.aws", regional_domain_names = { us-east-1 = "abc.b7t.lambda-web.us-east-1.on.aws" } }
  }
}

mock_provider "aws" {
  alias = "china"

  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws-cn", dns_suffix = "amazonaws.com" }
  }

  mock_data "aws_region" {
    defaults = { region = "cn-north-1" }
  }

  mock_data "aws_kms_key" {
    defaults = { arn = "arn:aws-cn:kms:cn-north-1:111122223333:key/11111111-1111-4111-8111-111111111111", aws_account_id = "111122223333", enabled = true, key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_state = "Enabled", key_usage = "ENCRYPT_DECRYPT" }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/mocked" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:mocked" }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = { arn = "arn:aws:logs:us-east-1:111122223333:log-group:mocked" }
  }

  mock_resource "aws_lambdacore_network_connector" {
    defaults = { latest_version_arn = "arn:aws:lambda:us-east-1:111122223333:network-connector:nc-0a1b2c3d:4" }
  }

  mock_resource "aws_lambdaweb_function" {
    defaults = { arn = "arn:aws:lambda:us-east-1:111122223333:web-function/shop-prod-web" }
  }

  mock_resource "aws_lambdaweb_function_endpoint" {
    defaults = { arn = "arn:aws:lambda:us-east-1:111122223333:web-function/shop-prod-web/endpoint/live", domain_name = "abc.b7t.lambda-web.us-east-1.on.aws", regional_domain_names = { us-east-1 = "abc.b7t.lambda-web.us-east-1.on.aws" } }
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
    defaults = { arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111", aws_account_id = "111122223333", enabled = false, key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_state = "Disabled", key_usage = "ENCRYPT_DECRYPT" }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/mocked" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:mocked" }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = { arn = "arn:aws:logs:us-east-1:111122223333:log-group:mocked" }
  }

  mock_resource "aws_lambdacore_network_connector" {
    defaults = { latest_version_arn = "arn:aws:lambda:us-east-1:111122223333:network-connector:nc-0a1b2c3d:4" }
  }

  mock_resource "aws_lambdaweb_function" {
    defaults = { arn = "arn:aws:lambda:us-east-1:111122223333:web-function/shop-prod-web" }
  }

  mock_resource "aws_lambdaweb_function_endpoint" {
    defaults = { arn = "arn:aws:lambda:us-east-1:111122223333:web-function/shop-prod-web/endpoint/live", domain_name = "abc.b7t.lambda-web.us-east-1.on.aws", regional_domain_names = { us-east-1 = "abc.b7t.lambda-web.us-east-1.on.aws" } }
  }
}

mock_provider "aws" {
  alias = "wrong_kind"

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
    defaults = { arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111", aws_account_id = "111122223333", enabled = true, key_manager = "CUSTOMER", key_spec = "RSA_2048", key_state = "Enabled", key_usage = "SIGN_VERIFY" }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/mocked" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:mocked" }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = { arn = "arn:aws:logs:us-east-1:111122223333:log-group:mocked" }
  }

  mock_resource "aws_lambdacore_network_connector" {
    defaults = { latest_version_arn = "arn:aws:lambda:us-east-1:111122223333:network-connector:nc-0a1b2c3d:4" }
  }

  mock_resource "aws_lambdaweb_function" {
    defaults = { arn = "arn:aws:lambda:us-east-1:111122223333:web-function/shop-prod-web" }
  }

  mock_resource "aws_lambdaweb_function_endpoint" {
    defaults = { arn = "arn:aws:lambda:us-east-1:111122223333:web-function/shop-prod-web/endpoint/live", domain_name = "abc.b7t.lambda-web.us-east-1.on.aws", regional_domain_names = { us-east-1 = "abc.b7t.lambda-web.us-east-1.on.aws" } }
  }
}

mock_provider "aws" {
  alias = "far"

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
    defaults = { arn = "arn:aws:kms:eu-west-1:111122223333:key/11111111-1111-4111-8111-111111111111", aws_account_id = "111122223333", enabled = true, key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_state = "Enabled", key_usage = "ENCRYPT_DECRYPT" }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/mocked" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:mocked" }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = { arn = "arn:aws:logs:us-east-1:111122223333:log-group:mocked" }
  }

  mock_resource "aws_lambdacore_network_connector" {
    defaults = { latest_version_arn = "arn:aws:lambda:us-east-1:111122223333:network-connector:nc-0a1b2c3d:4" }
  }

  mock_resource "aws_lambdaweb_function" {
    defaults = { arn = "arn:aws:lambda:us-east-1:111122223333:web-function/shop-prod-web" }
  }

  mock_resource "aws_lambdaweb_function_endpoint" {
    defaults = { arn = "arn:aws:lambda:us-east-1:111122223333:web-function/shop-prod-web/endpoint/live", domain_name = "abc.b7t.lambda-web.us-east-1.on.aws", regional_domain_names = { us-east-1 = "abc.b7t.lambda-web.us-east-1.on.aws" } }
  }
}

mock_provider "aws" {
  alias = "zones"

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
    defaults = { arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111", aws_account_id = "111122223333", enabled = true, key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_state = "Enabled", key_usage = "ENCRYPT_DECRYPT" }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/mocked" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:mocked" }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = { arn = "arn:aws:logs:us-east-1:111122223333:log-group:mocked" }
  }

  mock_resource "aws_lambdacore_network_connector" {
    defaults = { latest_version_arn = "arn:aws:lambda:us-east-1:111122223333:network-connector:nc-0a1b2c3d:4" }
  }

  mock_resource "aws_lambdaweb_function" {
    defaults = { arn = "arn:aws:lambda:us-east-1:111122223333:web-function/shop-prod-web" }
  }

  mock_resource "aws_lambdaweb_function_endpoint" {
    defaults = { arn = "arn:aws:lambda:us-east-1:111122223333:web-function/shop-prod-web/endpoint/live", domain_name = "abc.b7t.lambda-web.us-east-1.on.aws", regional_domain_names = { us-east-1 = "abc.b7t.lambda-web.us-east-1.on.aws" } }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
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
    defaults = { arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111", aws_account_id = "111122223333", enabled = true, key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_state = "Enabled", key_usage = "ENCRYPT_DECRYPT" }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/mocked" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:mocked" }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = { arn = "arn:aws:logs:us-east-1:111122223333:log-group:mocked" }
  }

  mock_resource "aws_lambdacore_network_connector" {
    defaults = { latest_version_arn = "arn:aws:lambda:us-east-1:111122223333:network-connector:nc-0a1b2c3d:4" }
  }

  mock_resource "aws_lambdaweb_function" {
    defaults = { arn = "arn:aws:lambda:us-east-1:111122223333:web-function/shop-prod-web" }
  }

  mock_resource "aws_lambdaweb_function_endpoint" {
    defaults = { arn = "arn:aws:lambda:us-east-1:111122223333:web-function/shop-prod-web/endpoint/live", domain_name = "abc.b7t.lambda-web.us-east-1.on.aws", regional_domain_names = { us-east-1 = "abc.b7t.lambda-web.us-east-1.on.aws" } }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1a" }
  }
}

run "defaults" {
  assert {
    condition     = aws_lambdaweb_function.this.function_name == "shop-prod-web" && aws_lambdaweb_function.this.tags["Name"] == "shop-prod-web" && aws_lambdaweb_function.this.tags["ManagedBy"] == "Terraform"
    error_message = "The function must have the name and the tags."
  }

  assert {
    condition     = aws_lambdaweb_function_revision.this["app"].kms_key_arn == var.kms_key_arn && aws_lambdaweb_function_revision.this["app"].build_config[0].runtime_config[0].runtime == "nodejs24.x" && aws_lambdaweb_function_revision.this["app"].description == "app"
    error_message = "The revision must use the key, the runtime and its label."
  }

  assert {
    condition     = aws_lambdaweb_function_revision.this["app"].build_config[0].code_config[0].s3_object[0].bucket == "shop-releases" && aws_lambdaweb_function_revision.this["app"].build_config[0].code_config[0].s3_object[0].key == "web/1.zip"
    error_message = "The revision must use the code."
  }

  assert {
    condition     = aws_lambdaweb_function_revision.this["app"].service_config[0].timeout_seconds == 30 && aws_lambdaweb_function_revision.this["app"].service_config[0].max_concurrency_per_environment == 64 && aws_lambdaweb_function_revision.this["app"].service_config[0].environment_variables == null && aws_lambdaweb_function_revision.this["app"].service_config[0].egress_network_connector_arn == null
    error_message = "The revision must have the defaults of AWS."
  }

  assert {
    condition     = length(aws_lambdaweb_function_endpoint.this) == 1 && aws_lambdaweb_function_endpoint.this["live"].auth_type == "IamAuth" && aws_lambdaweb_function_endpoint.this["live"].endpoint_type == "HomeRegion" && aws_lambdaweb_function_endpoint.this["live"].auto_deployment_mode == "Disabled"
    error_message = "There must be one endpoint that asks for IAM."
  }

  assert {
    condition     = length(aws_lambdaweb_function_endpoint.this["live"].revision_weight) == 1 && aws_lambdaweb_function_endpoint.this["live"].revision_weight[0].weight == 100 && aws_lambdaweb_function_endpoint.this["live"].revision_weight[0].revision_id == aws_lambdaweb_function_revision.this["app"].revision_id
    error_message = "All traffic must go to the only revision."
  }

  assert {
    condition     = length(aws_lambdaweb_function_endpoint.this["live"].scaling_config) == 0 && length(aws_lambdaweb_function_endpoint.this["live"].throttle_config) == 0
    error_message = "No limits by default."
  }

  assert {
    condition     = length(aws_lambdaweb_resource_policy.this) == 0 && length(aws_lambdacore_network_connector.this) == 0 && length(module.connector_role) == 0 && length(module.log_group) == 0 && length(aws_cloudwatch_log_group.other_region) == 0 && length(output.alarm_arns) == 0
    error_message = "Optional parts must not exist."
  }

  assert {
    condition     = length(module.execution_role) == 1
    error_message = "There must be a role for the code."
  }
}

run "outputs" {
  assert {
    condition     = output.id == "shop-prod-web" && output.arn == aws_lambdaweb_function.this.arn
    error_message = "id and arn must be of the function."
  }

  assert {
    condition     = output.endpoint_domain_names["live"] == "abc.b7t.lambda-web.us-east-1.on.aws" && output.regional_domain_names["live"]["us-east-1"] == "abc.b7t.lambda-web.us-east-1.on.aws" && length(output.endpoint_arns) == 1
    error_message = "The addresses must come out."
  }

  assert {
    condition     = jsondecode(output.invoke_policy_json).Statement[0].Action == "lambda:InvokeWebFunctionEndpoint" && jsonencode(jsondecode(output.invoke_policy_json).Statement[0].Resource) == jsonencode(["arn:aws:lambda:us-east-1:111122223333:web-function/shop-prod-web/endpoint/live"])
    error_message = "The policy must name only the endpoint."
  }

  assert {
    condition     = output.execution_role_arn == module.execution_role[0].arn && output.connector_version_arn == null
    error_message = "The role must come out, and no connector."
  }
}

run "every_field_of_a_revision" {
  variables {
    revisions = { app = { code = { bucket = "b-1", key = "k.zip", version_id = "abc" }, runtime = "nodejs26.x", description = "text", environment_variables = { A = "1" }, timeout_seconds = 60, requests_per_environment = 10 } }
  }

  assert {
    condition     = aws_lambdaweb_function_revision.this["app"].build_config[0].code_config[0].s3_object[0].version_id == "abc" && aws_lambdaweb_function_revision.this["app"].build_config[0].runtime_config[0].runtime == "nodejs26.x" && aws_lambdaweb_function_revision.this["app"].description == "text"
    error_message = "Code, runtime and description must arrive."
  }

  assert {
    condition     = aws_lambdaweb_function_revision.this["app"].service_config[0].environment_variables["A"] == "1" && aws_lambdaweb_function_revision.this["app"].service_config[0].timeout_seconds == 60 && aws_lambdaweb_function_revision.this["app"].service_config[0].max_concurrency_per_environment == 10
    error_message = "The settings must arrive."
  }
}

run "two_revisions" {
  variables {
    revisions = {
      v1 = { code = { bucket = "shop-releases", key = "1.zip" } }
      v2 = { code = { bucket = "shop-releases", key = "2.zip" } }
    }
    endpoints = {
      live = { weights = { v1 = 90, v2 = 10 }, max_environments = 10, requests_per_second = 500, description = "shop" }
      test = { weights = { v2 = 100 }, public = true }
    }
  }

  assert {
    condition     = length(aws_lambdaweb_function_endpoint.this["live"].revision_weight) == 2 && aws_lambdaweb_function_endpoint.this["live"].revision_weight[0].weight == 90 && aws_lambdaweb_function_endpoint.this["live"].revision_weight[0].revision_id == aws_lambdaweb_function_revision.this["v1"].revision_id && aws_lambdaweb_function_endpoint.this["live"].revision_weight[1].weight == 10 && aws_lambdaweb_function_endpoint.this["live"].revision_weight[1].revision_id == aws_lambdaweb_function_revision.this["v2"].revision_id
    error_message = "The traffic must be split."
  }

  assert {
    condition     = aws_lambdaweb_function_endpoint.this["live"].scaling_config[0].max_environments == 10 && aws_lambdaweb_function_endpoint.this["live"].throttle_config[0].rate_limit == 500 && aws_lambdaweb_function_endpoint.this["live"].description == "shop"
    error_message = "The limits must arrive."
  }

  assert {
    condition     = aws_lambdaweb_function_endpoint.this["test"].auth_type == "ApplicationManaged" && length(aws_lambdaweb_function_endpoint.this["test"].revision_weight) == 1
    error_message = "public must open only that endpoint."
  }

  assert {
    condition     = length(jsondecode(output.invoke_policy_json).Statement[0].Resource) == 1
    error_message = "A public endpoint is not in the policy."
  }
}

run "all_public" {
  variables {
    endpoints = { live = { public = true } }
  }

  assert {
    condition     = output.invoke_policy_json == null
    error_message = "No policy when all are public."
  }
}

run "nulls_are_defaults" {
  variables {
    tags                     = null
    encryption               = null
    endpoints                = null
    callers                  = null
    network                  = null
    execution_role           = null
    permissions_boundary_arn = null
    logs                     = null
    alarms                   = null
  }

  assert {
    condition     = aws_lambdaweb_function_endpoint.this["live"].auth_type == "IamAuth" && aws_lambdaweb_function_revision.this["app"].kms_key_arn == var.kms_key_arn && length(output.alarm_arns) == 0
    error_message = "null must be the default."
  }
}

run "aws_key" {
  variables {
    encryption  = "aws_key"
    kms_key_arn = null
  }

  assert {
    condition     = aws_lambdaweb_function_revision.this["app"].kms_key_arn == null && length(data.aws_kms_key.this) == 0
    error_message = "aws_key must send no key."
  }
}

run "callers" {
  state_key = "feature"

  variables {
    endpoints = { live = {}, test = {}, open = { public = true } }
    callers = {
      roles   = { role_arns = ["arn:aws:iam::444455556666:role/orders"], endpoints = ["live"] }
      account = { account_ids = ["444455556666"] }
      company = { organization_id = "o-a1b2c3d4e5" }
      site    = { cloudfront_distribution_arns = ["arn:aws:cloudfront::111122223333:distribution/EDFDVBD6EXAMPLE"] }
    }
  }

  assert {
    condition     = length(aws_lambdaweb_resource_policy.this) == 1 && aws_lambdaweb_resource_policy.this[0].resource_arn == aws_lambdaweb_function.this.arn && length(jsondecode(local.caller_policy).Statement) == 4
    error_message = "The policy must be on the function."
  }

  assert {
    condition     = jsonencode(jsondecode(local.caller_policy).Statement[3].Principal) == jsonencode({ Service = ["cloudfront.amazonaws.com"] }) && jsondecode(local.caller_policy).Statement[3].Condition.ArnEquals["aws:SourceArn"][0] == "arn:aws:cloudfront::111122223333:distribution/EDFDVBD6EXAMPLE"
    error_message = "CloudFront must be limited to the site."
  }

  assert {
    condition     = jsonencode(jsondecode(local.caller_policy).Statement[0].Principal) == jsonencode({ AWS = ["arn:aws:iam::444455556666:root"] }) && jsonencode(jsondecode(local.caller_policy).Statement[0].Resource) == jsonencode(["arn:aws:lambda:us-east-1:111122223333:web-function/shop-prod-web/endpoint/live", "arn:aws:lambda:us-east-1:111122223333:web-function/shop-prod-web/endpoint/test"])
    error_message = "An account gets all endpoints that are not public."
  }

  assert {
    condition     = jsondecode(local.caller_policy).Statement[1].Condition.StringEquals["aws:PrincipalOrgID"] == "o-a1b2c3d4e5" && jsondecode(local.caller_policy).Statement[1].Principal.AWS[0] == "*"
    error_message = "Everybody of the organization, and nobody else."
  }

  assert {
    condition     = jsondecode(local.caller_policy).Statement[2].Principal.AWS[0] == "arn:aws:iam::444455556666:role/orders" && length(jsondecode(local.caller_policy).Statement[2].Resource) == 1 && alltrue([for statement in jsondecode(local.caller_policy).Statement : statement.Action == "lambda:InvokeWebFunctionEndpoint"])
    error_message = "A role gets only its endpoint."
  }
}

run "callers_off" {
  state_key = "feature"

  assert {
    condition     = length(aws_lambdaweb_resource_policy.this) == 0 && aws_lambdaweb_function.this.arn == run.callers.arn
    error_message = "The policy goes, and the function stays."
  }
}

run "network" {
  state_key = "net"

  providers = { aws = aws.zones }

  variables {
    network = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"] }
  }

  assert {
    condition     = aws_lambdacore_network_connector.this[0].name == "shop-prod-web-web" && jsonencode(aws_lambdacore_network_connector.this[0].configuration[0].vpc_egress_configuration[0].associated_compute_resource_types) == jsonencode(["WebFunction"]) && aws_lambdacore_network_connector.this[0].configuration[0].vpc_egress_configuration[0].network_protocol == "IPv4" && length(aws_lambdacore_network_connector.this[0].configuration[0].vpc_egress_configuration[0].subnet_ids) == 2 && length(aws_lambdacore_network_connector.this[0].configuration[0].vpc_egress_configuration[0].security_group_ids) == 1
    error_message = "The connector must be for web functions in the subnets."
  }

  assert {
    condition     = aws_lambdaweb_function_revision.this["app"].service_config[0].egress_network_connector_arn == aws_lambdacore_network_connector.this[0].latest_version_arn && aws_lambdacore_network_connector.this[0].operator_role == module.connector_role[0].arn && output.connector_version_arn == aws_lambdacore_network_connector.this[0].latest_version_arn
    error_message = "The revision must use the version of the connector."
  }

  assert {
    condition     = jsonencode(local.connector_statements.CreateNetworkCards.resources) == jsonencode(["arn:aws:ec2:us-east-1:111122223333:network-interface/*", "arn:aws:ec2:us-east-1:*:subnet/subnet-0a1b2c3d4e5f60001", "arn:aws:ec2:us-east-1:*:subnet/subnet-0a1b2c3d4e5f60002", "arn:aws:ec2:us-east-1:*:security-group/sg-0a1b2c3d4e5f60001"]) && jsonencode(local.connector_statements.TagNetworkCards.conditions[0].values) == jsonencode(["network-connectors.lambda.amazonaws.com"]) && jsonencode(local.connector_statements.TagNetworkCards.actions) == jsonencode(["ec2:CreateTags"])
    error_message = "The role must reach only the given subnets and security groups."
  }
}

run "network_off" {
  state_key = "net"

  providers = { aws = aws.zones }

  assert {
    condition     = length(aws_lambdacore_network_connector.this) == 0 && length(module.connector_role) == 0 && aws_lambdaweb_function.this.arn == run.network.arn
    error_message = "The connector goes, and the function stays."
  }
}

run "network_ipv6" {
  providers = { aws = aws.zones }

  variables {
    network = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"], ipv6 = true }
  }

  assert {
    condition     = aws_lambdacore_network_connector.this[0].configuration[0].vpc_egress_configuration[0].network_protocol == "DualStack"
    error_message = "ipv6 must arrive."
  }
}

run "existing_connector" {
  variables {
    network = { connector = { version_arn = "arn:aws:lambda:us-east-1:111122223333:network-connector:nc-0a1b2c3d:7" } }
  }

  assert {
    condition     = length(aws_lambdacore_network_connector.this) == 0 && length(module.connector_role) == 0 && aws_lambdaweb_function_revision.this["app"].service_config[0].egress_network_connector_arn == "arn:aws:lambda:us-east-1:111122223333:network-connector:nc-0a1b2c3d:7"
    error_message = "The given connector must be used."
  }
}

run "network_in_one_zone" {
  command = plan

  providers = { aws = aws.one_zone }

  variables {
    network = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"] }
  }

  expect_failures = [aws_lambdacore_network_connector.this]
}

run "logs" {
  state_key = "logs"

  variables {
    logs = { create = true, retention_in_days = 30, application_level = "FATAL", system_level = "WARN" }
  }

  assert {
    condition     = module.log_group["central"].name == "/aws/lambda/web/shop-prod-web" && module.log_group["local"].name == "/aws/lambda/web/shop-prod-web.local" && module.log_group["local"].kms_key_arn == var.kms_key_arn
    error_message = "Both log groups of Lambda must exist with the key."
  }

  assert {
    condition     = aws_lambdaweb_function_revision.this["app"].service_config[0].telemetry_config[0].logging_config[0].log_group == "/aws/lambda/web/shop-prod-web" && aws_lambdaweb_function_revision.this["app"].service_config[0].telemetry_config[0].logging_config[0].application_log_level == "FATAL" && aws_lambdaweb_function_revision.this["app"].service_config[0].telemetry_config[0].logging_config[0].system_log_level == "WARN"
    error_message = "The levels must arrive."
  }

  assert {
    condition     = jsonencode(sort(local.execution_statements.WriteLogs.actions)) == jsonencode(["logs:CreateLogGroup", "logs:CreateLogStream", "logs:PutLogEvents"]) && jsonencode(local.execution_statements.WriteLogs.resources) == jsonencode(["arn:aws:logs:us-east-1:111122223333:log-group:/aws/lambda/web/shop-prod-web:*", "arn:aws:logs:*:111122223333:log-group:/aws/lambda/web/shop-prod-web.local:*"])
    error_message = "The role must write only the logs of this function."
  }
}

run "logs_off" {
  state_key = "logs"

  assert {
    condition     = length(module.log_group) == 0 && aws_lambdaweb_function.this.arn == run.logs.arn
    error_message = "The logs go, and the function stays."
  }
}

run "more_regions" {
  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/mrk-1234567890abcdef1234567890abcdef"
    endpoints = {
      live = { type = "MultiRegion", regions = ["eu-west-1", "us-east-1"] }
      each = { type = "PerRegion", regions = ["ap-northeast-1"] }
    }
    logs = { create = true }
  }

  assert {
    condition     = aws_lambdaweb_function_endpoint.this["live"].endpoint_type == "MultiRegion" && jsonencode(sort(aws_lambdaweb_function_endpoint.this["live"].regions)) == jsonencode(["eu-west-1", "us-east-1"]) && jsonencode(sort(aws_lambdaweb_function_endpoint.this["each"].regions)) == jsonencode(["ap-northeast-1", "us-east-1"])
    error_message = "The own Region must be in the list."
  }

  assert {
    condition     = jsonencode(sort(keys(aws_cloudwatch_log_group.other_region))) == jsonencode(["ap-northeast-1", "eu-west-1"]) && aws_cloudwatch_log_group.other_region["eu-west-1"].region == "eu-west-1" && aws_cloudwatch_log_group.other_region["eu-west-1"].name == "/aws/lambda/web/shop-prod-web.local" && aws_cloudwatch_log_group.other_region["eu-west-1"].kms_key_id == "arn:aws:kms:eu-west-1:111122223333:key/mrk-1234567890abcdef1234567890abcdef" && aws_cloudwatch_log_group.other_region["eu-west-1"].retention_in_days == 3
    error_message = "Each other Region must have its log group with its key."
  }
}

run "more_regions_aws_key" {
  variables {
    kms_key_arn = null
    endpoints = {
      live = { type = "MultiRegion", regions = ["eu-west-1", "us-east-1"] }
      each = { type = "PerRegion", regions = ["ap-northeast-1"] }
    }
    encryption = "aws_key"
    logs       = { create = true }
  }

  assert {
    condition     = aws_cloudwatch_log_group.other_region["eu-west-1"].kms_key_id == null
    error_message = "aws_key must send no key."
  }
}

run "own_role" {
  variables {
    execution_role = { arn = "arn:aws:iam::111122223333:role/mine" }
  }

  assert {
    condition     = length(module.execution_role) == 0 && aws_lambdaweb_function_revision.this["app"].service_config[0].execution_role_arn == "arn:aws:iam::111122223333:role/mine" && output.execution_role_arn == "arn:aws:iam::111122223333:role/mine"
    error_message = "The own role must be used."
  }
}

run "alarms" {
  state_key = "alarms"

  variables {
    endpoints = { live = { max_environments = 11 }, test = {} }
    alarms    = { create = true, sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts", disabled = ["test_errors", "memory"], thresholds = { live_errors = 9, live_requests = 1000, test_client_errors = 60 } }
  }

  assert {
    condition     = jsonencode(sort(keys(output.alarm_arns))) == jsonencode(["live_account_rate_limited", "live_account_vcpu_limited", "live_environments", "live_environments_limited", "live_errors", "live_rate_limited", "live_requests", "test_account_rate_limited", "test_account_vcpu_limited", "test_client_errors", "test_environments_limited", "test_rate_limited"])
    error_message = "Only these alarms must exist."
  }

  assert {
    condition     = local.alarms["live_errors"].threshold == 9 && local.alarms["live_environments"].threshold == 9 && local.alarms["live_errors"].namespace == "AWS/Lambda/Web" && jsonencode(local.alarms["live_errors"].dimensions) == jsonencode({ EndpointName = "live", FunctionName = "shop-prod-web" })
    error_message = "Thresholds and dimensions must be right."
  }

  assert {
    condition     = local.alarms["live_rate_limited"].namespace == "AWS/Lambda/Web/Usage" && jsonencode(local.alarms["live_rate_limited"].dimensions) == jsonencode({ EndpointName = "live", ExecutionRegion = "us-east-1", FunctionName = "shop-prod-web" }) && alltrue([for alarm in values(local.alarms) : alarm.treat_missing_data == "notBreaching"])
    error_message = "The usage alarms must name the Region."
  }
}

run "alarms_off" {
  state_key = "alarms"

  assert {
    condition     = length(output.alarm_arns) == 0 && aws_lambdaweb_function.this.arn == run.alarms.arn
    error_message = "The alarms go, and the function stays."
  }
}

run "memory_alarm" {
  variables {
    alarms = { create = true }
  }

  assert {
    condition     = jsonencode(local.alarms["memory"].dimensions) == jsonencode({ FunctionName = "shop-prod-web" }) && local.alarms["memory"].threshold == 1843 && local.alarms["live_errors"].threshold == 5
    error_message = "memory is for the whole function."
  }
}

run "china" {
  providers = { aws = aws.china }

  variables {
    kms_key_arn = "arn:aws-cn:kms:cn-north-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    callers     = { a = { account_ids = ["444455556666"] } }
  }

  assert {
    condition     = startswith(jsondecode(output.invoke_policy_json).Statement[0].Resource[0], "arn:aws-cn:lambda:cn-north-1:") && jsondecode(local.caller_policy).Statement[0].Principal.AWS[0] == "arn:aws-cn:iam::444455556666:root"
    error_message = "The partition must be in every ARN."
  }
}

run "longest_name" {
  command = plan

  providers = { aws = aws.zones }

  variables {
    name    = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
    network = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"] }
  }

  assert {
    condition     = length(aws_lambdaweb_function.this.function_name) == 64 && length(aws_lambdacore_network_connector.this[0].name) == 64 && aws_lambdacore_network_connector.this[0].name != aws_lambdaweb_function.this.function_name
    error_message = "64 characters must work, also for the connector."
  }
}

run "limits" {
  command = plan

  variables {
    revisions = { app = { code = { bucket = "shop-releases", key = "k" }, timeout_seconds = 900, requests_per_environment = 128 }, low = { code = { bucket = "shop-releases", key = "k" }, timeout_seconds = 3, requests_per_environment = 1, runtime = "python3.15" } }
    endpoints = { live = { weights = { app = 99, low = 1 }, max_environments = 10000, requests_per_second = 10000 }, b = { weights = { low = 100 }, max_environments = 2, requests_per_second = 0 } }
  }

  assert {
    condition     = aws_lambdaweb_function_endpoint.this["b"].throttle_config[0].rate_limit == 0
    error_message = "0 must arrive, to block all traffic."
  }
}

run "application_0" {
  command = plan

  variables {
    application = "-a"
  }

  expect_failures = [var.application]
}

run "application_1" {
  command = plan

  variables {
    application = ""
  }

  expect_failures = [var.application]
}

run "environment_wrong" {
  command = plan

  variables {
    environment = "production"
  }

  expect_failures = [var.environment]
}

run "name_wrong" {
  command = plan

  variables {
    name = "a-"
  }

  expect_failures = [var.name]
}

run "name_long" {
  command = plan

  variables {
    name = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
  }

  expect_failures = [var.name]
}

run "tags_many" {
  command = plan

  variables {
    tags = { for i in range(47) : "k${i}" => "v" }
  }

  expect_failures = [var.tags]
}

run "tags_aws" {
  command = plan

  variables {
    tags = { "aws:x" = "v" }
  }

  expect_failures = [var.tags]
}

run "encryption_wrong" {
  command = plan

  variables {
    encryption = "off"
  }

  expect_failures = [var.encryption]
}

run "key_alias" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:alias/a"
  }

  expect_failures = [var.kms_key_arn]
}

run "key_missing" {
  command = plan

  variables {
    kms_key_arn = null
  }

  expect_failures = [var.kms_key_arn]
}

run "key_with_aws_key" {
  command = plan

  variables {
    encryption = "aws_key"
  }

  expect_failures = [var.kms_key_arn]
}

run "key_disabled" {
  command = plan

  providers = { aws = aws.disabled }

  expect_failures = [data.aws_kms_key.this]
}

run "key_wrong_kind" {
  command = plan

  providers = { aws = aws.wrong_kind }

  expect_failures = [data.aws_kms_key.this]
}

run "key_far" {
  command = plan

  providers = { aws = aws.far }

  expect_failures = [data.aws_kms_key.this]
}

run "revisions_none" {
  command = plan

  variables {
    revisions = {}
    endpoints = {}
  }

  expect_failures = [var.revisions]
}

run "revisions_label" {
  command = plan

  variables {
    revisions = { "A b" = { code = { bucket = "shop-releases", key = "k" } } }
  }

  expect_failures = [var.revisions]
}

run "revisions_bucket" {
  command = plan

  variables {
    revisions = { app = { code = { bucket = "arn:aws:s3:::b", key = "k" } } }
  }

  expect_failures = [var.revisions]
}

run "revisions_version" {
  command = plan

  variables {
    revisions = { app = { code = { bucket = "shop-releases", key = "k", version_id = "" } } }
  }

  expect_failures = [var.revisions]
}

run "revisions_runtime" {
  command = plan

  variables {
    revisions = { app = { code = { bucket = "shop-releases", key = "k" }, runtime = "nodejs22.x" } }
  }

  expect_failures = [var.revisions]
}

run "revisions_timeout" {
  command = plan

  variables {
    revisions = { app = { code = { bucket = "shop-releases", key = "k" }, timeout_seconds = 2 } }
  }

  expect_failures = [var.revisions]
}

run "revisions_timeout_high" {
  command = plan

  variables {
    revisions = { app = { code = { bucket = "shop-releases", key = "k" }, timeout_seconds = 901 } }
  }

  expect_failures = [var.revisions]
}

run "revisions_concurrency" {
  command = plan

  variables {
    revisions = { app = { code = { bucket = "shop-releases", key = "k" }, requests_per_environment = 129 } }
  }

  expect_failures = [var.revisions]
}

run "revisions_description" {
  command = plan

  variables {
    revisions = { app = { code = { bucket = "shop-releases", key = "k" }, description = "" } }
  }

  expect_failures = [var.revisions]
}

run "revisions_reserved" {
  command = plan

  variables {
    revisions = { app = { code = { bucket = "shop-releases", key = "k" }, environment_variables = { AWS_REGION = "x" } } }
  }

  expect_failures = [var.revisions]
}

run "revisions_big" {
  command = plan

  variables {
    revisions = { app = { code = { bucket = "shop-releases", key = "k" }, environment_variables = { A = join("", [for i in range(1024) : "xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx"]) } } }
  }

  expect_failures = [var.revisions]
}

run "endpoints_label" {
  command = plan

  variables {
    endpoints = { "-a" = {} }
  }

  expect_failures = [var.endpoints]
}

run "endpoints_many" {
  command = plan

  variables {
    endpoints = { for i in range(11) : "e${i}" => {} }
  }

  expect_failures = [var.endpoints]
}

run "endpoints_unknown" {
  command = plan

  variables {
    endpoints = { live = { weights = { other = 100 } } }
  }

  expect_failures = [var.endpoints]
}

run "endpoints_sum" {
  command = plan

  variables {
    endpoints = { live = { weights = { app = 90 } } }
  }

  expect_failures = [var.endpoints]
}

run "endpoints_fraction" {
  command = plan

  variables {
    endpoints = { live = { weights = { app = 99.5 } } }
  }

  expect_failures = [var.endpoints]
}

run "endpoints_type" {
  command = plan

  variables {
    endpoints = { live = { type = "Global" } }
  }

  expect_failures = [var.endpoints]
}

run "endpoints_regions_missing" {
  command = plan

  variables {
    endpoints = { live = { type = "PerRegion" } }
  }

  expect_failures = [var.endpoints]
}

run "endpoints_regions_home" {
  command = plan

  variables {
    endpoints = { live = { regions = ["eu-west-1"] } }
  }

  expect_failures = [var.endpoints]
}

run "endpoints_regions_wrong" {
  command = plan

  variables {
    endpoints = { live = { type = "PerRegion", regions = ["europe"] } }
  }

  expect_failures = [var.endpoints]
}

run "endpoints_single_region_key" {
  command = plan

  variables {
    endpoints = { live = { type = "MultiRegion", regions = ["eu-west-1"] } }
  }

  expect_failures = [var.endpoints]
}

run "endpoints_environments" {
  command = plan

  variables {
    endpoints = { live = { max_environments = 1 } }
  }

  expect_failures = [var.endpoints]
}

run "endpoints_rate" {
  command = plan

  variables {
    endpoints = { live = { requests_per_second = 150 } }
  }

  expect_failures = [var.endpoints]
}

run "endpoints_description" {
  command = plan

  variables {
    endpoints = { live = { description = "" } }
  }

  expect_failures = [var.endpoints]
}

run "endpoints_need_weights" {
  command = plan

  variables {
    revisions = {
      v1 = { code = { bucket = "shop-releases", key = "1.zip" } }
      v2 = { code = { bucket = "shop-releases", key = "2.zip" } }
    }
  }

  expect_failures = [var.endpoints]
}

run "endpoints_three_weights" {
  command = plan

  variables {
    revisions = {
      v1 = { code = { bucket = "shop-releases", key = "1.zip" } }
      v2 = { code = { bucket = "shop-releases", key = "2.zip" } }
      v3 = { code = { bucket = "shop-releases", key = "3.zip" } }
    }
    endpoints = { live = { weights = { v1 = 40, v2 = 30, v3 = 30 } } }
  }

  expect_failures = [var.endpoints]
}

run "endpoints_regions_in_vpc" {
  command = plan

  providers = { aws = aws.zones }

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/mrk-1234567890abcdef1234567890abcdef"
    endpoints = {
      live = { type = "MultiRegion", regions = ["eu-west-1", "us-east-1"] }
      each = { type = "PerRegion", regions = ["ap-northeast-1"] }
    }
    network = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"] }
  }

  expect_failures = [var.endpoints]
}

run "endpoints_only_home" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/mrk-1234567890abcdef1234567890abcdef"
    endpoints   = { live = { type = "MultiRegion", regions = ["us-east-1"] } }
  }

  expect_failures = [aws_lambdaweb_function_endpoint.this]
}

run "callers_label" {
  command = plan

  variables {
    callers = { "A" = { account_ids = ["111122223333"] } }
  }

  expect_failures = [var.callers]
}

run "callers_none" {
  command = plan

  variables {
    callers = { a = {} }
  }

  expect_failures = [var.callers]
}

run "callers_two" {
  command = plan

  variables {
    callers = { a = { account_ids = ["111122223333"], organization_id = "o-a1b2c3d4e5" } }
  }

  expect_failures = [var.callers]
}

run "callers_role" {
  command = plan

  variables {
    callers = { a = { role_arns = ["*"] } }
  }

  expect_failures = [var.callers]
}

run "callers_account" {
  command = plan

  variables {
    callers = { a = { account_ids = ["1"] } }
  }

  expect_failures = [var.callers]
}

run "callers_organization" {
  command = plan

  variables {
    callers = { a = { organization_id = "x" } }
  }

  expect_failures = [var.callers]
}

run "callers_site" {
  command = plan

  variables {
    callers = { a = { cloudfront_distribution_arns = ["*"] } }
  }

  expect_failures = [var.callers]
}

run "callers_endpoint" {
  command = plan

  variables {
    callers = { a = { account_ids = ["111122223333"], endpoints = ["other"] } }
  }

  expect_failures = [var.callers]
}

run "callers_all_public" {
  command = plan

  variables {
    endpoints = { live = { public = true } }
    callers   = { a = { account_ids = ["111122223333"] } }
  }

  expect_failures = [aws_lambdaweb_resource_policy.this]
}

run "network_one_subnet" {
  command = plan

  variables {
    network = { subnet_ids = ["subnet-0a1b2c3d4e5f60001"], security_group_ids = ["sg-0a1b2c3d4e5f60001"] }
  }

  expect_failures = [var.network]
}

run "network_no_group" {
  command = plan

  variables {
    network = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"] }
  }

  expect_failures = [var.network]
}

run "network_both" {
  command = plan

  variables {
    network = { subnet_ids = ["subnet-0a1b2c3d4e5f60001"], connector = { version_arn = "arn:aws:lambda:us-east-1:111122223333:network-connector:nc-1:1" } }
  }

  expect_failures = [var.network]
}

run "network_ids" {
  command = plan

  variables {
    network = { subnet_ids = ["a", "b"], security_group_ids = ["c"] }
  }

  expect_failures = [var.network]
}

run "network_no_version" {
  command = plan

  variables {
    network = { connector = { version_arn = "arn:aws:lambda:us-east-1:111122223333:network-connector:nc-1" } }
  }

  expect_failures = [var.network]
}

run "network_policy" {
  command = plan

  variables {
    network = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"], operator_policy_arns = ["x"] }
  }

  expect_failures = [var.network]
}

run "execution_role_arn" {
  command = plan

  variables {
    execution_role = { arn = "x" }
  }

  expect_failures = [var.execution_role]
}

run "execution_role_both" {
  command = plan

  variables {
    execution_role = { arn = "arn:aws:iam::111122223333:role/mine", managed_policy_arns = ["arn:aws:iam::aws:policy/ReadOnlyAccess"] }
  }

  expect_failures = [var.execution_role]
}

run "execution_role_managed" {
  command = plan

  variables {
    execution_role = { managed_policy_arns = ["x"] }
  }

  expect_failures = [var.execution_role]
}

run "execution_role_json" {
  command = plan

  variables {
    execution_role = { inline_policies = { a = "x" } }
  }

  expect_failures = [var.execution_role]
}

run "execution_role_name" {
  command = plan

  variables {
    execution_role = { inline_policies = { write-logs = "{\"Statement\":[]}" } }
  }

  expect_failures = [var.execution_role]
}

run "boundary_wrong" {
  command = plan

  variables {
    permissions_boundary_arn = "x"
  }

  expect_failures = [var.permissions_boundary_arn]
}

run "logs_retention" {
  command = plan

  variables {
    logs = { retention_in_days = 2 }
  }

  expect_failures = [var.logs]
}

run "logs_level" {
  command = plan

  variables {
    logs = { application_level = "LOUD" }
  }

  expect_failures = [var.logs]
}

run "alarms_topic" {
  command = plan

  variables {
    alarms = { sns_topic_arn = "x" }
  }

  expect_failures = [var.alarms]
}

run "alarms_key" {
  command = plan

  variables {
    alarms = { disabled = ["x"] }
  }

  expect_failures = [var.alarms]
}

run "alarms_zero" {
  command = plan

  variables {
    alarms = { thresholds = { memory = 0 } }
  }

  expect_failures = [var.alarms]
}
