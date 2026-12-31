variables {
  application = "platform"
  environment = "dev"
  name        = "main"
}

mock_provider "aws" {
  mock_data "aws_partition" {
    defaults = { partition = "aws", dns_suffix = "amazonaws.com" }
  }

  mock_data "aws_region" {
    defaults = { region = "us-east-1" }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/mocked" }
  }
}

run "defaults" {
  command   = apply
  state_key = "role"

  assert {
    condition     = aws_api_gateway_account.this.cloudwatch_role_arn == "arn:aws:iam::111122223333:role/mocked" && output.role_arn == "arn:aws:iam::111122223333:role/mocked" && module.role[0].name == "platform-dev-main-api-gateway-logs-us-east-1"
    error_message = "API Gateway gets a role with the Region in its name."
  }
}

run "own_role" {
  command   = apply
  state_key = "role"

  variables {
    role = { arn = "arn:aws:iam::111122223333:role/mine" }
  }

  assert {
    condition     = length(module.role) == 0 && aws_api_gateway_account.this.cloudwatch_role_arn == "arn:aws:iam::111122223333:role/mine"
    error_message = "An own role replaces the one of the module."
  }
}

run "nulls" {
  command = apply

  variables {
    tags                     = null
    role                     = null
    managed_policy_arns      = null
    permissions_boundary_arn = null
  }

  assert {
    condition     = length(module.role) == 1
    error_message = "null must be the same as not set."
  }
}

run "more_policies" {
  command = plan

  variables {
    tags                     = { Team = "platform" }
    managed_policy_arns      = ["arn:aws:iam::111122223333:policy/more"]
    permissions_boundary_arn = "arn:aws:iam::111122223333:policy/boundary"
  }

  assert {
    condition     = length(module.role) == 1 && local.policy_arns == ["arn:aws:iam::aws:policy/service-role/AmazonAPIGatewayPushToCloudWatchLogs", "arn:aws:iam::111122223333:policy/more"]
    error_message = "The role has the policy of AWS and more of yours."
  }
}

run "china" {
  command   = apply
  state_key = "china"

  override_data {
    target = data.aws_partition.current
    values = { partition = "aws-cn" }
  }

  override_data {
    target = data.aws_region.current
    values = { region = "cn-north-1" }
  }

  override_data {
    target = module.role[0].data.aws_partition.current
    values = { partition = "aws-cn", dns_suffix = "amazonaws.com.cn" }
  }

  assert {
    condition     = module.role[0].name == "platform-dev-main-api-gateway-logs-cn-north-1" && local.policy_arns == ["arn:aws-cn:iam::aws:policy/service-role/AmazonAPIGatewayPushToCloudWatchLogs"]
    error_message = "The module works in another partition."
  }
}

run "reject_application" {
  command = plan

  variables {
    application = "Platform"
  }

  expect_failures = [var.application]
}

run "reject_environment" {
  command = plan

  variables {
    environment = "production"
  }

  expect_failures = [var.environment]
}

run "reject_name" {
  command = plan

  variables {
    name = "main-"
  }

  expect_failures = [var.name]
}

run "reject_tags_count" {
  command = plan

  variables {
    tags = { for index in range(47) : "tag-${index}" => "x" }
  }

  expect_failures = [var.tags]
}

run "reject_tags_reserved" {
  command = plan

  variables {
    tags = { "AWS:x" = "x" }
  }

  expect_failures = [var.tags]
}

run "reject_role_arn" {
  command = plan

  variables {
    role = { arn = "mine" }
  }

  expect_failures = [var.role]
}

run "reject_role_with_policies" {
  command = plan

  variables {
    role                = { arn = "arn:aws:iam::111122223333:role/mine" }
    managed_policy_arns = ["arn:aws:iam::111122223333:policy/x"]
  }

  expect_failures = [var.managed_policy_arns]
}

run "reject_role_with_boundary" {
  command = plan

  variables {
    role                     = { arn = "arn:aws:iam::111122223333:role/mine" }
    permissions_boundary_arn = "arn:aws:iam::111122223333:policy/x"
  }

  expect_failures = [var.permissions_boundary_arn]
}

run "reject_policy_arn" {
  command = plan

  variables {
    managed_policy_arns = ["x"]
  }

  expect_failures = [var.managed_policy_arns]
}

run "reject_boundary_arn" {
  command = plan

  variables {
    permissions_boundary_arn = "x"
  }

  expect_failures = [var.permissions_boundary_arn]
}
