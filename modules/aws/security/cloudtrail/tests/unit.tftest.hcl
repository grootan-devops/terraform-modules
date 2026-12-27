variables {
  application = "shop"
  environment = "dev"
  name        = "main"
  bucket_name = "files"
  kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
}

mock_provider "aws" {
  mock_data "aws_partition" {
    defaults = { partition = "aws", dns_suffix = "amazonaws.com" }
  }

  mock_data "aws_region" {
    defaults = { region = "eu-west-1" }
  }

  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_kms_key" {
    defaults = { arn = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e", key_state = "Enabled", enabled = true, key_usage = "ENCRYPT_DECRYPT", key_spec = "SYMMETRIC_DEFAULT", key_manager = "CUSTOMER", aws_account_id = "111122223333" }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/mocked" }
  }

  mock_resource "aws_cloudwatch_event_rule" {
    defaults = { arn = "arn:aws:events:eu-west-1:111122223333:rule/mocked" }
  }

  mock_resource "aws_cloudtrail" {
    defaults = { arn = "arn:aws:cloudtrail:eu-west-1:111122223333:trail/mocked", home_region = "eu-west-1" }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = { arn = "arn:aws:logs:eu-west-1:111122223333:log-group:mocked" }
  }
}

run "defaults" {
  command   = apply
  state_key = "all"

  assert {
    condition     = aws_cloudtrail.this.is_multi_region_trail && aws_cloudtrail.this.enable_log_file_validation && aws_cloudtrail.this.enable_logging && !aws_cloudtrail.this.is_organization_trail && aws_cloudtrail.this.kms_key_id == "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
    error_message = "Every Region, encrypted, and nobody can change a file without a trace."
  }

  assert {
    condition     = length(aws_cloudtrail.this.advanced_event_selector) == 1 && length({ for field in one([for selector in aws_cloudtrail.this.advanced_event_selector : selector if selector.name == "Management events"]).field_selector : field.field => field }) == 1
    error_message = "Every management event, and nothing paid."
  }

  assert {
    condition     = length(module.logs) + length(module.role) + length(aws_cloudtrail.this.insight_selector) + length(aws_cloudtrail_organization_delegated_admin_account.this) + length(aws_cloudwatch_event_rule.alert) == 0 && output.log_group_name == null && output.role_arn == null
    error_message = "Everything else is off."
  }
}

run "every_feature" {
  command   = apply
  state_key = "all"

  variables {
    bucket_prefix     = "trails"
    organization      = true
    management_events = { record = "write", exclude = ["kms", "rds_data"] }
    data_events = {
      files = { type = "AWS::S3::Object", arns = ["arn:aws:s3:::a/"], except_arns = ["arn:aws:s3:::a/tmp/"], event_names = ["GetObject"], only = "read" }
      calls = { type = "AWS::Lambda::Function" }
    }
    network_events             = { s3 = { service = "s3.amazonaws.com", event_names = ["PutObject"] } }
    insights                   = ["call_rate", "error_rate"]
    logs                       = { create = true, retention_in_days = 30 }
    files_topic_arn            = "arn:aws:sns:eu-west-1:111122223333:alerts"
    record_own_deliveries      = false
    delegated_admin_account_id = "444455556666"
    alerts                     = { ops = { sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:alerts" }, all = { sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:alerts", events = ["login_without_mfa", "access_key_created", "key_deletion"], enabled = false } }
  }

  assert {
    condition     = { for field in one([for selector in aws_cloudtrail.this.advanced_event_selector : selector if selector.name == "Management events"]).field_selector : field.field => field }["readOnly"].equals == tolist(["false"]) && { for field in one([for selector in aws_cloudtrail.this.advanced_event_selector : selector if selector.name == "Management events"]).field_selector : field.field => field }["eventSource"].not_equals == tolist(["kms.amazonaws.com", "rdsdata.amazonaws.com"])
    error_message = "Only changes, without the noisy services."
  }

  assert {
    condition     = { for field in one([for selector in aws_cloudtrail.this.advanced_event_selector : selector if selector.name == "files"]).field_selector : field.field => field }["resources.ARN"].starts_with == tolist(["arn:aws:s3:::a/"]) && { for field in one([for selector in aws_cloudtrail.this.advanced_event_selector : selector if selector.name == "files"]).field_selector : field.field => field }["resources.ARN"].not_starts_with == tolist(["arn:aws:s3:::a/tmp/"]) && { for field in one([for selector in aws_cloudtrail.this.advanced_event_selector : selector if selector.name == "files"]).field_selector : field.field => field }["readOnly"].equals == tolist(["true"]) && length({ for field in one([for selector in aws_cloudtrail.this.advanced_event_selector : selector if selector.name == "calls"]).field_selector : field.field => field }) == 2 && { for field in one([for selector in aws_cloudtrail.this.advanced_event_selector : selector if selector.name == "s3"]).field_selector : field.field => field }["eventCategory"].equals == tolist(["NetworkActivity"])
    error_message = "Data and network events must reach AWS."
  }

  assert {
    condition     = aws_cloudtrail.this.is_organization_trail && aws_cloudtrail.this.cloud_watch_logs_group_arn == "${module.logs[0].arn}:*" && aws_cloudtrail.this.cloud_watch_logs_role_arn == "arn:aws:iam::111122223333:role/mocked" && length(aws_cloudtrail.this.insight_selector) == 2 && !aws_cloudtrail.this.recursive_logging
    error_message = "The organization, the copy in CloudWatch Logs and insights."
  }

  assert {
    condition     = aws_cloudwatch_event_rule.alert["all"].state == "DISABLED" && length(jsondecode(aws_cloudwatch_event_rule.alert["ops"].event_pattern)["$or"]) == 2
    error_message = "Two alerts, one paused."
  }
}

run "arn_endings" {
  command = plan

  variables {
    data_events = {
      tables = { type = "AWS::S3::Object", arn_endings = [".csv", ".parquet"], except_arn_endings = ["_test.csv"] }
      both   = { type = "AWS::S3::Object", arns = ["arn:aws:s3:::a/"], except_arn_endings = [".tmp"] }
    }
  }

  assert {
    condition     = jsonencode({ for selector in aws_cloudtrail.this.advanced_event_selector : selector.name => one([for field in selector.field_selector : [field.starts_with, field.not_starts_with, field.ends_with, field.not_ends_with] if field.field == "resources.ARN"]) if selector.name != "Management events" }) == jsonencode({ tables = [null, null, [".csv", ".parquet"], ["_test.csv"]], both = [["arn:aws:s3:::a/"], null, null, [".tmp"]] })
    error_message = "Each list must reach its own comparison, and an empty list is left out."
  }
}

run "one_region_own_role" {
  command   = apply
  state_key = "role"

  variables {
    all_regions = false
    encryption  = "aws_key"
    kms_key_arn = null
    role        = { arn = "arn:aws:iam::111122223333:role/trail" }
    logs        = { create = true }
  }

  assert {
    condition     = !aws_cloudtrail.this.is_multi_region_trail && !aws_cloudtrail.this.include_global_service_events && length(module.role) == 0 && output.role_arn == "arn:aws:iam::111122223333:role/trail"
    error_message = "Your role, and one Region."
  }
}

run "application_fails" {
  command = plan

  variables {
    application = "a b"
  }

  expect_failures = [var.application]
}

run "environment_fails" {
  command = plan

  variables {
    environment = "production"
  }

  expect_failures = [var.environment]
}

run "name_characters_fails" {
  command = plan

  variables {
    name = "a b"
  }

  expect_failures = [var.name]
}

run "name_length_fails" {
  command = plan

  variables {
    name = join("", [for index in range(100) : "a"])
  }

  expect_failures = [var.name]
}

run "tags_count_fails" {
  command = plan

  variables {
    tags = { for index in range(47) : "k${index}" => "v" }
  }

  expect_failures = [var.tags]
}

run "tags_aws_fails" {
  command = plan

  variables {
    tags = { "aws:x" = "v" }
  }

  expect_failures = [var.tags]
}

run "encryption_fails" {
  command = plan

  variables {
    encryption = "none"
  }

  expect_failures = [var.encryption]
}

run "kms_key_arn_fails" {
  command = plan

  variables {
    kms_key_arn = "alias/x"
  }

  expect_failures = [var.kms_key_arn]
}

run "kms_key_missing_fails" {
  command = plan

  variables {
    kms_key_arn = null
  }

  expect_failures = [var.kms_key_arn]
}

run "role_fails" {
  command = plan

  variables {
    role = { arn = "x" }
  }

  expect_failures = [var.role]
}

run "role_and_boundary_fails" {
  command = plan

  variables {
    role                     = { arn = "arn:aws:iam::111122223333:role/a" }
    permissions_boundary_arn = "arn:aws:iam::111122223333:policy/a"
  }

  expect_failures = [var.role]
}

run "managed_policy_arns_fails" {
  command = plan

  variables {
    managed_policy_arns = ["x"]
  }

  expect_failures = [var.managed_policy_arns]
}

run "permissions_boundary_arn_fails" {
  command = plan

  variables {
    permissions_boundary_arn = "x"
  }

  expect_failures = [var.permissions_boundary_arn]
}

run "alerts_key_fails" {
  command = plan

  variables {
    alerts = { X = { sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:alerts" } }
  }

  expect_failures = [var.alerts]
}

run "alerts_topic_fails" {
  command = plan

  variables {
    alerts = { a = { sns_topic_arn = "x" } }
  }

  expect_failures = [var.alerts]
}

run "alerts_event_fails" {
  command = plan

  variables {
    alerts = { a = { sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:alerts", events = ["x"] } }
  }

  expect_failures = [var.alerts]
}

run "bucket_name_fails" {
  command = plan

  variables {
    bucket_name = "A"
  }

  expect_failures = [var.bucket_name]
}

run "bucket_prefix_fails" {
  command = plan

  variables {
    bucket_prefix = "a/"
  }

  expect_failures = [var.bucket_prefix]
}

run "data_events_ending_fails" {
  command = plan

  variables {
    data_events = { a = { type = "AWS::S3::Object", arn_endings = [""] } }
  }

  expect_failures = [var.data_events]
}

run "organization_fails" {
  command = plan

  variables {
    organization = true
    all_regions  = false
  }

  expect_failures = [var.organization]
}

run "management_events_fails" {
  command = plan

  variables {
    management_events = { record = "some" }
  }

  expect_failures = [var.management_events]
}

run "records_nothing_fails" {
  command = plan

  variables {
    management_events = { record = "none" }
  }

  expect_failures = [var.management_events]
}

run "data_events_type_fails" {
  command = plan

  variables {
    data_events = { a = { type = "s3" } }
  }

  expect_failures = [var.data_events]
}

run "data_events_arn_fails" {
  command = plan

  variables {
    data_events = { a = { type = "AWS::S3::Object", arns = ["a"] } }
  }

  expect_failures = [var.data_events]
}

run "network_events_fails" {
  command = plan

  variables {
    network_events = { a = { service = "s3" } }
  }

  expect_failures = [var.network_events]
}

run "insights_fails" {
  command = plan

  variables {
    insights = ["x"]
  }

  expect_failures = [var.insights]
}

run "insights_without_events_fails" {
  command = plan

  variables {
    management_events = { record = "read" }
    insights          = ["call_rate"]
  }

  expect_failures = [var.insights]
}

run "logs_fails" {
  command = plan

  variables {
    logs = { retention_in_days = 2 }
  }

  expect_failures = [var.logs]
}

run "files_topic_arn_fails" {
  command = plan

  variables {
    files_topic_arn = "x"
  }

  expect_failures = [var.files_topic_arn]
}

run "delegated_admin_account_id_fails" {
  command = plan

  variables {
    delegated_admin_account_id = "1"
  }

  expect_failures = [var.delegated_admin_account_id]
}

run "alert_with_one_event" {
  command = plan

  variables {
    alerts = { one = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts", events = ["root_used"] } }
  }

  assert {
    condition     = !can(jsondecode(aws_cloudwatch_event_rule.alert["one"].event_pattern)["$or"]) && jsondecode(aws_cloudwatch_event_rule.alert["one"].event_pattern)["detail-type"][0] == "AWS API Call via CloudTrail"
    error_message = "EventBridge ignores $or with one entry, so one event stands alone."
  }
}

run "alerts_hear_other_regions" {
  command   = apply
  state_key = "relay"

  variables {
    alerts = { one = { sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:alerts", events = ["root_used"] } }
  }

  assert {
    condition     = { for region, rule in aws_cloudwatch_event_rule.relay : region => rule.region } == { us-east-1 = "us-east-1", us-east-2 = "us-east-2", us-west-2 = "us-west-2" } && aws_cloudwatch_event_target.relay["us-east-2"].arn == "arn:aws:events:eu-west-1:111122223333:event-bus/default"
    error_message = "A sign-in as root is recorded in one of three Regions, and must reach the topic here."
  }

  assert {
    condition     = aws_cloudwatch_event_rule.relay["us-west-2"].event_pattern == aws_cloudwatch_event_rule.alert["one"].event_pattern && length(module.relay_role) == 1
    error_message = "The other Regions send what the alerts want."
  }
}

run "alerts_only_here" {
  command = plan

  variables {
    alerts        = { one = { sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:alerts" } }
    alert_regions = []
  }

  assert {
    condition     = length(aws_cloudwatch_event_rule.relay) + length(module.relay_role) == 0
    error_message = "[] takes only the events of this Region."
  }
}

run "alert_regions_fail" {
  command = plan

  variables {
    alert_regions = ["Virginia"]
  }

  expect_failures = [var.alert_regions]
}

run "organization_trail_of_a_delegated_administrator" {
  command   = apply
  state_key = "organization-role"

  variables {
    organization = true
    logs         = { create = true }
  }

  assert {
    condition     = jsonencode(local.log_role_trust) == jsonencode({ source_accounts = [], source_arns = ["arn:aws:cloudtrail:*:*:trail/shop-dev-main"] })
    error_message = "The trail belongs to the management account, so the role must not ask for this account."
  }
}
