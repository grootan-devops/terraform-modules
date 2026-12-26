variables {
  application = "platform"
  environment = "prod"
  name        = "ecs"
}

mock_provider "aws" {
  mock_data "aws_partition" {
    defaults = { partition = "aws" }
  }
}

mock_provider "aws" {
  alias = "gov"

  mock_data "aws_partition" {
    defaults = { partition = "aws-us-gov" }
  }
}

run "defaults" {
  command = plan

  assert {
    condition     = length(aws_ecs_account_setting_default.this) == 0
    error_message = "Nothing is changed unless the caller asks for it."
  }
}

run "all_on" {
  command   = apply
  state_key = "all"

  variables {
    container_insights       = "enhanced"
    fargate_update_wait_days = 14
    fargate_update_windows   = true
    fargate_fips             = false
    ipv6_addresses           = true
    more_tasks_per_server    = true
    default_log_mode         = "blocking"
  }

  assert {
    condition     = { for name, setting in aws_ecs_account_setting_default.this : name => setting.value } == { containerInsights = "enhanced", fargateTaskRetirementWaitPeriod = "14", fargateEventWindows = "enabled", fargateFIPSMode = "disabled", dualStackIPv6 = "enabled", awsvpcTrunking = "enabled", defaultLogDriverMode = "blocking" }
    error_message = "Every input sets exactly its own setting."
  }

  assert {
    condition     = alltrue([for name, setting in aws_ecs_account_setting_default.this : setting.name == name])
    error_message = "The names are the ones of AWS."
  }
}

run "other_values" {
  command   = apply
  state_key = "all"

  variables {
    container_insights       = "basic"
    fargate_update_wait_days = 0
    ipv6_addresses           = false
    more_tasks_per_server    = false
    default_log_mode         = "non-blocking"
  }

  assert {
    condition     = { for name, setting in aws_ecs_account_setting_default.this : name => setting.value } == { containerInsights = "enabled", fargateTaskRetirementWaitPeriod = "0", dualStackIPv6 = "disabled", awsvpcTrunking = "disabled", defaultLogDriverMode = "non-blocking" }
    error_message = "Values change, and settings that are left out are no longer managed."
  }
}

run "all_off" {
  command   = apply
  state_key = "all"

  assert {
    condition     = length(aws_ecs_account_setting_default.this) == 0
    error_message = "Nothing is managed any more."
  }
}

run "insights_off_and_seven_days" {
  command = plan

  variables {
    container_insights       = "off"
    fargate_update_wait_days = 7
  }

  assert {
    condition     = { for name, setting in aws_ecs_account_setting_default.this : name => setting.value } == { containerInsights = "disabled", fargateTaskRetirementWaitPeriod = "7" }
    error_message = "off and 7 are sent too."
  }
}

run "explicit_nulls" {
  command = plan

  variables {
    container_insights       = null
    fargate_update_wait_days = null
    fargate_update_windows   = null
    fargate_fips             = null
    ipv6_addresses           = null
    more_tasks_per_server    = null
    default_log_mode         = null
  }

  assert {
    condition     = length(aws_ecs_account_setting_default.this) == 0
    error_message = "null is the same as not set."
  }
}

run "fips_in_govcloud" {
  command = plan

  providers = { aws = aws.gov }

  variables {
    fargate_fips = true
  }

  assert {
    condition     = aws_ecs_account_setting_default.this["fargateFIPSMode"].value == "enabled"
    error_message = "FIPS works in GovCloud."
  }
}

run "fips_elsewhere_is_refused" {
  command = plan

  variables {
    fargate_fips = true
  }

  expect_failures = [aws_ecs_account_setting_default.this["fargateFIPSMode"]]
}

run "refuses_application" {
  command = plan

  variables {
    application = "a b"
  }

  expect_failures = [var.application]
}

run "refuses_environment" {
  command = plan

  variables {
    environment = "production"
  }

  expect_failures = [var.environment]
}

run "refuses_name" {
  command = plan

  variables {
    name = "a/b"
  }

  expect_failures = [var.name]
}

run "refuses_container_insights" {
  command = plan

  variables {
    container_insights = "enabled"
  }

  expect_failures = [var.container_insights]
}

run "refuses_fargate_update_wait_days" {
  command = plan

  variables {
    fargate_update_wait_days = 5
  }

  expect_failures = [var.fargate_update_wait_days]
}

run "refuses_fargate_update_windows" {
  command = plan

  variables {
    fargate_update_windows = false
  }

  expect_failures = [var.fargate_update_windows]
}

run "refuses_default_log_mode" {
  command = plan

  variables {
    default_log_mode = "fast"
  }

  expect_failures = [var.default_log_mode]
}

run "refuses_long_name" {
  command = plan

  variables {
    name = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
  }

  expect_failures = [var.name]
}
