variables {
  application = "shop"
  environment = "prod"
  name        = "runner"
  code        = { bucket = "shop-releases", key = "runner/1.zip" }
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
    defaults = { arn = "arn:aws:lambda:us-east-1:111122223333:network-connector:nc-0a1b2c3d" }
  }

  mock_resource "aws_lambdamicrovms_image" {
    defaults = { arn = "arn:aws:lambda:us-east-1:111122223333:microvm-image:shop-prod-runner", latest_active_image_version = "1.0" }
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
    defaults = { arn = "arn:aws:lambda:us-east-1:111122223333:network-connector:nc-0a1b2c3d" }
  }

  mock_resource "aws_lambdamicrovms_image" {
    defaults = { arn = "arn:aws:lambda:us-east-1:111122223333:microvm-image:shop-prod-runner", latest_active_image_version = "1.0" }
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
    defaults = { arn = "arn:aws:lambda:us-east-1:111122223333:network-connector:nc-0a1b2c3d" }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  mock_resource "aws_lambdamicrovms_image" {
    defaults = { arn = "arn:aws:lambda:us-east-1:111122223333:microvm-image:shop-prod-runner", latest_active_image_version = "1.0" }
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
    defaults = { arn = "arn:aws:lambda:us-east-1:111122223333:network-connector:nc-0a1b2c3d" }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1a" }
  }

  mock_resource "aws_lambdamicrovms_image" {
    defaults = { arn = "arn:aws:lambda:us-east-1:111122223333:microvm-image:shop-prod-runner", latest_active_image_version = "1.0" }
  }
}

run "defaults" {
  assert {
    condition     = aws_lambdamicrovms_image.this.name == "shop-prod-runner" && aws_lambdamicrovms_image.this.tags["Name"] == "shop-prod-runner" && aws_lambdamicrovms_image.this.tags["ManagedBy"] == "Terraform" && aws_lambdamicrovms_image.this.code_artifact[0].uri == "s3://shop-releases/runner/1.zip"
    error_message = "Name, tags and code must arrive."
  }

  assert {
    condition     = aws_lambdamicrovms_image.this.base_image_arn == "arn:aws:lambda:us-east-1:aws:microvm-image:al2023-1" && aws_lambdamicrovms_image.this.cpu_configuration[0].architecture == "ARM_64" && aws_lambdamicrovms_image.this.additional_os_capabilities == null && aws_lambdamicrovms_image.this.environment_variables == null
    error_message = "The base image of Lambda without more rights must be used."
  }

  assert {
    condition     = aws_lambdamicrovms_image.this.build_role_arn == module.build_role[0].arn && jsonencode(local.build_statements) == jsonencode({ ReadCode = { actions = ["s3:GetObject"], resources = ["arn:aws:s3:::shop-releases/runner/1.zip"] } })
    error_message = "The build role must read only the code."
  }

  assert {
    condition     = length(aws_lambdacore_network_connector.this) == 0 && length(module.connector_role) == 0 && length(module.log_group) == 0 && length(module.execution_role) == 1
    error_message = "Optional parts must not exist."
  }
}

run "outputs" {
  assert {
    condition     = output.id == "shop-prod-runner" && output.arn == aws_lambdamicrovms_image.this.arn && output.image_version == "1.0" && output.execution_role_arn == module.execution_role[0].arn && output.connector_arn == null && output.log_group_name == null
    error_message = "The outputs must be of the image, and null for what does not exist."
  }

  assert {
    condition     = length(jsondecode(output.runner_policy_json).Statement) == 2 && jsonencode(jsondecode(output.runner_policy_json).Statement[0].Resource) == jsonencode(["arn:aws:lambda:us-east-1:111122223333:microvm-image:shop-prod-runner"]) && !strcontains(output.runner_policy_json, "Shell") && contains(jsondecode(output.runner_policy_json).Statement[0].Action, "lambda:RunMicrovm") && contains(jsondecode(output.runner_policy_json).Statement[0].Action, "lambda:CreateMicrovmAuthToken") && contains(jsondecode(output.runner_policy_json).Statement[0].Action, "lambda:TerminateMicrovm")
    error_message = "The app may use only this image, and no shell."
  }

  assert {
    condition     = output.run_parameters == jsonencode({ egressNetworkConnectors = ["arn:aws:lambda:us-east-1:aws:network-connector:aws-network-connector:INTERNET_EGRESS"], executionRoleArn = module.execution_role[0].arn, imageIdentifier = aws_lambdamicrovms_image.this.arn, ingressNetworkConnectors = ["arn:aws:lambda:us-east-1:aws:network-connector:aws-network-connector:HTTP_INGRESS"], logging = { disabled = {} } })
    error_message = "The app must get every value for RunMicrovm."
  }
}

run "every_field_of_the_image" {
  variables {
    code                  = { bucket = "shop-releases", key = "a.zip", kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111" }
    description           = "text"
    base_image            = { name = "al2030-1", version = "3" }
    environment_variables = { A = "1" }
    all_os_capabilities   = true
    ecr_repository_arns   = ["arn:aws:ecr:us-east-1:111122223333:repository/base"]
  }

  assert {
    condition     = aws_lambdamicrovms_image.this.description == "text" && aws_lambdamicrovms_image.this.base_image_version == "3" && endswith(aws_lambdamicrovms_image.this.base_image_arn, ":al2030-1") && aws_lambdamicrovms_image.this.environment_variables["A"] == "1" && jsonencode(aws_lambdamicrovms_image.this.additional_os_capabilities) == jsonencode(["ALL"])
    error_message = "Every field must arrive."
  }

  assert {
    condition     = jsonencode(local.build_statements.ReadCodeKey) == jsonencode({ actions = ["kms:Decrypt"], resources = ["arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"] }) && jsonencode(local.build_statements.ReadImages.resources) == jsonencode(["arn:aws:ecr:us-east-1:111122223333:repository/base"]) && jsonencode(local.build_statements.LogInToRegistry.actions) == jsonencode(["ecr:GetAuthorizationToken"])
    error_message = "The build role must get the key and the repository."
  }
}

run "nulls_are_defaults" {
  variables {
    tags                  = null
    encryption            = null
    description           = null
    base_image            = null
    environment_variables = null
    all_os_capabilities   = null
    ecr_repository_arns   = null
    build_role            = null
    execution_role        = null
    network               = null
    logs                  = null
  }

  assert {
    condition     = aws_lambdamicrovms_image.this.cpu_configuration[0].architecture == "ARM_64" && length(module.build_role) == 1 && length(module.execution_role) == 1
    error_message = "null must be the default."
  }
}

run "logs" {
  state_key = "logs"

  variables {
    logs        = { create = true, retention_in_days = 30 }
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
  }

  assert {
    condition     = module.log_group[0].name == "/aws/lambda-microvms/shop-prod-runner" && module.log_group[0].kms_key_arn == var.kms_key_arn && output.log_group_name == "/aws/lambda-microvms/shop-prod-runner"
    error_message = "The log group of Lambda must exist with the key."
  }

  assert {
    condition     = jsonencode(local.log_statements.WriteLogs.resources) == jsonencode(["arn:aws:logs:us-east-1:111122223333:log-group:/aws/lambda-microvms/shop-prod-runner:*"]) && length(module.execution_role) == 1
    error_message = "The roles must write only this log."
  }

  assert {
    condition     = length(jsondecode(output.runner_policy_json).Statement) == 2 && jsondecode(output.runner_policy_json).Statement[1].Action[0] == "iam:PassRole" && jsondecode(output.runner_policy_json).Statement[1].Resource[0] == module.execution_role[0].arn && jsondecode(output.runner_policy_json).Statement[1].Condition.StringEquals["iam:PassedToService"] == "lambda.amazonaws.com"
    error_message = "The app may pass only the execution role, to Lambda."
  }

  assert {
    condition     = jsondecode(output.run_parameters).logging.cloudWatch.logGroup == "/aws/lambda-microvms/shop-prod-runner"
    error_message = "The app must get the log group."
  }
}

run "logs_off" {
  state_key = "logs"

  assert {
    condition     = length(module.log_group) == 0 && length(module.execution_role) == 1 && aws_lambdamicrovms_image.this.arn == run.logs.arn
    error_message = "The logs go, and the image stays."
  }
}

run "logs_aws_key" {
  variables {
    logs       = { create = true }
    encryption = "aws_key"
  }

  assert {
    condition     = length(module.log_group) == 1
    error_message = "aws_key must send no key."
  }
}

run "network" {
  state_key = "net"

  providers = { aws = aws.zones }

  variables {
    network = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"] }
  }

  assert {
    condition     = aws_lambdacore_network_connector.this[0].name == "shop-prod-runner-microvm" && jsonencode(aws_lambdacore_network_connector.this[0].configuration[0].vpc_egress_configuration[0].associated_compute_resource_types) == jsonencode(["MicroVm"]) && aws_lambdacore_network_connector.this[0].configuration[0].vpc_egress_configuration[0].network_protocol == "IPv4" && length(aws_lambdacore_network_connector.this[0].configuration[0].vpc_egress_configuration[0].subnet_ids) == 2 && length(aws_lambdacore_network_connector.this[0].configuration[0].vpc_egress_configuration[0].security_group_ids) == 1 && aws_lambdacore_network_connector.this[0].operator_role == module.connector_role[0].arn
    error_message = "The connector must be for MicroVMs in the subnets."
  }

  assert {
    condition     = output.connector_arn == aws_lambdacore_network_connector.this[0].arn && aws_lambdamicrovms_image.this.egress_network_connectors != tolist([aws_lambdacore_network_connector.this[0].arn]) && jsonencode(jsondecode(output.run_parameters).egressNetworkConnectors) == jsonencode([aws_lambdacore_network_connector.this[0].arn])
    error_message = "The MicroVMs must use the connector, but not the build."
  }

  assert {
    condition     = length(jsondecode(output.runner_policy_json).Statement) == 3 && jsondecode(output.runner_policy_json).Statement[2].Action[0] == "lambda:PassNetworkConnector" && jsonencode(jsondecode(output.runner_policy_json).Statement[2].Resource) == jsonencode([aws_lambdacore_network_connector.this[0].arn, "${aws_lambdacore_network_connector.this[0].arn}:*"])
    error_message = "The app may pass only this connector."
  }

  assert {
    condition     = jsonencode(local.connector_statements.CreateNetworkCards.resources) == jsonencode(["arn:aws:ec2:us-east-1:111122223333:network-interface/*", "arn:aws:ec2:us-east-1:*:subnet/subnet-0a1b2c3d4e5f60001", "arn:aws:ec2:us-east-1:*:subnet/subnet-0a1b2c3d4e5f60002", "arn:aws:ec2:us-east-1:*:security-group/sg-0a1b2c3d4e5f60001"]) && local.connector_statements.TagNetworkCards.conditions[0].values[0] == "network-connectors.lambda.amazonaws.com"
    error_message = "The role must reach only the given subnets and security groups."
  }
}

run "network_off" {
  state_key = "net"

  providers = { aws = aws.zones }

  assert {
    condition     = length(aws_lambdacore_network_connector.this) == 0 && length(module.connector_role) == 0 && aws_lambdamicrovms_image.this.arn == run.network.arn
    error_message = "The connector goes, and the image stays."
  }
}

run "network_for_build" {
  providers = { aws = aws.zones }

  variables {
    network = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"], ipv6 = true, for_build = true }
  }

  assert {
    condition     = aws_lambdacore_network_connector.this[0].configuration[0].vpc_egress_configuration[0].network_protocol == "DualStack" && jsonencode(aws_lambdamicrovms_image.this.egress_network_connectors) == jsonencode([aws_lambdacore_network_connector.this[0].arn])
    error_message = "The build must use the connector."
  }
}

run "existing_connector" {
  variables {
    network = { connector = { arn = "arn:aws:lambda:us-east-1:111122223333:network-connector:nc-1" } }
  }

  assert {
    condition     = length(aws_lambdacore_network_connector.this) == 0 && length(module.connector_role) == 0 && output.connector_arn == "arn:aws:lambda:us-east-1:111122223333:network-connector:nc-1"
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

run "own_roles" {
  variables {
    build_role     = { arn = "arn:aws:iam::111122223333:role/build" }
    execution_role = { arn = "arn:aws:iam::111122223333:role/run" }
  }

  assert {
    condition     = length(module.build_role) == 0 && length(module.execution_role) == 0 && aws_lambdamicrovms_image.this.build_role_arn == "arn:aws:iam::111122223333:role/build" && output.execution_role_arn == "arn:aws:iam::111122223333:role/run" && jsondecode(output.runner_policy_json).Statement[1].Resource[0] == "arn:aws:iam::111122223333:role/run"
    error_message = "The own roles must be used."
  }

  assert {
    condition     = jsondecode(output.run_parameters).executionRoleArn == "arn:aws:iam::111122223333:role/run"
    error_message = "The app must get the own role."
  }
}

run "china" {
  providers = { aws = aws.china }

  variables {
    ecr_repository_arns = ["arn:aws-cn:ecr:cn-north-1:111122223333:repository/a"]
  }

  assert {
    condition     = startswith(aws_lambdamicrovms_image.this.base_image_arn, "arn:aws-cn:lambda:cn-north-1:aws:") && startswith(local.build_statements.ReadCode.resources[0], "arn:aws-cn:s3:::")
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
    condition     = length(aws_lambdamicrovms_image.this.name) == 64 && length(aws_lambdacore_network_connector.this[0].name) == 64 && aws_lambdacore_network_connector.this[0].name != aws_lambdamicrovms_image.this.name
    error_message = "64 characters must work, also for the connector."
  }
}

run "application_wrong" {
  command = plan

  variables {
    application = "a b"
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
    name = "a b"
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
    logs = { create = true }
  }

  expect_failures = [var.kms_key_arn]
}

run "key_with_aws_key" {
  command = plan

  variables {
    encryption  = "aws_key"
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
  }

  expect_failures = [var.kms_key_arn]
}

run "code_bucket" {
  command = plan

  variables {
    code = { bucket = "arn:aws:s3:::b", key = "k" }
  }

  expect_failures = [var.code]
}

run "code_key" {
  command = plan

  variables {
    code = { bucket = "shop-releases", key = "*" }
  }

  expect_failures = [var.code]
}

run "code_kms" {
  command = plan

  variables {
    code = { bucket = "shop-releases", key = "k", kms_key_arn = "x" }
  }

  expect_failures = [var.code]
}

run "base_image_wrong" {
  command = plan

  variables {
    base_image = { version = "new" }
  }

  expect_failures = [var.base_image]
}

run "environment_variables_wrong" {
  command = plan

  variables {
    environment_variables = { "a b" = "x" }
  }

  expect_failures = [var.environment_variables]
}

run "environment_variables_many" {
  command = plan

  variables {
    environment_variables = { for i in range(101) : "k${i}" => "v" }
  }

  expect_failures = [var.environment_variables]
}

run "ecr_wrong" {
  command = plan

  variables {
    ecr_repository_arns = ["*"]
  }

  expect_failures = [var.ecr_repository_arns]
}

run "build_role_arn" {
  command = plan

  variables {
    build_role = { arn = "x" }
  }

  expect_failures = [var.build_role]
}

run "build_role_both" {
  command = plan

  variables {
    build_role = { arn = "arn:aws:iam::111122223333:role/mine", managed_policy_arns = ["arn:aws:iam::aws:policy/ReadOnlyAccess"] }
  }

  expect_failures = [var.build_role]
}

run "build_role_managed" {
  command = plan

  variables {
    build_role = { managed_policy_arns = ["x"] }
  }

  expect_failures = [var.build_role]
}

run "build_role_json" {
  command = plan

  variables {
    build_role = { inline_policies = { a = "x" } }
  }

  expect_failures = [var.build_role]
}

run "build_role_name" {
  command = plan

  variables {
    build_role = { inline_policies = { build-image = "{\"Statement\":[]}" } }
  }

  expect_failures = [var.build_role]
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

run "network_one_subnet" {
  command = plan

  variables {
    network = { subnet_ids = ["subnet-0a1b2c3d4e5f60001"], security_group_ids = ["sg-0a1b2c3d4e5f60001"] }
  }

  expect_failures = [var.network]
}

run "network_both" {
  command = plan

  variables {
    network = { subnet_ids = ["subnet-0a1b2c3d4e5f60001"], connector = { arn = "arn:aws:lambda:us-east-1:111122223333:network-connector:nc-1" } }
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

run "network_connector" {
  command = plan

  variables {
    network = { connector = { arn = "nc-1" } }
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

run "logs_retention" {
  command = plan

  variables {
    logs = { retention_in_days = 2 }
  }

  expect_failures = [var.logs]
}
