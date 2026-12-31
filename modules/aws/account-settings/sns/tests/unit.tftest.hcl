variables {
  application = "shop"
  environment = "dev"
  name        = "sms"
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
    defaults = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/mocked" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:mocked" }
  }
}

run "defaults" {
  command = apply

  assert {
    condition     = aws_sns_sms_preferences.this.monthly_spend_limit == 1 && aws_sns_sms_preferences.this.default_sms_type == "Promotional" && aws_sns_sms_preferences.this.default_sender_id == null && aws_sns_sms_preferences.this.usage_report_s3_bucket == null
    error_message = "By default at most 1 US dollar a month, the cheap type, and no sender name or report."
  }

  assert {
    condition     = aws_sns_sms_preferences.this.delivery_status_iam_role_arn == null && aws_sns_sms_preferences.this.delivery_status_success_sampling_rate == null && length(module.delivery_log_role) == 0 && length(module.delivery_log_groups) == 0 && length(data.aws_kms_key.this) == 0 && length(output.alarm_arns) == 0
    error_message = "No logs, role, key or alarms by default."
  }
}

run "nulls" {
  command = plan

  variables {
    tags                     = null
    monthly_spend_limit      = null
    default_sms_type         = null
    default_sender_id        = null
    usage_report_bucket_name = null
    encryption               = null
    kms_key_arn              = null
    delivery_logs            = null
    alarms                   = null
  }

  assert {
    condition     = aws_sns_sms_preferences.this.monthly_spend_limit == 1 && aws_sns_sms_preferences.this.default_sms_type == "Promotional" && length(module.delivery_log_groups) == 0
    error_message = "null must be the same as not set."
  }
}

run "null_fields" {
  command = plan

  variables {
    delivery_logs = { create = null, success_sample_rate = null, retention_in_days = null, role = null, managed_policy_arns = null, permissions_boundary_arn = null }
    alarms        = { create = null, sns_topic_arn = null, disabled = null, thresholds = null }
  }

  assert {
    condition     = length(module.delivery_log_groups) == 0 && length(local.alarms) == 0
    error_message = "null in a field must be the same as not set."
  }
}

run "settings" {
  command = apply

  variables {
    monthly_spend_limit      = 500
    default_sms_type         = "Transactional"
    default_sender_id        = "MyShop12345"
    usage_report_bucket_name = "platform-sms-reports"
    kms_key_arn              = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
  }

  assert {
    condition     = aws_sns_sms_preferences.this.monthly_spend_limit == 500 && aws_sns_sms_preferences.this.default_sms_type == "Transactional" && aws_sns_sms_preferences.this.default_sender_id == "MyShop12345" && aws_sns_sms_preferences.this.usage_report_s3_bucket == "platform-sms-reports"
    error_message = "Each setting must reach AWS, and a key without logs is accepted."
  }
}

run "delivery_logs" {
  command   = apply
  state_key = "delivery-logs"

  variables {
    kms_key_arn   = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    delivery_logs = { create = true }
  }

  assert {
    condition     = aws_sns_sms_preferences.this.delivery_status_iam_role_arn == "arn:aws:iam::111122223333:role/mocked" && aws_sns_sms_preferences.this.delivery_status_success_sampling_rate == "0" && length(data.aws_kms_key.this) == 1
    error_message = "The created role must reach AWS, only failures are logged, and the key is checked."
  }

  assert {
    condition     = module.delivery_log_groups["success"].name == "sns/us-east-1/111122223333/DirectPublishToPhoneNumber" && module.delivery_log_groups["failure"].name == "sns/us-east-1/111122223333/DirectPublishToPhoneNumber/Failure" && module.delivery_log_groups["success"].kms_key_arn == "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    error_message = "The module must create the two log groups of SNS, with your key."
  }

  assert {
    condition     = local.delivery_log_statements == { WriteLogs = { actions = ["logs:CreateLogGroup", "logs:CreateLogStream", "logs:PutLogEvents"], resources = ["arn:aws:logs:us-east-1:111122223333:log-group:sns/us-east-1/111122223333/*"] } }
    error_message = "The role may write only to the log groups of SNS in this account and Region."
  }
}

run "delivery_logs_on_with_another_rate" {
  command   = apply
  state_key = "delivery-logs"

  variables {
    kms_key_arn       = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    delivery_logs     = { create = true, success_sample_rate = 5 }
    default_sender_id = "MyShop"
  }

  assert {
    condition     = terraform_data.optional_settings.output == { sender_id = true, usage_report = false, delivery_logs = true } && aws_sns_sms_preferences.this.delivery_status_success_sampling_rate == "5"
    error_message = "The trigger must follow what is on, and not the values."
  }
}

run "delivery_logs_off_again" {
  command   = apply
  state_key = "delivery-logs"

  assert {
    condition     = terraform_data.optional_settings.output == { sender_id = false, usage_report = false, delivery_logs = false }
    error_message = "Off must change the trigger that replaces the settings, because the provider does not send an empty value in an update."
  }

  assert {
    condition     = length(module.delivery_log_role) == 0 && length(module.delivery_log_groups) == 0 && aws_sns_sms_preferences.this.delivery_status_iam_role_arn == null && aws_sns_sms_preferences.this.monthly_spend_limit == 1
    error_message = "Off must remove the logs and the role, and keep the other settings."
  }
}

run "own_role_and_aws_key" {
  command = plan

  variables {
    encryption    = "aws_key"
    delivery_logs = { create = true, success_sample_rate = 100, retention_in_days = 0, role = { arn = "arn:aws:iam::111122223333:role/own" } }
  }

  assert {
    condition     = aws_sns_sms_preferences.this.delivery_status_iam_role_arn == "arn:aws:iam::111122223333:role/own" && aws_sns_sms_preferences.this.delivery_status_success_sampling_rate == "100" && length(module.delivery_log_role) == 0 && length(module.delivery_log_groups) == 2 && length(data.aws_kms_key.this) == 0
    error_message = "With an own role none is created, and aws_key needs no key of yours."
  }
}

run "alarms" {
  command   = apply
  state_key = "alarms"

  variables {
    monthly_spend_limit = 50
    alarms              = { create = true, sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:operations" }
  }

  assert {
    condition     = toset(keys(output.alarm_arns)) == toset(["spend"]) && local.alarms["spend"].threshold == 40 && local.alarms["spend"].metric_name == "SMSMonthToDateSpentUSD" && local.alarms["spend"].statistic == "Maximum" && local.alarms["spend"].comparison_operator == "GreaterThanOrEqualToThreshold"
    error_message = "The spend alarm must come at 80 percent of the limit, and success_rate only with a threshold."
  }

  assert {
    condition     = module.alarms.alarm_names["spend"] == "shop-dev-sms-sns-sms-spend"
    error_message = "The name must differ from the alarms of a topic with the same name."
  }
}

run "alarms_off_again" {
  command   = apply
  state_key = "alarms"

  assert {
    condition     = length(output.alarm_arns) == 0
    error_message = "Off must remove the alarms."
  }
}

run "alarms_changed" {
  command = plan

  variables {
    alarms = { create = true, disabled = ["spend"], thresholds = { spend = 5, success_rate = 1 } }
  }

  assert {
    condition     = toset(keys(local.alarms)) == toset(["success_rate"]) && local.alarms["success_rate"].threshold == 1 && local.alarms["success_rate"].metric_queries["all"].expression == "SELECT AVG(SMSSuccessRate) FROM \"AWS/SNS\"" && local.alarms["success_rate"].metric_name == null && local.alarms["success_rate"].comparison_operator == "LessThanThreshold"
    error_message = "disabled must win over thresholds, and success_rate fires below its threshold."
  }
}

run "china" {
  command = plan

  variables {
    encryption    = "aws_key"
    delivery_logs = { create = true }
  }

  override_data {
    target = data.aws_partition.current
    values = { partition = "aws-cn" }
  }

  assert {
    condition     = startswith(local.delivery_log_statements.WriteLogs.resources[0], "arn:aws-cn:logs:")
    error_message = "The ARNs must use the partition of the account."
  }
}

run "refuses_application_with_space" {
  command = plan

  variables {
    application = "my shop"
  }

  expect_failures = [var.application]
}

run "refuses_environment_unknown" {
  command = plan

  variables {
    environment = "production"
  }

  expect_failures = [var.environment]
}

run "refuses_name_with_space" {
  command = plan

  variables {
    name = "my sms"
  }

  expect_failures = [var.name]
}

run "refuses_name_too_long" {
  command = plan

  variables {
    name = "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"
  }

  expect_failures = [var.name]
}

run "refuses_too_many_tags" {
  command = plan

  variables {
    tags = { for number in range(47) : "tag-${number}" => "x" }
  }

  expect_failures = [var.tags]
}

run "refuses_tag_key_wrong" {
  command = plan

  variables {
    tags = { "a;b" = "x" }
  }

  expect_failures = [var.tags]
}

run "refuses_tag_key_of_aws" {
  command = plan

  variables {
    tags = { "AWS:x" = "x" }
  }

  expect_failures = [var.tags]
}

run "refuses_limit_zero" {
  command = plan

  variables {
    monthly_spend_limit = 0
  }

  expect_failures = [var.monthly_spend_limit]
}

run "refuses_limit_with_fraction" {
  command = plan

  variables {
    monthly_spend_limit = 1.5
  }

  expect_failures = [var.monthly_spend_limit]
}

run "refuses_type_unknown" {
  command = plan

  variables {
    default_sms_type = "Marketing"
  }

  expect_failures = [var.default_sms_type]
}

run "refuses_sender_too_long" {
  command = plan

  variables {
    default_sender_id = "MyShop123456"
  }

  expect_failures = [var.default_sender_id]
}

run "refuses_sender_only_digits" {
  command = plan

  variables {
    default_sender_id = "12345"
  }

  expect_failures = [var.default_sender_id]
}

run "refuses_sender_with_space" {
  command = plan

  variables {
    default_sender_id = "My Shop"
  }

  expect_failures = [var.default_sender_id]
}

run "refuses_bucket_arn" {
  command = plan

  variables {
    usage_report_bucket_name = "arn:aws:s3:::reports"
  }

  expect_failures = [var.usage_report_bucket_name]
}

run "refuses_encryption_off" {
  command = plan

  variables {
    encryption = "off"
  }

  expect_failures = [var.encryption]
}

run "refuses_key_alias" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:alias/shop"
  }

  expect_failures = [var.kms_key_arn]
}

run "refuses_logs_without_key" {
  command = plan

  variables {
    delivery_logs = { create = true }
  }

  expect_failures = [var.kms_key_arn]
}

run "refuses_key_with_aws_key" {
  command = plan

  variables {
    encryption  = "aws_key"
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
  }

  expect_failures = [var.kms_key_arn]
}

run "refuses_sample_rate_over_100" {
  command = plan

  variables {
    kms_key_arn   = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    delivery_logs = { create = true, success_sample_rate = 101 }
  }

  expect_failures = [var.delivery_logs]
}

run "refuses_retention_unknown" {
  command = plan

  variables {
    kms_key_arn   = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    delivery_logs = { create = true, retention_in_days = 4 }
  }

  expect_failures = [var.delivery_logs]
}

run "refuses_role_wrong_arn" {
  command = plan

  variables {
    delivery_logs = { role = { arn = "own" } }
  }

  expect_failures = [var.delivery_logs]
}

run "refuses_own_role_with_policies" {
  command = plan

  variables {
    delivery_logs = { role = { arn = "arn:aws:iam::111122223333:role/own" }, managed_policy_arns = ["arn:aws:iam::aws:policy/ReadOnlyAccess"] }
  }

  expect_failures = [var.delivery_logs]
}

run "refuses_own_role_with_boundary" {
  command = plan

  variables {
    delivery_logs = { role = { arn = "arn:aws:iam::111122223333:role/own" }, permissions_boundary_arn = "arn:aws:iam::111122223333:policy/boundary" }
  }

  expect_failures = [var.delivery_logs]
}

run "refuses_policy_wrong" {
  command = plan

  variables {
    delivery_logs = { managed_policy_arns = ["ReadOnlyAccess"] }
  }

  expect_failures = [var.delivery_logs]
}

run "refuses_boundary_wrong" {
  command = plan

  variables {
    delivery_logs = { permissions_boundary_arn = "boundary" }
  }

  expect_failures = [var.delivery_logs]
}

run "refuses_alarm_topic_wrong" {
  command = plan

  variables {
    alarms = { sns_topic_arn = "operations" }
  }

  expect_failures = [var.alarms]
}

run "refuses_alarm_unknown" {
  command = plan

  variables {
    alarms = { disabled = ["cpu"] }
  }

  expect_failures = [var.alarms]
}

run "refuses_threshold_unknown" {
  command = plan

  variables {
    alarms = { thresholds = { cpu = 1 } }
  }

  expect_failures = [var.alarms]
}

run "refuses_threshold_zero" {
  command = plan

  variables {
    alarms = { thresholds = { spend = 0 } }
  }

  expect_failures = [var.alarms]
}

run "refuses_success_rate_over_one" {
  command = plan

  variables {
    alarms = { thresholds = { success_rate = 90 } }
  }

  expect_failures = [var.alarms]
}

run "refuses_disabled_key" {
  command = plan

  variables {
    kms_key_arn   = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    delivery_logs = { create = true }
  }

  override_data {
    target = data.aws_kms_key.this
    values = { enabled = false, key_state = "Disabled", key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_usage = "ENCRYPT_DECRYPT", aws_account_id = "111122223333" }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "refuses_key_of_aws" {
  command = plan

  variables {
    kms_key_arn   = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    delivery_logs = { create = true }
  }

  override_data {
    target = data.aws_kms_key.this
    values = { enabled = true, key_state = "Enabled", key_manager = "AWS", key_spec = "SYMMETRIC_DEFAULT", key_usage = "ENCRYPT_DECRYPT", aws_account_id = "111122223333" }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "refuses_asymmetric_key" {
  command = plan

  variables {
    kms_key_arn   = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    delivery_logs = { create = true }
  }

  override_data {
    target = data.aws_kms_key.this
    values = { enabled = true, key_state = "Enabled", key_manager = "CUSTOMER", key_spec = "RSA_2048", key_usage = "ENCRYPT_DECRYPT", aws_account_id = "111122223333" }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "refuses_signing_key" {
  command = plan

  variables {
    kms_key_arn   = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    delivery_logs = { create = true }
  }

  override_data {
    target = data.aws_kms_key.this
    values = { enabled = true, key_state = "Enabled", key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_usage = "SIGN_VERIFY", aws_account_id = "111122223333" }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "refuses_key_of_other_account" {
  command = plan

  variables {
    kms_key_arn   = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    delivery_logs = { create = true }
  }

  override_data {
    target = data.aws_kms_key.this
    values = { enabled = true, key_state = "Enabled", key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_usage = "ENCRYPT_DECRYPT", aws_account_id = "444455556666" }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "refuses_key_of_other_region" {
  command = plan

  variables {
    delivery_logs = { create = true }
    kms_key_arn   = "arn:aws:kms:eu-west-1:111122223333:key/11111111-1111-4111-8111-111111111111"
  }

  expect_failures = [data.aws_kms_key.this]
}

run "region_first" {
  command   = apply
  state_key = "region"
}

run "region_moved" {
  command   = plan
  state_key = "region"

  override_data {
    target = data.aws_region.current
    values = { region = "eu-west-3" }
  }

  expect_failures = [terraform_data.location]
}

run "region_back" {
  command   = plan
  state_key = "region"
}
