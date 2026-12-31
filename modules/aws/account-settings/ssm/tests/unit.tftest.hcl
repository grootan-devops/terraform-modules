variables {
  application = "platform"
  environment = "dev"
  name        = "account"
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

  mock_resource "aws_ssm_document" {
    defaults = { arn = "arn:aws:ssm:us-east-1:111122223333:document/SSM-SessionManagerRunShell" }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/service-role/mocked" }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = { arn = "arn:aws:logs:us-east-1:111122223333:log-group:mocked" }
  }
}

run "defaults" {
  command = apply

  assert {
    condition     = { for id, setting in aws_ssm_service_setting.this : id => setting.setting_value } == { "/ssm/documents/console/public-sharing-permission" = "Disable" } && aws_ssm_service_setting.this["/ssm/documents/console/public-sharing-permission"].setting_id == "/ssm/documents/console/public-sharing-permission"
    error_message = "Only public documents must be blocked. Everything else stays as it is."
  }

  assert {
    condition     = length(aws_ssm_service_setting.default_host_management) == 0 && length(aws_ssm_service_setting.automation_log_group) == 0 && length(aws_ssm_service_setting.automation_log_destination) == 0 && length(aws_ssm_document.session_manager) == 0 && length(aws_ssm_default_patch_baseline.this) == 0 && length(module.host_role) == 0 && length(module.session_log_group) == 0 && length(module.automation_log_group) == 0 && length(data.aws_kms_key.this) == 0
    error_message = "No role, no log, no key."
  }

  assert {
    condition     = output.default_host_management_role_arn == null && output.node_policy_json == null && output.automation_log_policy_json == null
    error_message = "The outputs must be empty."
  }
}

run "nothing" {
  command = apply

  variables {
    tags                              = null
    encryption                        = null
    kms_key_arn                       = null
    public_document_sharing           = null
    default_host_management           = null
    parameter_store_default_tier      = null
    parameter_store_higher_throughput = null
    automation_adaptive_concurrency   = null
    session_manager                   = null
    session_access                    = null
    session_logs                      = null
    automation_logs                   = null
  }

  assert {
    condition     = length(aws_ssm_service_setting.this) == 0 && length(aws_ssm_document.session_manager) == 0
    error_message = "null must leave every setting alone."
  }
}

run "settings" {
  command   = apply
  state_key = "settings"

  variables {
    public_document_sharing           = "allow"
    parameter_store_default_tier      = "Advanced"
    parameter_store_higher_throughput = true
    automation_adaptive_concurrency   = true
  }

  assert {
    condition     = { for id, setting in aws_ssm_service_setting.this : id => setting.setting_value } == { "/ssm/documents/console/public-sharing-permission" = "Enable", "/ssm/parameter-store/default-parameter-tier" = "Advanced", "/ssm/parameter-store/high-throughput-enabled" = "true", "/ssm/automation/enable-adaptive-concurrency" = "True" }
    error_message = "Each setting must have the value that AWS documents."
  }
}

run "settings_off" {
  command   = apply
  state_key = "settings"

  variables {
    parameter_store_higher_throughput = false
    automation_adaptive_concurrency   = false
  }

  assert {
    condition     = { for id, setting in aws_ssm_service_setting.this : id => setting.setting_value } == { "/ssm/documents/console/public-sharing-permission" = "Disable", "/ssm/parameter-store/high-throughput-enabled" = "false", "/ssm/automation/enable-adaptive-concurrency" = "False" }
    error_message = "false must be sent, and a removed setting goes."
  }
}

run "tier_standard" {
  command = plan

  variables {
    parameter_store_default_tier = "Standard"
  }

  assert {
    condition     = aws_ssm_service_setting.this["/ssm/parameter-store/default-parameter-tier"].setting_value == "Standard"
    error_message = "Every tier must be accepted."
  }
}

run "tier_intelligent_tiering" {
  command = plan

  variables {
    parameter_store_default_tier = "Intelligent-Tiering"
  }

  assert {
    condition     = aws_ssm_service_setting.this["/ssm/parameter-store/default-parameter-tier"].setting_value == "Intelligent-Tiering"
    error_message = "Every tier must be accepted."
  }
}

run "host_management" {
  command   = apply
  state_key = "host"

  variables {
    default_host_management = { managed_policy_arns = ["arn:aws:iam::111122223333:policy/more"], permissions_boundary_arn = "arn:aws:iam::111122223333:policy/limit" }
  }

  assert {
    condition     = aws_ssm_service_setting.default_host_management[0].setting_id == "/ssm/managed-instance/default-ec2-instance-management-role" && aws_ssm_service_setting.default_host_management[0].setting_value == "service-role/mocked"
    error_message = "AWS wants the path and name of the role, not the ARN."
  }

  assert {
    condition     = startswith(module.host_role[0].name, "platform-dev-account-ssm-host-management") && output.default_host_management_role_arn == "arn:aws:iam::111122223333:role/service-role/mocked"
    error_message = "The module must make the role."
  }
}

run "host_management_own_role" {
  command   = apply
  state_key = "host"

  variables {
    default_host_management = { role = { arn = "arn:aws:iam::111122223333:role/ops/own" } }
  }

  assert {
    condition     = length(module.host_role) == 0 && aws_ssm_service_setting.default_host_management[0].setting_value == "ops/own" && output.default_host_management_role_arn == "arn:aws:iam::111122223333:role/ops/own"
    error_message = "Your own role must be used."
  }
}

run "host_management_off" {
  command   = apply
  state_key = "host"

  assert {
    condition     = length(aws_ssm_service_setting.default_host_management) == 0 && length(module.host_role) == 0
    error_message = "The setting and the role go."
  }
}

run "session_manager" {
  command   = apply
  state_key = "sessions"

  variables {
    kms_key_arn     = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    session_manager = {}
    tags            = { Team = "x", Name = "wrong" }
  }

  assert {
    condition     = aws_ssm_document.session_manager[0].name == "SSM-SessionManagerRunShell" && aws_ssm_document.session_manager[0].document_type == "Session" && jsondecode(aws_ssm_document.session_manager[0].content) == { schemaVersion = "1.0", description = "Document to hold regional settings for Session Manager", sessionType = "Standard_Stream", inputs = { kmsKeyId = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111", cloudWatchLogGroupName = "", cloudWatchEncryptionEnabled = false, cloudWatchStreamingEnabled = true, s3BucketName = "", s3KeyPrefix = "", s3EncryptionEnabled = true, runAsEnabled = false, runAsDefaultUser = "", idleSessionTimeout = "20", maxSessionDuration = "60", shellProfile = { linux = "", windows = "" } } }
    error_message = "The document must have the fixed name and use your key."
  }

  assert {
    condition     = aws_ssm_document.session_manager[0].tags == tomap({ Application = "platform", Environment = "dev", Name = "SSM-SessionManagerRunShell", ManagedBy = "Terraform", Team = "x" })
    error_message = "The governance tags must win."
  }

  assert {
    condition     = jsondecode(output.node_policy_json).Statement == [{ Sid = "DecryptSessions", Effect = "Allow", Action = ["kms:Decrypt"], Resource = ["arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"] }]
    error_message = "The nodes need your key."
  }
}

run "session_manager_full" {
  command   = apply
  state_key = "sessions"

  variables {
    kms_key_arn             = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    session_manager         = { idle_minutes = 1, max_minutes = 0, run_as_user = "ops", output = { bucket_name = "files", prefix = "s/", kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-222222222222" } }
    session_logs            = { create = true, retention_in_days = 30 }
    default_host_management = {}
  }

  assert {
    condition     = jsondecode(aws_ssm_document.session_manager[0].content).inputs == { kmsKeyId = var.kms_key_arn, cloudWatchLogGroupName = "/aws/ssm/platform-dev-account/sessions", cloudWatchEncryptionEnabled = true, cloudWatchStreamingEnabled = true, s3BucketName = "files", s3KeyPrefix = "s/", s3EncryptionEnabled = true, runAsEnabled = true, runAsDefaultUser = "ops", idleSessionTimeout = "1", maxSessionDuration = "", shellProfile = { linux = "", windows = "" } }
    error_message = "Each field must reach the document."
  }

  assert {
    condition     = jsondecode(output.node_policy_json) == { Version = "2012-10-17", Statement = [{ Sid = "DecryptSessions", Effect = "Allow", Action = ["kms:Decrypt"], Resource = ["arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"] }, { Sid = "WriteLogs", Effect = "Allow", Action = ["logs:CreateLogStream", "logs:DescribeLogStreams", "logs:PutLogEvents"], Resource = ["arn:aws:logs:us-east-1:111122223333:log-group:mocked", "arn:aws:logs:us-east-1:111122223333:log-group:mocked:*"] }, { Sid = "FindLogGroups", Effect = "Allow", Action = ["logs:DescribeLogGroups"], Resource = ["*"] }, { Sid = "WriteOutput", Effect = "Allow", Action = ["s3:PutObject"], Resource = ["arn:aws:s3:::files/s/*"] }, { Sid = "CheckBucket", Effect = "Allow", Action = ["s3:GetEncryptionConfiguration"], Resource = ["arn:aws:s3:::files"] }, { Sid = "KeyOfOutput", Effect = "Allow", Action = ["kms:Decrypt", "kms:GenerateDataKey"], Resource = ["arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-222222222222"], Condition = { StringLike = { "kms:ViaService" = ["s3.*.amazonaws.com"] } } }] }
    error_message = "The nodes need the key, the log group, the bucket and its key."
  }
}

run "session_access" {
  command   = apply
  state_key = "sessions"

  variables {
    kms_key_arn     = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    session_manager = {}
    session_access  = { orders = { Application = "shop", Role = "web" }, data = { Application = "data" } }
  }

  assert {
    condition     = jsondecode(output.session_user_policies_json["orders"]) == { Version = "2012-10-17", Statement = [{ Sid = "StartOnNodes", Effect = "Allow", Action = ["ssm:StartSession"], Resource = ["arn:aws:ec2:us-east-1:111122223333:instance/*", "arn:aws:ssm:us-east-1:111122223333:managed-instance/*"], Condition = { StringEquals = { "ssm:resourceTag/Application" = ["shop"], "ssm:resourceTag/Role" = ["web"] }, BoolIfExists = { "ssm:SessionDocumentAccessCheck" = ["true"] } } }, { Sid = "UseSettings", Effect = "Allow", Action = ["ssm:GetDocument", "ssm:StartSession"], Resource = ["arn:aws:ssm:us-east-1:111122223333:document/SSM-SessionManagerRunShell"] }, { Sid = "OwnSessions", Effect = "Allow", Action = ["ssm:ResumeSession", "ssm:TerminateSession", "ssmmessages:OpenDataChannel"], Resource = ["arn:aws:ssm:us-east-1:111122223333:session/*"], Condition = { StringEquals = { "ssm:resourceTag/aws:ssmmessages:session-id" = ["$${aws:userid}"] } } }, { Sid = "FindNodes", Effect = "Allow", Action = ["ec2:DescribeInstances", "ssm:DescribeInstanceProperties", "ssm:DescribeSessions", "ssm:GetConnectionStatus"], Resource = ["*"] }, { Sid = "EncryptSessions", Effect = "Allow", Action = ["kms:GenerateDataKey"], Resource = ["arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"] }] }
    error_message = "A person may enter only nodes with all tags, only with these settings, and end only the own sessions."
  }

  assert {
    condition     = toset(keys(output.session_user_policies_json)) == toset(["data", "orders"]) && jsondecode(output.session_user_policies_json["data"]).Statement[0].Condition.StringEquals == { "ssm:resourceTag/Application" = ["data"] }
    error_message = "Each label must have its own policy."
  }
}

run "session_manager_off" {
  command   = apply
  state_key = "sessions"

  assert {
    condition     = length(aws_ssm_document.session_manager) == 0 && length(module.session_log_group) == 0 && output.node_policy_json == null && length(output.session_user_policies_json) == 0
    error_message = "The settings, the logs and the policies go."
  }
}

run "session_manager_aws_key" {
  command = apply

  variables {
    encryption      = "aws_key"
    session_manager = {}
    session_access  = { all = { A = "b" } }
  }

  assert {
    condition     = jsondecode(aws_ssm_document.session_manager[0].content).inputs.kmsKeyId == "" && length(data.aws_kms_key.this) == 0 && output.node_policy_json == null && length(jsondecode(output.session_user_policies_json["all"]).Statement) == 4
    error_message = "aws_key uses no key of yours."
  }
}

run "automation_logs" {
  command   = apply
  state_key = "automation"

  variables {
    kms_key_arn     = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    automation_logs = { create = true }
  }

  assert {
    condition     = aws_ssm_service_setting.automation_log_group[0].setting_id == "/ssm/automation/customer-script-log-group-name" && aws_ssm_service_setting.automation_log_group[0].setting_value == "/aws/ssm/platform-dev-account/automation" && aws_ssm_service_setting.automation_log_destination[0].setting_id == "/ssm/automation/customer-script-log-destination" && aws_ssm_service_setting.automation_log_destination[0].setting_value == "CloudWatch"
    error_message = "The output must go to the log group of the module."
  }

  assert {
    condition     = jsondecode(output.automation_log_policy_json).Statement[0].Resource == ["arn:aws:logs:us-east-1:111122223333:log-group:mocked", "arn:aws:logs:us-east-1:111122223333:log-group:mocked:*"] && jsondecode(output.automation_log_policy_json).Statement[0].Action == ["logs:CreateLogGroup", "logs:CreateLogStream", "logs:DescribeLogStreams", "logs:PutLogEvents"] && jsondecode(output.automation_log_policy_json).Statement[1].Action == ["logs:DescribeLogGroups"]
    error_message = "A runbook must be able to write there."
  }
}

run "automation_logs_off" {
  command   = apply
  state_key = "automation"

  assert {
    condition     = length(aws_ssm_service_setting.automation_log_group) == 0 && length(aws_ssm_service_setting.automation_log_destination) == 0 && length(module.automation_log_group) == 0
    error_message = "The settings and the log group go."
  }
}

run "limits" {
  command = plan

  variables {
    application     = "aaaaaaaaaaaaaaaaaaaaaaaaaa"
    name            = "bbbbbbbbbbbbbbbbbbbbbbbbbbbbb"
    encryption      = "aws_key"
    session_manager = { idle_minutes = 60, max_minutes = 1440 }
    tags            = { for number in range(46) : "key${number}" => "x" }
  }

  assert {
    condition     = length(aws_ssm_document.session_manager) == 1
    error_message = "The highest accepted values must work."
  }
}

run "wrong_application_0" {
  command = plan

  variables {
    application = "Shop"
  }

  expect_failures = [var.application]
}

run "wrong_application_1" {
  command = plan

  variables {
    application = "-shop"
  }

  expect_failures = [var.application]
}

run "wrong_application_2" {
  command = plan

  variables {
    application = ""
  }

  expect_failures = [var.application]
}

run "wrong_environment" {
  command = plan

  variables {
    environment = "production"
  }

  expect_failures = [var.environment]
}

run "wrong_name_0" {
  command = plan

  variables {
    name = "API"
  }

  expect_failures = [var.name]
}

run "wrong_name_1" {
  command = plan

  variables {
    name = "api-"
  }

  expect_failures = [var.name]
}

run "wrong_name_2" {
  command = plan

  variables {
    name = ""
  }

  expect_failures = [var.name]
}

run "wrong_name_long" {
  command = plan

  variables {
    name = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
  }

  expect_failures = [var.name]
}

run "wrong_tags_many" {
  command = plan

  variables {
    tags = { for number in range(47) : "key${number}" => "x" }
  }

  expect_failures = [var.tags]
}

run "wrong_tags_key" {
  command = plan

  variables {
    tags = { "a#b" = "x" }
  }

  expect_failures = [var.tags]
}

run "wrong_tags_aws" {
  command = plan

  variables {
    tags = { "AWS:x" = "x" }
  }

  expect_failures = [var.tags]
}

run "wrong_encryption" {
  command = plan

  variables {
    encryption = "off"
  }

  expect_failures = [var.encryption]
}

run "wrong_key_alias" {
  command = plan

  variables {
    kms_key_arn = "alias/x"
  }

  expect_failures = [var.kms_key_arn]
}

run "wrong_key_with_aws_key" {
  command = plan

  variables {
    encryption  = "aws_key"
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"

  }

  expect_failures = [var.kms_key_arn]
}

run "wrong_key_missing" {
  command = plan

  variables {
    session_manager = {}
  }

  expect_failures = [var.kms_key_arn]
}

run "wrong_key_missing_automation" {
  command = plan

  variables {
    automation_logs = { create = true }
  }

  expect_failures = [var.kms_key_arn]
}

run "wrong_sharing" {
  command = plan

  variables {
    public_document_sharing = "off"
  }

  expect_failures = [var.public_document_sharing]
}

run "wrong_tier" {
  command = plan

  variables {
    parameter_store_default_tier = "Free"
  }

  expect_failures = [var.parameter_store_default_tier]
}

run "wrong_role_arn" {
  command = plan

  variables {
    default_host_management = { role = { arn = "own" } }
  }

  expect_failures = [var.default_host_management]
}

run "wrong_role_extended" {
  command = plan

  variables {
    default_host_management = { role = { arn = "arn:aws:iam::111122223333:role/own" }, managed_policy_arns = ["arn:aws:iam::111122223333:policy/more"] }
  }

  expect_failures = [var.default_host_management]
}

run "wrong_session_idle" {
  command = plan

  variables {
    kms_key_arn     = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    session_manager = { idle_minutes = 0 }
  }

  expect_failures = [var.session_manager]
}

run "wrong_session_max" {
  command = plan

  variables {
    kms_key_arn     = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    session_manager = { max_minutes = 1441 }
  }

  expect_failures = [var.session_manager]
}

run "wrong_session_user" {
  command = plan

  variables {
    kms_key_arn     = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    session_manager = { run_as_user = "a b" }
  }

  expect_failures = [var.session_manager]
}

run "wrong_session_bucket" {
  command = plan

  variables {
    kms_key_arn     = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    session_manager = { output = { bucket_name = "A" } }
  }

  expect_failures = [var.session_manager]
}

run "wrong_session_output_key" {
  command = plan

  variables {
    kms_key_arn     = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    session_manager = { output = { bucket_name = "files", kms_key_arn = "alias/x" } }
  }

  expect_failures = [var.session_manager]
}

run "wrong_access_alone" {
  command = plan

  variables {
    session_access = { a = { b = "c" } }
  }

  expect_failures = [var.session_access]
}

run "wrong_access_no_tags" {
  command = plan

  variables {
    kms_key_arn     = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    session_manager = {}
    session_access  = { a = {} }
  }

  expect_failures = [var.session_access]
}

run "wrong_access_empty" {
  command = plan

  variables {
    kms_key_arn     = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    session_manager = {}
    session_access  = { a = { b = "" } }
  }

  expect_failures = [var.session_access]
}

run "wrong_access_label" {
  command = plan

  variables {
    kms_key_arn     = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    session_manager = {}
    session_access  = { "a b" = { b = "c" } }
  }

  expect_failures = [var.session_access]
}

run "wrong_session_logs_days" {
  command = plan

  variables {
    kms_key_arn     = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    session_manager = {}
    session_logs    = { create = true, retention_in_days = 2 }
  }

  expect_failures = [var.session_logs]
}

run "wrong_session_logs_alone" {
  command = plan

  variables {
    kms_key_arn  = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    session_logs = { create = true }
  }

  expect_failures = [var.session_logs]
}

run "wrong_automation_logs_days" {
  command = plan

  variables {
    kms_key_arn     = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    automation_logs = { create = true, retention_in_days = 2 }
  }

  expect_failures = [var.automation_logs]
}

run "wrong_key_state" {
  command = plan

  variables {
    kms_key_arn     = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    session_manager = {}
  }

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
      key_state      = "Disabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "wrong_key_disabled" {
  command = plan

  variables {
    kms_key_arn     = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    session_manager = {}
  }

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
      key_state      = "Enabled"
      enabled        = false
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "wrong_key_manager" {
  command = plan

  variables {
    kms_key_arn     = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    session_manager = {}
  }

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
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

run "wrong_key_spec" {
  command = plan

  variables {
    kms_key_arn     = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    session_manager = {}
  }

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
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

run "wrong_key_usage" {
  command = plan

  variables {
    kms_key_arn     = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    session_manager = {}
  }

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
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

run "wrong_key_account" {
  command = plan

  variables {
    kms_key_arn     = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    session_manager = {}
  }

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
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

run "wrong_key_region" {
  command = plan

  variables {
    kms_key_arn     = "arn:aws:kms:eu-west-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    session_manager = {}
  }

  expect_failures = [data.aws_kms_key.this]
}

run "default_patch_baselines_on" {
  command   = apply
  state_key = "baselines"

  variables {
    default_patch_baselines = {
      AMAZON_LINUX_2023 = "pb-0123456789abcdef0"
      WINDOWS           = "arn:aws:ssm:us-east-1:111122223333:patchbaseline/pb-0123456789abcdef1"
    }
  }

  assert {
    condition     = { for system, baseline in aws_ssm_default_patch_baseline.this : system => baseline.baseline_id } == { AMAZON_LINUX_2023 = "pb-0123456789abcdef0", WINDOWS = "arn:aws:ssm:us-east-1:111122223333:patchbaseline/pb-0123456789abcdef1" } && aws_ssm_default_patch_baseline.this["WINDOWS"].operating_system == "WINDOWS"
    error_message = "Each system must get its baseline."
  }
}

run "default_patch_baselines_off" {
  command   = apply
  state_key = "baselines"

  assert {
    condition     = length(aws_ssm_default_patch_baseline.this) == 0
    error_message = "The baseline of AWS must be the default again."
  }
}

run "rejects_default_patch_baseline_system" {
  command = plan

  variables {
    default_patch_baselines = { LINUX = "pb-0123456789abcdef0" }
  }

  expect_failures = [var.default_patch_baselines]
}

run "rejects_default_patch_baseline_id" {
  command = plan

  variables {
    default_patch_baselines = { SUSE = "my-baseline" }
  }

  expect_failures = [var.default_patch_baselines]
}
