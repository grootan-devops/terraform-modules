variables {
  application     = "Orders"
  environment     = "dev"
  name            = "shop"
  kms_key_arn     = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
  artifact_bucket = "results"
  canaries        = { home = { zip_file = "home.zip" } }
}

mock_provider "aws" {
  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }
  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }
  mock_data "aws_region" {
    defaults = { region = "us-east-1" }
  }
  mock_data "aws_partition" {
    defaults = { partition = "aws" }
  }

  mock_data "aws_synthetics_runtime_version" {
    defaults = { version_name = "syn-nodejs-playwright-9.0" }
  }
  mock_resource "aws_rum_app_monitor" {
    defaults = {
      arn            = "arn:aws:rum:us-east-1:111122223333:appmonitor/Orders-dev-shop-web"
      app_monitor_id = "1a2b3c4d-1a2b-4c3d-8e4f-1a2b3c4d5e6f"
      cw_log_group   = "/aws/vendedlogs/RUMService_Orders-dev-shop-web1a2b3c4d"
    }
  }
  mock_resource "aws_synthetics_canary" {
    defaults = {
      arn        = "arn:aws:synthetics:us-east-1:111122223333:canary:x"
      engine_arn = "arn:aws:lambda:us-east-1:111122223333:function:cwsyn-orders-dev-shop-h-1a2b3c4d:1"
    }
  }
  mock_resource "aws_synthetics_group" {
    defaults = { arn = "arn:aws:synthetics:us-east-1:111122223333:group:x" }
  }
  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/x" }
  }
  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:x" }
  }
}

run "defaults" {
  command = plan

  assert {
    condition     = aws_synthetics_canary.this["home"].name == "orders-dev-shop-home" && aws_synthetics_canary.this["home"].artifact_s3_location == "s3://results/Orders-dev-shop/home"
    error_message = "Name and results folder."
  }

  assert {
    condition     = aws_synthetics_canary.this["home"].artifact_config[0].s3_encryption[0].encryption_mode == "SSE_KMS" && aws_synthetics_canary.this["home"].artifact_config[0].s3_encryption[0].kms_key_arn == "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e" && aws_synthetics_canary.this["home"].kms_key_arn == "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
    error_message = "Results and environment variables must use the key."
  }

  assert {
    condition     = aws_synthetics_canary.this["home"].runtime_version == "syn-nodejs-playwright-9.0" && data.aws_synthetics_runtime_version.this["playwright"].prefix == "syn-nodejs-playwright" && data.aws_synthetics_runtime_version.this["playwright"].latest
    error_message = "The newest Playwright runtime is the default."
  }

  assert {
    condition     = aws_synthetics_canary.this["home"].handler == "index.handler" && aws_synthetics_canary.this["home"].zip_file == "home.zip" && aws_synthetics_canary.this["home"].s3_bucket == null
    error_message = "Script."
  }

  assert {
    condition     = aws_synthetics_canary.this["home"].start_canary && aws_synthetics_canary.this["home"].delete_lambda && aws_synthetics_canary.this["home"].success_retention_period == 31 && aws_synthetics_canary.this["home"].failure_retention_period == 31
    error_message = "Start, clean-up and retention."
  }

  assert {
    condition     = aws_synthetics_canary.this["home"].schedule[0].expression == "rate(15 minutes)" && aws_synthetics_canary.this["home"].schedule[0].duration_in_seconds == 0 && aws_synthetics_canary.this["home"].schedule[0].retry_config[0].max_retries == 0
    error_message = "Schedule."
  }

  assert {
    condition     = aws_synthetics_canary.this["home"].run_config[0].timeout_in_seconds == 300 && aws_synthetics_canary.this["home"].run_config[0].active_tracing == false && length(aws_synthetics_canary.this["home"].vpc_config) == 0
    error_message = "Run settings."
  }

  assert {
    condition     = aws_synthetics_canary.this["home"].tags == tomap({ Application = "Orders", Environment = "dev", Name = "orders-dev-shop-home", ManagedBy = "Terraform" })
    error_message = "Governance tags."
  }

  assert {
    condition     = length(aws_synthetics_group.this) + length(aws_synthetics_group_association.this) + length(aws_synthetics_group_association.existing) + length(local.alarms) == 0
    error_message = "No group and no alarm."
  }

  assert {
    condition     = jsonencode(keys(local.role_statements)) == jsonencode(["FindBucket", "ListBuckets", "UseKey", "WriteLogs", "WriteMetrics", "WriteResults"])
    error_message = "Only the statements that are needed."
  }

  assert {
    condition     = jsonencode(local.role_statements.WriteResults.resources) == jsonencode(["arn:aws:s3:::results/Orders-dev-shop/*"]) && toset(local.role_statements.WriteResults.actions) == toset(["s3:PutObject", "s3:GetObject"])
    error_message = "Only the own folder."
  }

  assert {
    condition     = jsonencode(local.role_statements.FindBucket.resources) == jsonencode(["arn:aws:s3:::results"])
    error_message = "Only this bucket."
  }

  assert {
    condition     = jsonencode(local.role_statements.WriteLogs.resources) == jsonencode(["arn:aws:logs:us-east-1:111122223333:log-group:/aws/lambda/cwsyn-orders-dev-shop-home*"])
    error_message = "Only the own log groups."
  }

  assert {
    condition     = local.role_statements.WriteMetrics.conditions[0].variable == "cloudwatch:namespace" && jsonencode(local.role_statements.WriteMetrics.conditions[0].values) == jsonencode(["CloudWatchSynthetics"]) && length(local.role_statements.ListBuckets.conditions) == 0
    error_message = "Only Synthetics metrics."
  }

  assert {
    condition     = jsonencode(local.role_statements.UseKey.resources) == jsonencode(["arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"])
    error_message = "Only this key."
  }
}

run "aws_key" {
  command = plan

  variables {
    encryption  = "aws_key"
    kms_key_arn = null
  }

  assert {
    condition     = aws_synthetics_canary.this["home"].artifact_config[0].s3_encryption[0].encryption_mode == "SSE_S3" && aws_synthetics_canary.this["home"].artifact_config[0].s3_encryption[0].kms_key_arn == null && aws_synthetics_canary.this["home"].kms_key_arn == null
    error_message = "No key of your own."
  }

  assert {
    condition     = !contains(keys(local.role_statements), "UseKey") && length(data.aws_kms_key.this) == 0 && output.kms_key_arn == null
    error_message = "No key permission."
  }
}

run "every_field" {
  command = plan

  variables {
    tags                     = { Team = "web", Name = "no" }
    canary_policy_arns       = ["arn:aws:iam::111122223333:policy/p"]
    permissions_boundary_arn = "arn:aws:iam::111122223333:policy/b"
    create_canary_group      = true
    canary_group_names       = ["all"]
    canaries = {
      home = { zip_file = "home.zip" }
      api = {
        handler               = "f/api.run"
        s3_bucket             = "scripts"
        s3_key                = "api.zip"
        s3_version            = "v1"
        runtime               = "syn-nodejs-puppeteer-19.0"
        schedule              = "rate(1 hour)"
        duration_in_seconds   = 3600
        timeout_in_seconds    = 599
        max_retries           = 2
        memory_in_mb          = 3008
        ephemeral_storage     = 5120
        tracing               = true
        environment_variables = { URL = "https://example.com" }
        success_retention     = 1
        failure_retention     = 455
        enabled               = false
        vpc                   = { subnet_ids = ["subnet-1"], security_group_ids = ["sg-1"], ipv6 = true }
      }
    }
  }

  assert {
    condition     = aws_synthetics_canary.this["api"].handler == "f/api.run" && aws_synthetics_canary.this["api"].s3_bucket == "scripts" && aws_synthetics_canary.this["api"].s3_key == "api.zip" && aws_synthetics_canary.this["api"].s3_version == "v1" && aws_synthetics_canary.this["api"].zip_file == null
    error_message = "Script in S3."
  }

  assert {
    condition     = aws_synthetics_canary.this["api"].runtime_version == "syn-nodejs-puppeteer-19.0" && jsonencode(keys(data.aws_synthetics_runtime_version.this)) == jsonencode(["playwright"])
    error_message = "A full version is used as given."
  }

  assert {
    condition     = aws_synthetics_canary.this["api"].schedule[0].expression == "rate(1 hour)" && aws_synthetics_canary.this["api"].schedule[0].duration_in_seconds == 3600 && aws_synthetics_canary.this["api"].schedule[0].retry_config[0].max_retries == 2
    error_message = "Schedule."
  }

  assert {
    condition     = aws_synthetics_canary.this["api"].run_config[0].timeout_in_seconds == 599 && aws_synthetics_canary.this["api"].run_config[0].memory_in_mb == 3008 && aws_synthetics_canary.this["api"].run_config[0].ephemeral_storage == 5120 && aws_synthetics_canary.this["api"].run_config[0].active_tracing && aws_synthetics_canary.this["api"].run_config[0].environment_variables["URL"] == "https://example.com"
    error_message = "Run settings."
  }

  assert {
    condition     = aws_synthetics_canary.this["api"].success_retention_period == 1 && aws_synthetics_canary.this["api"].failure_retention_period == 455 && !aws_synthetics_canary.this["api"].start_canary
    error_message = "Retention and stop."
  }

  assert {
    condition     = aws_synthetics_canary.this["api"].vpc_config[0].subnet_ids == toset(["subnet-1"]) && aws_synthetics_canary.this["api"].vpc_config[0].security_group_ids == toset(["sg-1"]) && aws_synthetics_canary.this["api"].vpc_config[0].ipv6_allowed_for_dual_stack
    error_message = "VPC."
  }

  assert {
    condition     = aws_synthetics_canary.this["api"].tags["Team"] == "web" && aws_synthetics_canary.this["api"].tags["Name"] == "orders-dev-shop-api"
    error_message = "Tags."
  }

  assert {
    condition     = length(aws_synthetics_group_association.this) == 2 && aws_synthetics_group.this[0].name == "Orders-dev-shop" && aws_synthetics_group.this[0].tags["Team"] == "web" && aws_synthetics_group.this[0].tags["Name"] == "Orders-dev-shop"
    error_message = "Own group."
  }

  assert {
    condition     = jsonencode(keys(aws_synthetics_group_association.existing)) == jsonencode(["all/api", "all/home"]) && aws_synthetics_group_association.existing["all/api"].group_name == "all" && aws_synthetics_group_association.this["api"].group_name == "Orders-dev-shop"
    error_message = "Existing group."
  }

  assert {
    condition     = contains(keys(local.role_statements), "WriteTraces") && contains(keys(local.role_statements), "JoinVpc")
    error_message = "X-Ray and VPC permissions."
  }
}

run "apply_everything" {
  state_key = "all"
  command   = apply

  variables {
    tags                     = { Team = "web", Name = "no" }
    canary_policy_arns       = ["arn:aws:iam::111122223333:policy/p"]
    permissions_boundary_arn = "arn:aws:iam::111122223333:policy/b"
    create_canary_group      = true
    canary_group_names       = ["all"]
    canaries = {
      home = { zip_file = "home.zip" }
      api = {
        handler               = "f/api.run"
        s3_bucket             = "scripts"
        s3_key                = "api.zip"
        s3_version            = "v1"
        runtime               = "syn-nodejs-puppeteer-19.0"
        schedule              = "rate(1 hour)"
        duration_in_seconds   = 3600
        timeout_in_seconds    = 599
        max_retries           = 2
        memory_in_mb          = 3008
        ephemeral_storage     = 5120
        tracing               = true
        environment_variables = { URL = "https://example.com" }
        success_retention     = 1
        failure_retention     = 455
        enabled               = false
        vpc                   = { subnet_ids = ["subnet-1"], security_group_ids = ["sg-1"], ipv6 = true }
      }
    }
    alarms = { create = true, sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts" }
  }

  assert {
    condition     = output.canary_names == { api = "orders-dev-shop-api", home = "orders-dev-shop-home" } && output.canary_runtime_versions["api"] == "syn-nodejs-puppeteer-19.0"
    error_message = "Names and runtimes."
  }

  assert {
    condition     = jsonencode(keys(output.canary_arns)) == jsonencode(["api", "home"]) && output.kms_key_arn == "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e" && output.canary_role_arn == "arn:aws:iam::111122223333:role/x" && aws_synthetics_canary.this["api"].execution_role_arn == output.canary_role_arn
    error_message = "ARNs, key and role."
  }

  assert {
    condition     = output.canary_group_arn != null && alltrue([for link in aws_synthetics_group_association.existing : link.canary_arn == output.canary_arns["api"]]) && aws_synthetics_group_association.this["api"].canary_arn == output.canary_arns["api"]
    error_message = "Group."
  }

  assert {
    condition     = jsonencode(keys(output.alarm_arns)) == jsonencode(["home_failing"])
    error_message = "A stopped canary has no alarm."
  }
}

run "apply_off_again" {
  state_key = "all"
  command   = apply

  assert {
    condition     = output.canary_group_arn == null && length(output.alarm_arns) == 0 && jsonencode(keys(output.canary_names)) == jsonencode(["home"]) && length(aws_synthetics_group_association.existing) == 0
    error_message = "The extras go, the canary stays."
  }
}

run "runtime_puppeteer" {
  command = plan

  variables {
    canaries = { home = { zip_file = "a.zip", runtime = "puppeteer", handler = "a.b" } }
  }

  assert {
    condition     = data.aws_synthetics_runtime_version.this["puppeteer"].prefix == "syn-nodejs-puppeteer"
    error_message = "The name chooses the runtime family."
  }
}

run "runtime_selenium" {
  command = plan

  variables {
    canaries = { home = { zip_file = "a.zip", runtime = "selenium", handler = "a.b" } }
  }

  assert {
    condition     = data.aws_synthetics_runtime_version.this["selenium"].prefix == "syn-python-selenium"
    error_message = "The name chooses the runtime family."
  }
}

run "runtime_java" {
  command = plan

  variables {
    canaries = { home = { zip_file = "a.zip", runtime = "java", handler = "a.B::c" } }
  }

  assert {
    condition     = data.aws_synthetics_runtime_version.this["java"].prefix == "syn-java"
    error_message = "The name chooses the runtime family."
  }
}

run "timeout_minute" {
  command = plan

  variables {
    canaries = { home = { zip_file = "a.zip", schedule = "rate(1 minute)" } }
  }

  assert {
    condition     = aws_synthetics_canary.this["home"].run_config[0].timeout_in_seconds == 60 && aws_synthetics_canary.this["home"].schedule[0].expression == "rate(1 minute)"
    error_message = "The default timeout fits between two runs."
  }
}

run "timeout_hour" {
  command = plan

  variables {
    canaries = { home = { zip_file = "a.zip", schedule = "rate(1 hour)" } }
  }

  assert {
    condition     = aws_synthetics_canary.this["home"].run_config[0].timeout_in_seconds == 300 && aws_synthetics_canary.this["home"].schedule[0].expression == "rate(1 hour)"
    error_message = "The default timeout fits between two runs."
  }
}

run "timeout_sixty" {
  command = plan

  variables {
    canaries = { home = { zip_file = "a.zip", schedule = "rate(60 minutes)" } }
  }

  assert {
    condition     = aws_synthetics_canary.this["home"].run_config[0].timeout_in_seconds == 300 && aws_synthetics_canary.this["home"].schedule[0].expression == "rate(60 minutes)"
    error_message = "The default timeout fits between two runs."
  }
}

run "timeout_once" {
  command = plan

  variables {
    canaries = { home = { zip_file = "a.zip", schedule = "rate(0 minute)" } }
  }

  assert {
    condition     = aws_synthetics_canary.this["home"].run_config[0].timeout_in_seconds == 300 && aws_synthetics_canary.this["home"].schedule[0].expression == "rate(0 minute)"
    error_message = "The default timeout fits between two runs."
  }
}

run "timeout_cron" {
  command = plan

  variables {
    canaries = { home = { zip_file = "a.zip", schedule = "cron(0 8 ? * MON *)" } }
  }

  assert {
    condition     = aws_synthetics_canary.this["home"].run_config[0].timeout_in_seconds == 300 && aws_synthetics_canary.this["home"].schedule[0].expression == "cron(0 8 ? * MON *)"
    error_message = "The default timeout fits between two runs."
  }
}

run "vpc_defaults" {
  command = plan

  variables {
    canaries = { home = { zip_file = "a.zip", vpc = { subnet_ids = ["subnet-1"], security_group_ids = ["sg-1"] } } }
  }

  assert {
    condition     = !aws_synthetics_canary.this["home"].vpc_config[0].ipv6_allowed_for_dual_stack
    error_message = "IPv6 is off by default."
  }
}

run "nulls" {
  command = plan

  variables {
    canaries                 = { home = { zip_file = "a.zip", handler = null, runtime = null, schedule = null, enabled = null, max_retries = null, vpc = null, memory_in_mb = null, environment_variables = null, tracing = null } }
    tags                     = null
    permissions_boundary_arn = null
    canary_group_names       = null
    canary_policy_arns       = null
    alarms                   = null
    encryption               = null
    create_canary_group      = null
  }

  assert {
    condition     = aws_synthetics_canary.this["home"].start_canary && aws_synthetics_canary.this["home"].handler == "index.handler"
    error_message = "Null means the default."
  }
}

run "alarm_defaults" {
  command = plan

  variables {
    alarms = { create = true }
  }

  assert {
    condition     = local.alarms["home_failing"].metric_name == "SuccessPercent" && local.alarms["home_failing"].namespace == "CloudWatchSynthetics" && local.alarms["home_failing"].dimensions.CanaryName == "orders-dev-shop-home" && local.alarms["home_failing"].statistic == "Average" && local.alarms["home_failing"].comparison_operator == "LessThanThreshold"
    error_message = "Metric."
  }

  assert {
    condition     = local.alarms["home_failing"].threshold == 90 && local.alarms["home_failing"].period == 900 && local.alarms["home_failing"].evaluation_periods == 2 && local.alarms["home_failing"].treat_missing_data == "breaching" && local.alarms["home_failing"].warm_up_period_duration_in_minutes == 30
    error_message = "A canary that no longer runs must alarm."
  }
}

run "alarm_every_five_minutes" {
  command = plan

  variables {
    alarms   = { create = true }
    canaries = { home = { zip_file = "a.zip", schedule = "rate(5 minutes)" } }
  }

  assert {
    condition     = aws_synthetics_canary.this["home"].schedule[0].expression == "rate(5 minutes)" && local.alarms["home_failing"].period == 300 && local.alarms["home_failing"].evaluation_periods == 2 && local.alarms["home_failing"].treat_missing_data == "breaching" && local.alarms["home_failing"].warm_up_period_duration_in_minutes == 15
    error_message = "A shorter schedule shortens the alarm."
  }
}

run "alarm_slow_canary" {
  command = plan

  variables {
    alarms   = { create = true, thresholds = { home_failing = 100 } }
    canaries = { home = { zip_file = "a.zip", schedule = "rate(1 hour)", duration_in_seconds = 60 } }
  }

  assert {
    condition     = local.alarms["home_failing"].period == 3600 && local.alarms["home_failing"].threshold == 100 && local.alarms["home_failing"].treat_missing_data == "notBreaching"
    error_message = "The period covers a run, and an end is not a failure."
  }
}

run "alarm_cron" {
  command = plan

  variables {
    alarms   = { create = true }
    canaries = { home = { zip_file = "a.zip", schedule = "cron(0 8 ? * MON *)" } }
  }

  assert {
    condition     = local.alarms["home_failing"].period == 3600 && local.alarms["home_failing"].evaluation_periods == 1 && local.alarms["home_failing"].treat_missing_data == "notBreaching" && local.alarms["home_failing"].warm_up_period_duration_in_minutes == null
    error_message = "One failed run alarms."
  }
}

run "alarm_disabled" {
  command = plan

  variables {
    alarms = { create = true, disabled = ["home_failing"] }
  }

  assert {
    condition     = length(local.alarms) == 0
    error_message = "Disabled."
  }
}

run "partition_china" {
  command = plan

  override_data {
    target = data.aws_partition.current
    values = { partition = "aws-cn" }
  }

  override_data {
    target = data.aws_region.current
    values = { region = "cn-north-1" }
  }

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws-cn:kms:cn-north-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  assert {
    condition     = jsonencode(local.role_statements.FindBucket.resources) == jsonencode(["arn:aws-cn:s3:::results"])
    error_message = "Partition."
  }
}

run "key_disabled" {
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

run "key_aws_managed" {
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

run "key_asymmetric" {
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

run "key_usage" {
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

run "key_other_account" {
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
      aws_account_id = "444455556666"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "key_other_region" {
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

run "application_empty" {
  command = plan

  variables {
    application = ""
  }

  expect_failures = [var.application]
}

run "application_bad_character" {
  command = plan

  variables {
    application = "a b"
  }

  expect_failures = [var.application]
}

run "name_empty" {
  command = plan

  variables {
    name = ""
  }

  expect_failures = [var.name]
}

run "name_bad_character" {
  command = plan

  variables {
    name = "a b"
  }

  expect_failures = [var.name]
}

run "environment_unknown" {
  command = plan

  variables {
    environment = "production"
  }

  expect_failures = [var.environment]
}

run "tags_too_many" {
  command = plan

  variables {
    tags = { for i in range(47) : "k${i}" => "v" }
  }

  expect_failures = [var.tags]
}

run "tags_bad_key" {
  command = plan

  variables {
    tags = { "a;b" = "v" }
  }

  expect_failures = [var.tags]
}

run "tags_reserved" {
  command = plan

  variables {
    tags = { "AWS:x" = "v" }
  }

  expect_failures = [var.tags]
}

run "tags_null_value" {
  command = plan

  variables {
    tags = { a = null }
  }

  expect_failures = [var.tags]
}

run "tags_long_value" {
  command = plan

  variables {
    tags = { a = replace(format("%257s", ""), " ", "v") }
  }

  expect_failures = [var.tags]
}

run "tags_most" {
  command = plan

  variables {
    tags = { for i in range(46) : "k${i}" => "v" }
  }

  assert {
    condition     = length(var.tags) == 46
    error_message = "46 tags must work."
  }
}

run "name_too_long" {
  command = plan

  variables {
    name = replace(format("%194s", ""), " ", "n")
  }

  expect_failures = [var.name]
}

run "name_longest" {
  command = plan

  variables {
    name = replace(format("%183s", ""), " ", "n")
  }

  assert {
    condition     = length(aws_synthetics_canary.this["home"].name) == 199
    error_message = "194 characters and the key."
  }
}

run "encryption_unknown" {
  command = plan

  variables {
    kms_key_arn = null
    encryption  = "off"
  }

  expect_failures = [var.encryption]
}

run "kms_key_arn_alias" {
  command = plan

  variables {
    kms_key_arn = "alias/x"
  }

  expect_failures = [var.kms_key_arn]
}

run "kms_key_arn_missing" {
  command = plan

  variables {
    kms_key_arn = null
  }

  expect_failures = [var.kms_key_arn]
}

run "kms_key_arn_not_needed" {
  command = plan

  variables {
    encryption  = "aws_key"
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
  }

  expect_failures = [var.kms_key_arn]
}

run "artifact_bucket_period" {
  command = plan

  variables {
    artifact_bucket = "a.b.c"
  }

  expect_failures = [var.artifact_bucket]
}

run "artifact_bucket_url" {
  command = plan

  variables {
    artifact_bucket = "s3://bucket"
  }

  expect_failures = [var.artifact_bucket]
}

run "canaries_bad_key" {
  command = plan

  variables {
    canaries = { "a-b" = { zip_file = "a.zip" } }
  }

  expect_failures = [var.canaries]
}

run "canaries_null_entry" {
  command = plan

  variables {
    canaries = { home = null }
  }

  expect_failures = [var.canaries]
}

run "canaries_no_script" {
  command = plan

  variables {
    canaries = { home = {} }
  }

  expect_failures = [var.canaries]
}

run "canaries_two_scripts" {
  command = plan

  variables {
    canaries = { home = { zip_file = "a.zip", s3_bucket = "b", s3_key = "k" } }
  }

  expect_failures = [var.canaries]
}

run "canaries_half_s3" {
  command = plan

  variables {
    canaries = { home = { s3_bucket = "b" } }
  }

  expect_failures = [var.canaries]
}

run "canaries_zip_and_bucket" {
  command = plan

  variables {
    canaries = { home = { zip_file = "a.zip", s3_bucket = "b" } }
  }

  expect_failures = [var.canaries]
}

run "canaries_zip_and_version" {
  command = plan

  variables {
    canaries = { home = { zip_file = "a.zip", s3_version = "v" } }
  }

  expect_failures = [var.canaries]
}

run "canaries_not_a_zip" {
  command = plan

  variables {
    canaries = { home = { zip_file = "a.js" } }
  }

  expect_failures = [var.canaries]
}

run "canaries_handler" {
  command = plan

  variables {
    canaries = { home = { zip_file = "a.zip", handler = "index" } }
  }

  expect_failures = [var.canaries]
}

run "canaries_handler_long" {
  command = plan

  variables {
    canaries = { home = { zip_file = "a.zip", handler = "${replace(format("%130s", ""), " ", "a")}.b" } }
  }

  expect_failures = [var.canaries]
}

run "canaries_runtime" {
  command = plan

  variables {
    canaries = { home = { zip_file = "a.zip", runtime = "python" } }
  }

  expect_failures = [var.canaries]
}

run "canaries_schedule_61" {
  command = plan

  variables {
    canaries = { home = { zip_file = "a.zip", schedule = "rate(61 minutes)" } }
  }

  expect_failures = [var.canaries]
}

run "canaries_schedule_5_field_cron" {
  command = plan

  variables {
    canaries = { home = { zip_file = "a.zip", schedule = "cron(0 8 ? * MON)" } }
  }

  expect_failures = [var.canaries]
}

run "canaries_duration_high" {
  command = plan

  variables {
    canaries = { home = { zip_file = "a.zip", duration_in_seconds = 31622401 } }
  }

  expect_failures = [var.canaries]
}

run "canaries_duration_low" {
  command = plan

  variables {
    canaries = { home = { zip_file = "a.zip", duration_in_seconds = -1 } }
  }

  expect_failures = [var.canaries]
}

run "canaries_timeout_low" {
  command = plan

  variables {
    canaries = { home = { zip_file = "a.zip", timeout_in_seconds = 2 } }
  }

  expect_failures = [var.canaries]
}

run "canaries_timeout_high" {
  command = plan

  variables {
    canaries = { home = { zip_file = "a.zip", schedule = "rate(1 hour)", timeout_in_seconds = 841 } }
  }

  expect_failures = [var.canaries]
}

run "canaries_timeout_longer_than_schedule" {
  command = plan

  variables {
    canaries = { home = { zip_file = "a.zip", schedule = "rate(1 minute)", timeout_in_seconds = 61 } }
  }

  expect_failures = [var.canaries]
}

run "canaries_retries" {
  command = plan

  variables {
    canaries = { home = { zip_file = "a.zip", max_retries = 3 } }
  }

  expect_failures = [var.canaries]
}

run "canaries_retries_timeout" {
  command = plan

  variables {
    canaries = { home = { zip_file = "a.zip", schedule = "rate(1 hour)", max_retries = 2, timeout_in_seconds = 600 } }
  }

  expect_failures = [var.canaries]
}

run "canaries_memory_step" {
  command = plan

  variables {
    canaries = { home = { zip_file = "a.zip", memory_in_mb = 1000 } }
  }

  expect_failures = [var.canaries]
}

run "canaries_memory_low" {
  command = plan

  variables {
    canaries = { home = { zip_file = "a.zip", memory_in_mb = 896 } }
  }

  expect_failures = [var.canaries]
}

run "canaries_memory_high" {
  command = plan

  variables {
    canaries = { home = { zip_file = "a.zip", memory_in_mb = 3072 } }
  }

  expect_failures = [var.canaries]
}

run "canaries_storage_low" {
  command = plan

  variables {
    canaries = { home = { zip_file = "a.zip", ephemeral_storage = 1023 } }
  }

  expect_failures = [var.canaries]
}

run "canaries_storage_high" {
  command = plan

  variables {
    canaries = { home = { zip_file = "a.zip", ephemeral_storage = 5121 } }
  }

  expect_failures = [var.canaries]
}

run "canaries_tracing" {
  command = plan

  variables {
    canaries = { home = { zip_file = "a.zip", tracing = true } }
  }

  expect_failures = [var.canaries]
}

run "canaries_tracing_version" {
  command = plan

  variables {
    canaries = { home = { zip_file = "a.zip", tracing = true, runtime = "syn-python-selenium-14.0" } }
  }

  expect_failures = [var.canaries]
}

run "canaries_variable_name" {
  command = plan

  variables {
    canaries = { home = { zip_file = "a.zip", environment_variables = { "1a" = "x" } } }
  }

  expect_failures = [var.canaries]
}

run "canaries_retention_low" {
  command = plan

  variables {
    canaries = { home = { zip_file = "a.zip", success_retention = 0 } }
  }

  expect_failures = [var.canaries]
}

run "canaries_retention_high" {
  command = plan

  variables {
    canaries = { home = { zip_file = "a.zip", failure_retention = 456 } }
  }

  expect_failures = [var.canaries]
}

run "canaries_vpc_empty" {
  command = plan

  variables {
    canaries = { home = { zip_file = "a.zip", vpc = { subnet_ids = [], security_group_ids = ["sg-1"] } } }
  }

  expect_failures = [var.canaries]
}

run "canaries_vpc_group" {
  command = plan

  variables {
    canaries = { home = { zip_file = "a.zip", vpc = { subnet_ids = ["subnet-1"], security_group_ids = ["x"] } } }
  }

  expect_failures = [var.canaries]
}

run "canaries_variables_too_big" {
  command = plan

  variables {
    canaries = { home = { zip_file = "a.zip", environment_variables = { AB = replace(format("%4095s", ""), " ", "x") } } }
  }

  expect_failures = [var.canaries]
}

run "variables_biggest" {
  command = plan

  variables {
    canaries = { home = { zip_file = "a.zip", timeout_in_seconds = 3, memory_in_mb = 960, ephemeral_storage = 1024, environment_variables = { AB = replace(format("%4094s", ""), " ", "x") } } }
  }

  assert {
    condition     = aws_synthetics_canary.this["home"].run_config[0].timeout_in_seconds == 3
    error_message = "The lowest values must work."
  }
}

run "create_group_long_name" {
  command = plan

  variables {
    name                = replace(format("%60s", ""), " ", "n")
    create_canary_group = true
  }

  expect_failures = [var.create_canary_group]
}

run "create_group_eleven" {
  command = plan

  variables {
    canaries            = { for i in range(11) : "c${i}" => { zip_file = "a.zip" } }
    create_canary_group = true
  }

  expect_failures = [var.create_canary_group]
}

run "group_ten" {
  command = plan

  variables {
    canaries            = { for i in range(10) : "c${i}" => { zip_file = "a.zip" } }
    create_canary_group = true
  }

  assert {
    condition     = length(aws_synthetics_group_association.this) == 10
    error_message = "Ten canaries fit in a group."
  }
}

run "group_names_empty" {
  command = plan

  variables {
    canary_group_names = [""]
  }

  expect_failures = [var.canary_group_names]
}

run "group_names_too_many" {
  command = plan

  variables {
    create_canary_group = true
    canary_group_names  = [for i in range(10) : "g${i}"]
  }

  expect_failures = [var.canary_group_names]
}

run "policy_arns_name" {
  command = plan

  variables {
    canary_policy_arns = ["ReadOnlyAccess"]
  }

  expect_failures = [var.canary_policy_arns]
}

run "permissions_boundary_arn_name" {
  command = plan

  variables {
    permissions_boundary_arn = "x"
  }

  expect_failures = [var.permissions_boundary_arn]
}

run "alarms_bad_topic" {
  command = plan

  variables {
    alarms = { sns_topic_arn = "x" }
  }

  expect_failures = [var.alarms]
}

run "alarms_unknown_disabled" {
  command = plan

  variables {
    alarms = { disabled = ["nope"] }
  }

  expect_failures = [var.alarms]
}

run "alarms_unknown_threshold" {
  command = plan

  variables {
    alarms = { thresholds = { nope = 1 } }
  }

  expect_failures = [var.alarms]
}

run "alarms_zero_threshold" {
  command = plan

  variables {
    alarms = { thresholds = { home = 0 } }
  }

  expect_failures = [var.alarms]
}

run "alarms_over_100" {
  command = plan

  variables {
    alarms = { thresholds = { home = 101 } }
  }

  expect_failures = [var.alarms]
}

run "monitor_defaults" {
  command = plan

  variables {
    canaries        = {}
    kms_key_arn     = null
    artifact_bucket = null
    app_monitors = { web = {
      domains = ["shop.example.com"]
    } }
  }

  assert {
    condition     = aws_rum_app_monitor.this["web"].name == "Orders-dev-shop-web" && aws_rum_app_monitor.this["web"].domain_list == tolist(["shop.example.com"]) && aws_rum_app_monitor.this["web"].domain == null
    error_message = "Name and domains."
  }

  assert {
    condition     = aws_rum_app_monitor.this["web"].app_monitor_configuration[0].identity_pool_id == null && aws_rum_app_monitor.this["web"].app_monitor_configuration[0].guest_role_arn == null && aws_rum_app_monitor.this["web"].app_monitor_configuration[0].session_sample_rate == 0.1 && aws_rum_app_monitor.this["web"].app_monitor_configuration[0].telemetries == toset(["errors", "performance", "http"])
    error_message = "No identity pool, 10% of visits."
  }

  assert {
    condition     = aws_rum_app_monitor.this["web"].app_monitor_configuration[0].allow_cookies == false && aws_rum_app_monitor.this["web"].app_monitor_configuration[0].enable_xray == false && aws_rum_app_monitor.this["web"].cw_log_enabled == false && aws_rum_app_monitor.this["web"].custom_events[0].status == "DISABLED"
    error_message = "No cookies, tracing, logs or custom events."
  }

  assert {
    condition     = aws_rum_app_monitor.this["web"].tags == tomap({ Application = "Orders", Environment = "dev", Name = "Orders-dev-shop-web", ManagedBy = "Terraform" })
    error_message = "Governance tags."
  }

  assert {
    condition     = length(aws_rum_metrics_destination.this) == 0 && length(local.alarms) == 0
    error_message = "No destination and no alarm."
  }
}

run "monitor_every_field" {
  command = plan

  variables {
    canaries        = {}
    kms_key_arn     = null
    artifact_bucket = null
    app_monitors = { web = {
      domains             = ["a.example.com", "*.example.com", "localhost", "example.*", "192.0.2.1"]
      identity_pool_id    = "us-east-1:1a2b3c4d-1a2b-4c3d-8e4f-1a2b3c4d5e6f"
      guest_role_arn      = "arn:aws:iam::111122223333:role/guest"
      session_sample_rate = 1
      allow_cookies       = true
      tracing             = true
      excluded_pages      = ["https://a.example.com/admin"]
      favorite_pages      = ["https://a.example.com/"]
      custom_events       = true
      copy_to_logs        = true
      extended_metrics    = true
    } }
    tags   = { Team = "web", Name = "no" }
    alarms = { create = true, sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts", thresholds = { web_js_errors = 50 } }
  }

  assert {
    condition     = length(aws_rum_app_monitor.this["web"].domain_list) == 5 && aws_rum_app_monitor.this["web"].app_monitor_configuration[0].identity_pool_id == "us-east-1:1a2b3c4d-1a2b-4c3d-8e4f-1a2b3c4d5e6f" && aws_rum_app_monitor.this["web"].app_monitor_configuration[0].guest_role_arn == "arn:aws:iam::111122223333:role/guest" && aws_rum_app_monitor.this["web"].app_monitor_configuration[0].session_sample_rate == 1
    error_message = "Identity."
  }

  assert {
    condition     = aws_rum_app_monitor.this["web"].app_monitor_configuration[0].allow_cookies && aws_rum_app_monitor.this["web"].app_monitor_configuration[0].enable_xray && aws_rum_app_monitor.this["web"].app_monitor_configuration[0].excluded_pages == toset(["https://a.example.com/admin"]) && aws_rum_app_monitor.this["web"].app_monitor_configuration[0].favorite_pages == toset(["https://a.example.com/"])
    error_message = "Settings."
  }

  assert {
    condition     = aws_rum_app_monitor.this["web"].cw_log_enabled && aws_rum_app_monitor.this["web"].custom_events[0].status == "ENABLED" && aws_rum_app_monitor.this["web"].tags["Team"] == "web" && aws_rum_app_monitor.this["web"].tags["Name"] == "Orders-dev-shop-web"
    error_message = "Logs, custom events and tags."
  }

  assert {
    condition     = aws_rum_metrics_destination.this["web"].destination == "CloudWatch" && aws_rum_metrics_destination.this["web"].app_monitor_name == "Orders-dev-shop-web"
    error_message = "Destination."
  }

  assert {
    condition     = local.alarms.web_js_errors.threshold == 50 && local.alarms.web_js_errors.metric_name == "JsErrorCount" && local.alarms.web_js_errors.dimensions.application_name == "Orders-dev-shop-web" && local.alarms.web_js_errors.namespace == "AWS/RUM"
    error_message = "Error alarm."
  }

  assert {
    condition     = local.alarms.web_http_5xx.threshold == 10 && local.alarms.web_http_5xx.metric_name == "Http5xxCount" && local.alarms.web_http_5xx.statistic == "Sum" && local.alarms.web_http_5xx.period == 300 && local.alarms.web_http_5xx.comparison_operator == "GreaterThanOrEqualToThreshold" && local.alarms.web_http_5xx.treat_missing_data == "notBreaching"
    error_message = "HTTP alarm."
  }
}

run "monitor_apply_everything" {
  state_key = "monitors"
  command   = apply

  variables {
    canaries        = {}
    kms_key_arn     = null
    artifact_bucket = null
    app_monitors = { web = {
      domains             = ["a.example.com", "*.example.com", "localhost", "example.*", "192.0.2.1"]
      identity_pool_id    = "us-east-1:1a2b3c4d-1a2b-4c3d-8e4f-1a2b3c4d5e6f"
      guest_role_arn      = "arn:aws:iam::111122223333:role/guest"
      session_sample_rate = 1
      allow_cookies       = true
      tracing             = true
      excluded_pages      = ["https://a.example.com/admin"]
      favorite_pages      = ["https://a.example.com/"]
      custom_events       = true
      copy_to_logs        = true
      extended_metrics    = true
    } }
    tags   = { Team = "web", Name = "no" }
    alarms = { create = true, sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts", thresholds = { web_js_errors = 50 } }
  }

  assert {
    condition     = output.app_monitor_ids["web"] == "1a2b3c4d-1a2b-4c3d-8e4f-1a2b3c4d5e6f" && output.app_monitor_names["web"] == "Orders-dev-shop-web" && output.app_monitor_arns["web"] == "arn:aws:rum:us-east-1:111122223333:appmonitor/Orders-dev-shop-web"
    error_message = "ID, name and ARN."
  }

  assert {
    condition     = startswith(output.log_group_names["web"], "/aws/vendedlogs/") && jsonencode(keys(output.alarm_arns)) == jsonencode(["web_http_5xx", "web_js_errors"])
    error_message = "Log group and alarms."
  }
}

run "monitor_apply_off_again" {
  state_key = "monitors"
  command   = apply

  variables {
    canaries        = {}
    kms_key_arn     = null
    artifact_bucket = null
    app_monitors = { web = {
      domains = ["shop.example.com"]
    } }
  }

  assert {
    condition     = length(output.log_group_names) == 0 && length(output.alarm_arns) == 0 && length(aws_rum_metrics_destination.this) == 0 && output.app_monitor_names["web"] == "Orders-dev-shop-web"
    error_message = "The extras go, the app monitor stays."
  }
}

run "monitor_guest_policy" {
  command = plan

  variables {
    canaries        = {}
    kms_key_arn     = null
    artifact_bucket = null
    app_monitors = { web = {
      domains = ["shop.example.com"]
    } }
  }

  assert {
    condition     = length(jsondecode(output.guest_policies["web"]).Statement) == 1 && jsondecode(output.guest_policies["web"]).Statement[0].Effect == "Allow" && jsondecode(output.guest_policies["web"]).Statement[0].Action == "rum:PutRumEvents" && jsondecode(output.guest_policies["web"]).Statement[0].Resource == "arn:aws:rum:us-east-1:111122223333:appmonitor/Orders-dev-shop-web"
    error_message = "Only this app monitor."
  }
}

run "monitor_partition_china" {
  command = plan

  variables {
    canaries        = {}
    kms_key_arn     = null
    artifact_bucket = null
    app_monitors = { web = {
      domains = ["shop.example.com"]
    } }
  }

  override_data {
    target = data.aws_partition.current
    values = { partition = "aws-cn" }
  }

  override_data {
    target = data.aws_region.current
    values = { region = "cn-north-1" }
  }

  assert {
    condition     = jsondecode(output.guest_policies["web"]).Statement[0].Resource == "arn:aws-cn:rum:cn-north-1:111122223333:appmonitor/Orders-dev-shop-web"
    error_message = "Partition."
  }
}

run "monitor_included_pages" {
  command = plan

  variables {
    canaries        = {}
    kms_key_arn     = null
    artifact_bucket = null
    app_monitors = { web = {
      domains        = ["shop.example.com"]
      included_pages = ["http://a.example.com/x"]
    } }
  }

  assert {
    condition     = aws_rum_app_monitor.this["web"].app_monitor_configuration[0].included_pages == toset(["http://a.example.com/x"])
    error_message = "Pages."
  }
}

run "monitor_nulls" {
  command = plan

  variables {
    canaries        = {}
    kms_key_arn     = null
    artifact_bucket = null
    app_monitors = { web = {
      domains             = ["shop.example.com"]
      identity_pool_id    = null
      guest_role_arn      = null
      session_sample_rate = null
      telemetries         = null
      allow_cookies       = null
      tracing             = null
      included_pages      = null
      excluded_pages      = null
      favorite_pages      = null
      custom_events       = null
      copy_to_logs        = null
      extended_metrics    = null
    } }
    tags   = null
    alarms = null
  }

  assert {
    condition     = aws_rum_app_monitor.this["web"].app_monitor_configuration[0].session_sample_rate == 0.1
    error_message = "Null means the default."
  }
}

run "monitor_sample_none" {
  command = plan

  variables {
    canaries        = {}
    kms_key_arn     = null
    artifact_bucket = null
    app_monitors = { web = {
      domains             = ["shop.example.com"]
      session_sample_rate = 0
    } }
  }

  assert {
    condition     = aws_rum_app_monitor.this["web"].app_monitor_configuration[0].session_sample_rate == 0
    error_message = "0 must work."
  }
}

run "monitor_alarm_disabled" {
  command = plan

  variables {
    canaries        = {}
    kms_key_arn     = null
    artifact_bucket = null
    app_monitors = { web = {
      domains = ["shop.example.com"]
    } }
    alarms = { create = true, disabled = ["web_js_errors"] }
  }

  assert {
    condition     = jsonencode(keys(local.alarms)) == jsonencode(["web_http_5xx"])
    error_message = "Disabled."
  }
}

run "monitor_alarm_needs_telemetry" {
  command = plan

  variables {
    canaries        = {}
    kms_key_arn     = null
    artifact_bucket = null
    app_monitors = { web = {
      domains     = ["shop.example.com"]
      telemetries = ["performance"]
    } }
    alarms = { create = true }
  }

  assert {
    condition     = length(local.alarms) == 0
    error_message = "No alarm on data that is not recorded."
  }
}

run "monitor_domains_none" {
  command = plan

  variables {
    canaries        = {}
    kms_key_arn     = null
    artifact_bucket = null
    app_monitors = { web = {
      domains = []
    } }
  }

  expect_failures = [var.app_monitors]
}

run "monitor_domains_six" {
  command = plan

  variables {
    canaries        = {}
    kms_key_arn     = null
    artifact_bucket = null
    app_monitors = { web = {
      domains = [for i in range(6) : "a${i}.example.com"]
    } }
  }

  expect_failures = [var.app_monitors]
}

run "monitor_domains_twice" {
  command = plan

  variables {
    canaries        = {}
    kms_key_arn     = null
    artifact_bucket = null
    app_monitors = { web = {
      domains = ["a.com", "a.com"]
    } }
  }

  expect_failures = [var.app_monitors]
}

run "monitor_domains_url" {
  command = plan

  variables {
    canaries        = {}
    kms_key_arn     = null
    artifact_bucket = null
    app_monitors = { web = {
      domains = ["https://example.com"]
    } }
  }

  expect_failures = [var.app_monitors]
}

run "monitor_domains_port" {
  command = plan

  variables {
    canaries        = {}
    kms_key_arn     = null
    artifact_bucket = null
    app_monitors = { web = {
      domains = ["example.com:8080"]
    } }
  }

  expect_failures = [var.app_monitors]
}

run "monitor_domains_null_entry" {
  command = plan

  variables {
    canaries        = {}
    kms_key_arn     = null
    artifact_bucket = null
    app_monitors = { web = {
      domains = [null]
    } }
  }

  expect_failures = [var.app_monitors]
}

run "monitor_identity_pool_id_bad" {
  command = plan

  variables {
    canaries        = {}
    kms_key_arn     = null
    artifact_bucket = null
    app_monitors = { web = {
      domains          = ["shop.example.com"]
      identity_pool_id = "pool"
    } }
  }

  expect_failures = [var.app_monitors]
}

run "monitor_guest_role_arn_bad" {
  command = plan

  variables {
    canaries        = {}
    kms_key_arn     = null
    artifact_bucket = null
    app_monitors = { web = {
      domains          = ["shop.example.com"]
      identity_pool_id = "us-east-1:1a2b3c4d-1a2b-4c3d-8e4f-1a2b3c4d5e6f"
      guest_role_arn   = "role"
    } }
  }

  expect_failures = [var.app_monitors]
}

run "monitor_guest_role_arn_without_pool" {
  command = plan

  variables {
    canaries        = {}
    kms_key_arn     = null
    artifact_bucket = null
    app_monitors = { web = {
      domains        = ["shop.example.com"]
      guest_role_arn = "arn:aws:iam::111122223333:role/guest"
    } }
  }

  expect_failures = [var.app_monitors]
}

run "monitor_session_sample_rate_percent" {
  command = plan

  variables {
    canaries        = {}
    kms_key_arn     = null
    artifact_bucket = null
    app_monitors = { web = {
      domains             = ["shop.example.com"]
      session_sample_rate = 10
    } }
  }

  expect_failures = [var.app_monitors]
}

run "monitor_session_sample_rate_negative" {
  command = plan

  variables {
    canaries        = {}
    kms_key_arn     = null
    artifact_bucket = null
    app_monitors = { web = {
      domains             = ["shop.example.com"]
      session_sample_rate = -0.1
    } }
  }

  expect_failures = [var.app_monitors]
}

run "monitor_telemetries_unknown" {
  command = plan

  variables {
    canaries        = {}
    kms_key_arn     = null
    artifact_bucket = null
    app_monitors = { web = {
      domains     = ["shop.example.com"]
      telemetries = ["x"]
    } }
  }

  expect_failures = [var.app_monitors]
}

run "monitor_tracing_without_http" {
  command = plan

  variables {
    canaries        = {}
    kms_key_arn     = null
    artifact_bucket = null
    app_monitors = { web = {
      domains     = ["shop.example.com"]
      telemetries = ["errors"]
      tracing     = true
    } }
  }

  expect_failures = [var.app_monitors]
}

run "monitor_included_pages_path" {
  command = plan

  variables {
    canaries        = {}
    kms_key_arn     = null
    artifact_bucket = null
    app_monitors = { web = {
      domains        = ["shop.example.com"]
      included_pages = ["/x"]
    } }
  }

  expect_failures = [var.app_monitors]
}

run "monitor_included_pages_too_many" {
  command = plan

  variables {
    canaries        = {}
    kms_key_arn     = null
    artifact_bucket = null
    app_monitors = { web = {
      domains        = ["shop.example.com"]
      included_pages = [for i in range(51) : "https://a.com/${i}"]
    } }
  }

  expect_failures = [var.app_monitors]
}

run "monitor_excluded_pages_path" {
  command = plan

  variables {
    canaries        = {}
    kms_key_arn     = null
    artifact_bucket = null
    app_monitors = { web = {
      domains        = ["shop.example.com"]
      excluded_pages = ["/x"]
    } }
  }

  expect_failures = [var.app_monitors]
}

run "monitor_excluded_pages_too_many" {
  command = plan

  variables {
    canaries        = {}
    kms_key_arn     = null
    artifact_bucket = null
    app_monitors = { web = {
      domains        = ["shop.example.com"]
      excluded_pages = [for i in range(51) : "https://a.com/${i}"]
    } }
  }

  expect_failures = [var.app_monitors]
}

run "monitor_favorite_pages_path" {
  command = plan

  variables {
    canaries        = {}
    kms_key_arn     = null
    artifact_bucket = null
    app_monitors = { web = {
      domains        = ["shop.example.com"]
      favorite_pages = ["/x"]
    } }
  }

  expect_failures = [var.app_monitors]
}

run "monitor_favorite_pages_too_many" {
  command = plan

  variables {
    canaries        = {}
    kms_key_arn     = null
    artifact_bucket = null
    app_monitors = { web = {
      domains        = ["shop.example.com"]
      favorite_pages = [for i in range(51) : "https://a.com/${i}"]
    } }
  }

  expect_failures = [var.app_monitors]
}

run "monitor_included_pages_long" {
  command = plan

  variables {
    canaries        = {}
    kms_key_arn     = null
    artifact_bucket = null
    app_monitors = { web = {
      domains        = ["shop.example.com"]
      included_pages = ["https://a.com/${replace(format("%1260s", ""), " ", "x")}"]
    } }
  }

  expect_failures = [var.app_monitors]
}

run "monitor_excluded_pages_with_included" {
  command = plan

  variables {
    canaries        = {}
    kms_key_arn     = null
    artifact_bucket = null
    app_monitors = { web = {
      domains        = ["shop.example.com"]
      included_pages = ["https://a.com/a"]
      excluded_pages = ["https://a.com/b"]
    } }
  }

  expect_failures = [var.app_monitors]
}

run "monitor_alarms_bad_topic" {
  command = plan

  variables {
    canaries        = {}
    kms_key_arn     = null
    artifact_bucket = null
    app_monitors = { web = {
      domains = ["shop.example.com"]
    } }
    alarms = { sns_topic_arn = "x" }
  }

  expect_failures = [var.alarms]
}

run "monitor_alarms_unknown_disabled" {
  command = plan

  variables {
    canaries        = {}
    kms_key_arn     = null
    artifact_bucket = null
    app_monitors = { web = {
      domains = ["shop.example.com"]
    } }
    alarms = { disabled = ["nope"] }
  }

  expect_failures = [var.alarms]
}

run "monitor_alarms_unknown_threshold" {
  command = plan

  variables {
    canaries        = {}
    kms_key_arn     = null
    artifact_bucket = null
    app_monitors = { web = {
      domains = ["shop.example.com"]
    } }
    alarms = { thresholds = { nope = 1 } }
  }

  expect_failures = [var.alarms]
}

run "monitor_alarms_zero_threshold" {
  command = plan

  variables {
    canaries        = {}
    kms_key_arn     = null
    artifact_bucket = null
    app_monitors = { web = {
      domains = ["shop.example.com"]
    } }
    alarms = { thresholds = { web_js_errors = 0 } }
  }

  expect_failures = [var.alarms]
}

run "nothing" {
  command = plan

  variables {
    canaries        = {}
    kms_key_arn     = null
    artifact_bucket = null
    alarms          = { create = true }
  }

  assert {
    condition     = length(aws_synthetics_canary.this) + length(aws_rum_app_monitor.this) + length(module.canary_role) + length(data.aws_kms_key.this) + length(aws_synthetics_group.this) + length(local.alarms) == 0
    error_message = "Both parts are off by default."
  }

  assert {
    condition     = output.canary_role_arn == null && output.kms_key_arn == null && length(output.app_monitor_names) == 0 && length(output.guest_policies) == 0
    error_message = "Outputs must be empty."
  }
}

run "only_app_monitors" {
  command = plan

  variables {
    canaries            = {}
    kms_key_arn         = null
    artifact_bucket     = null
    create_canary_group = true
    app_monitors = {
      web  = { domains = ["shop.example.com"] }
      docs = { domains = ["docs.example.com"], telemetries = ["errors"], extended_metrics = true }
    }
    alarms = { create = true, disabled = ["web_http_5xx"], thresholds = { docs_js_errors = 500 } }
  }

  assert {
    condition     = length(aws_rum_app_monitor.this) == 2 && aws_rum_app_monitor.this["docs"].name == "Orders-dev-shop-docs" && aws_rum_app_monitor.this["docs"].tags["Name"] == "Orders-dev-shop-docs" && jsonencode(keys(aws_rum_metrics_destination.this)) == jsonencode(["docs"])
    error_message = "App monitors need no key, bucket or canary."
  }

  assert {
    condition     = length(module.canary_role) + length(aws_synthetics_group.this) + length(data.aws_kms_key.this) == 0
    error_message = "Nothing of the canary part."
  }

  assert {
    condition     = jsonencode(keys(local.alarms)) == jsonencode(["docs_js_errors", "web_js_errors"]) && local.alarms.docs_js_errors.threshold == 500 && local.alarms.web_js_errors.threshold == 10
    error_message = "Alarms by site."
  }
}

run "key_without_canaries" {
  command = plan

  variables {
    canaries = {}
  }

  assert {
    condition     = length(data.aws_kms_key.this) == 0 && output.kms_key_arn == null
    error_message = "A key and a bucket may stay when the canaries go."
  }
}

run "both_parts" {
  command   = apply
  state_key = "both"

  variables {
    app_monitors = { home = { domains = ["shop.example.com"] } }
    alarms       = { create = true, thresholds = { home_failing = 95, home_js_errors = 200 } }
  }

  assert {
    condition     = jsonencode(keys(output.alarm_arns)) == jsonencode(["home_failing", "home_http_5xx", "home_js_errors"]) && local.alarms.home_failing.threshold == 95 && local.alarms.home_js_errors.threshold == 200
    error_message = "The same key in both parts must not clash."
  }
}

run "artifact_bucket_missing" {
  command = plan

  variables {
    artifact_bucket = null
  }

  expect_failures = [var.artifact_bucket]
}

run "monitor_bad_key" {
  command = plan

  variables {
    app_monitors = { "a-b" = { domains = ["a.com"] } }
  }

  expect_failures = [var.app_monitors]
}

run "monitor_null_entry" {
  command = plan

  variables {
    app_monitors = { web = null }
  }

  expect_failures = [var.app_monitors]
}

run "alarm_canary_above_100" {
  command = plan

  variables {
    alarms = { thresholds = { home_failing = 101 } }
  }

  expect_failures = [var.alarms]
}

run "alarm_canary_duration" {
  command = plan

  variables {
    alarms = { create = true, thresholds = { home_duration = 20000 } }
  }

  assert {
    condition     = local.alarms["home_duration"].metric_name == "Duration" && local.alarms["home_duration"].namespace == "CloudWatchSynthetics" && local.alarms["home_duration"].dimensions.CanaryName == "orders-dev-shop-home" && local.alarms["home_duration"].statistic == "Average" && local.alarms["home_duration"].threshold == 20000 && local.alarms["home_duration"].comparison_operator == "GreaterThanOrEqualToThreshold" && local.alarms["home_duration"].treat_missing_data == "notBreaching"
    error_message = "A slow canary must alarm."
  }
}

run "alarm_canary_duration_disabled" {
  command = plan

  variables {
    alarms = { create = true, disabled = ["home_duration"], thresholds = { home_duration = 20000 } }
  }

  assert {
    condition     = jsonencode(keys(local.alarms)) == jsonencode(["home_failing"])
    error_message = "disabled must win, also over a threshold."
  }
}

run "monitor_alarm_page_speed" {
  command = plan

  variables {
    canaries        = {}
    kms_key_arn     = null
    artifact_bucket = null
    app_monitors    = { web = { domains = ["shop.example.com"] }, errors_only = { domains = ["docs.example.com"], telemetries = ["errors"] } }
    alarms          = { create = true, thresholds = { web_page_speed = 2500, errors_only_page_speed = 2500 } }
  }

  assert {
    condition     = local.alarms["web_page_speed"].metric_name == "WebVitalsLargestContentfulPaint" && local.alarms["web_page_speed"].namespace == "AWS/RUM" && local.alarms["web_page_speed"].extended_statistic == "p75" && local.alarms["web_page_speed"].threshold == 2500 && local.alarms["web_page_speed"].period == 900 && !contains(keys(local.alarms), "errors_only_page_speed")
    error_message = "Only a monitor that records speed may have this alarm."
  }
}

run "canary_log_group_name" {
  command = apply

  assert {
    condition     = output.canary_log_group_names["home"] == "/aws/lambda/cwsyn-orders-dev-shop-h-1a2b3c4d"
    error_message = "The log group of the canary comes from its Lambda function."
  }
}

run "canary_own_role" {
  command = plan

  variables {
    canary_role = { arn = "arn:aws:iam::111122223333:role/own" }
  }

  assert {
    condition     = length(module.canary_role) == 0 && aws_synthetics_canary.this["home"].execution_role_arn == "arn:aws:iam::111122223333:role/own" && output.canary_role_arn == "arn:aws:iam::111122223333:role/own"
    error_message = "The canaries must use the role of the caller, and the module must create none."
  }
}

run "canary_own_role_with_policies" {
  command = plan

  variables {
    canary_role        = { arn = "arn:aws:iam::111122223333:role/own" }
    canary_policy_arns = ["arn:aws:iam::111122223333:policy/extra"]
  }

  expect_failures = [var.canary_role]
}
