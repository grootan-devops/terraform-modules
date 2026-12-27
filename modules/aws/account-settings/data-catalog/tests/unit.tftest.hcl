variables {
  application = "platform"
  environment = "dev"
  name        = "catalog"
  kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
}

mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws", dns_suffix = "amazonaws.com" }
  }

  mock_data "aws_region" {
    defaults = { region = "eu-west-1" }
  }

  mock_data "aws_kms_key" {
    defaults = { arn = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e", key_state = "Enabled", enabled = true, key_usage = "ENCRYPT_DECRYPT", key_spec = "SYMMETRIC_DEFAULT", key_manager = "CUSTOMER", aws_account_id = "111122223333" }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/encryption" }
  }

  mock_resource "aws_glue_data_catalog_encryption_settings" {
    defaults = { id = "111122223333" }
  }

  mock_resource "aws_cloudwatch_event_rule" {
    defaults = { arn = "arn:aws:events:eu-west-1:111122223333:rule/mocked" }
  }
}

run "defaults" {
  command   = apply
  state_key = "all"

  assert {
    condition     = aws_glue_data_catalog_encryption_settings.this.data_catalog_encryption_settings[0].encryption_at_rest[0].catalog_encryption_mode == "SSE-KMS-WITH-SERVICE-ROLE" && aws_glue_data_catalog_encryption_settings.this.data_catalog_encryption_settings[0].encryption_at_rest[0].sse_aws_kms_key_id == var.kms_key_arn && aws_glue_data_catalog_encryption_settings.this.data_catalog_encryption_settings[0].encryption_at_rest[0].catalog_encryption_service_role == "arn:aws:iam::111122223333:role/encryption"
    error_message = "The catalog uses your key through a role."
  }

  assert {
    condition     = aws_glue_data_catalog_encryption_settings.this.data_catalog_encryption_settings[0].connection_password_encryption[0].return_connection_password_encrypted && aws_glue_data_catalog_encryption_settings.this.data_catalog_encryption_settings[0].connection_password_encryption[0].aws_kms_key_id == var.kms_key_arn
    error_message = "Passwords of connections are encrypted too."
  }

  assert {
    condition     = length(aws_lakeformation_data_lake_settings.this) + length(aws_lakeformation_identity_center_configuration.this) + length(aws_glue_resource_policy.this) + length(aws_cloudwatch_event_rule.alert) + length(aws_cloudwatch_event_target.alert) == 0
    error_message = "Everything that could break a running account is left alone."
  }

  assert {
    condition     = output.id == "111122223333" && output.arn == "arn:aws:glue:eu-west-1:111122223333:catalog" && output.encryption_role_arn == "arn:aws:iam::111122223333:role/encryption" && output.identity_center_application_arn == null && length(output.alert_rule_arns) == 0
    error_message = "The outputs must be there."
  }

  assert {
    condition     = jsonencode(jsondecode(output.user_policy_json).Statement) == jsonencode([{ Action = ["kms:Decrypt"], Effect = "Allow", Resource = [var.kms_key_arn], Sid = "UseConnectionPasswords" }])
    error_message = "With the role a user needs the key only for passwords."
  }
}

run "role_of_the_module" {
  command   = apply
  state_key = "all"

  assert {
    condition     = jsonencode(sort(keys(local.key_statements))) == jsonencode(["LetGlueUseKeyInBackground", "UseKey"]) && jsonencode(local.key_statements.UseKey.actions) == jsonencode(["kms:Decrypt", "kms:DescribeKey", "kms:Encrypt", "kms:GenerateDataKey"]) && jsonencode(local.key_statements.UseKey.resources) == jsonencode([var.kms_key_arn])
    error_message = "The role may use only this key."
  }

  assert {
    condition     = jsonencode({ for condition in local.key_statements.LetGlueUseKeyInBackground.conditions : condition.variable => condition.values[0] }) == jsonencode({ "kms:CallerAccount" = "111122223333", "kms:EncryptionContext:glue_catalog_id" = "111122223333", "kms:GrantIsForAWSResource" = "true" }) && length(module.encryption_role) == 1
    error_message = "A grant is only for Glue and this catalog."
  }
}

run "every_feature" {
  command   = apply
  state_key = "all"

  override_data {
    target = data.aws_kms_key.this["passwords"]
    values = { arn = "arn:aws:kms:eu-west-1:111122223333:key/1e5c4d8f-9a2b-4c3d-8e4f-6a7b8c9d0e1f", key_state = "Enabled", enabled = true, key_usage = "ENCRYPT_DECRYPT", key_spec = "SYMMETRIC_DEFAULT", key_manager = "CUSTOMER", aws_account_id = "111122223333" }
  }

  variables {
    tags            = { Team = "data", Name = "x" }
    password_key    = { arn = "arn:aws:kms:eu-west-1:111122223333:key/1e5c4d8f-9a2b-4c3d-8e4f-6a7b8c9d0e1f" }
    encryption_role = { managed_policy_arns = ["arn:aws:iam::aws:policy/ReadOnlyAccess"], permissions_boundary_arn = "arn:aws:iam::111122223333:policy/boundary" }
    lake_formation = {
      admins                    = ["arn:aws:iam::111122223333:role/admin"]
      read_only_admins          = ["arn:aws:iam::111122223333:user/auditor"]
      cross_account_version     = 5
      full_table_access_engines = true
      data_filtering            = { account_ids = ["111122223333"], session_tag_values = ["Amazon EMR"] }
      log_query_roles           = true
      trusted_account_ids       = ["777788889999", "444455556666"]
    }
    identity_center = { instance_arn = "arn:aws:sso:::instance/ssoins-1234567890abcdef" }
    catalog_access = {
      reports      = { principal_arns = ["arn:aws:iam::444455556666:root"], databases = ["gold_*", "a"] }
      data-partner = { principal_arns = ["arn:aws:iam::777788889999:role/loader"], databases = ["partner"], write = true }
    }
    alerts = { security = { sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:x" }, keys = { sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:x", events = ["encryption"], enabled = false } }
  }

  assert {
    condition     = jsonencode([aws_lakeformation_data_lake_settings.this[0].admins, aws_lakeformation_data_lake_settings.this[0].read_only_admins, aws_lakeformation_data_lake_settings.this[0].trusted_resource_owners, aws_lakeformation_data_lake_settings.this[0].external_data_filtering_allow_list, aws_lakeformation_data_lake_settings.this[0].authorized_session_tag_value_list]) == jsonencode([["arn:aws:iam::111122223333:role/admin"], ["arn:aws:iam::111122223333:user/auditor"], ["444455556666", "777788889999"], ["111122223333"], ["Amazon EMR"]]) && aws_lakeformation_data_lake_settings.this[0].allow_external_data_filtering && aws_lakeformation_data_lake_settings.this[0].allow_full_table_external_data_access
    error_message = "The settings must reach Lake Formation."
  }

  assert {
    condition     = jsonencode(aws_lakeformation_data_lake_settings.this[0].parameters) == jsonencode({ CROSS_ACCOUNT_VERSION = "5", SET_SOURCE_IDENTITY = "TRUE" })
    error_message = "Version and logging must reach Lake Formation."
  }

  assert {
    condition     = jsonencode([for block in concat(aws_lakeformation_data_lake_settings.this[0].create_database_default_permissions, aws_lakeformation_data_lake_settings.this[0].create_table_default_permissions) : [block.principal, block.permissions]]) == jsonencode([["IAM_ALLOWED_PRINCIPALS", ["ALL"]], ["IAM_ALLOWED_PRINCIPALS", ["ALL"]]])
    error_message = "IAM decides about new databases and tables by default."
  }

  assert {
    condition     = aws_lakeformation_identity_center_configuration.this[0].instance_arn == "arn:aws:sso:::instance/ssoins-1234567890abcdef" && aws_glue_resource_policy.this[0].enable_hybrid == "TRUE"
    error_message = "Identity Center is connected, and the policy works next to grants."
  }

  assert {
    condition     = jsonencode([for statement in jsondecode(aws_glue_resource_policy.this[0].policy).Statement : [statement.Sid, statement.Principal, statement.Resource]]) == jsonencode([["LetLakeFormationShare", { Service = ["ram.amazonaws.com"] }, ["arn:aws:glue:eu-west-1:111122223333:catalog", "arn:aws:glue:eu-west-1:111122223333:database/*", "arn:aws:glue:eu-west-1:111122223333:table/*/*"]], ["ShareDataPartner", { AWS = ["arn:aws:iam::777788889999:role/loader"] }, ["arn:aws:glue:eu-west-1:111122223333:catalog", "arn:aws:glue:eu-west-1:111122223333:database/partner", "arn:aws:glue:eu-west-1:111122223333:table/partner/*"]], ["ShareReports", { AWS = ["arn:aws:iam::444455556666:root"] }, ["arn:aws:glue:eu-west-1:111122223333:catalog", "arn:aws:glue:eu-west-1:111122223333:database/a", "arn:aws:glue:eu-west-1:111122223333:table/a/*", "arn:aws:glue:eu-west-1:111122223333:database/gold_*", "arn:aws:glue:eu-west-1:111122223333:table/gold_*/*"]]])
    error_message = "Each entry opens only its databases."
  }

  assert {
    condition     = contains(jsondecode(aws_glue_resource_policy.this[0].policy).Statement[1].Action, "glue:UpdateTable") && !contains(jsondecode(aws_glue_resource_policy.this[0].policy).Statement[2].Action, "glue:UpdateTable") && contains(jsondecode(aws_glue_resource_policy.this[0].policy).Statement[2].Action, "glue:GetTable") && jsonencode(jsondecode(aws_glue_resource_policy.this[0].policy).Statement[0].Action) == jsonencode(["glue:ShareResource"])
    error_message = "Only write may change tables."
  }

  assert {
    condition     = aws_cloudwatch_event_rule.alert["security"].state == "ENABLED" && aws_cloudwatch_event_rule.alert["keys"].state == "DISABLED" && jsonencode(jsondecode(aws_cloudwatch_event_rule.alert["keys"].event_pattern).detail) == jsonencode({ eventName = ["PutDataCatalogEncryptionSettings"], eventSource = ["glue.amazonaws.com", "lakeformation.amazonaws.com"] }) && length(jsondecode(aws_cloudwatch_event_rule.alert["security"].event_pattern).detail.eventName) == 7 && aws_cloudwatch_event_rule.alert["security"].tags["Team"] == "data" && aws_cloudwatch_event_rule.alert["security"].tags["Name"] == "platform-dev-catalog-data-catalog-security" && aws_cloudwatch_event_target.alert["security"].arn == "arn:aws:sns:eu-west-1:111122223333:x"
    error_message = "Each alert has its events and topic."
  }

  assert {
    condition     = jsonencode(keys(data.aws_kms_key.this)) == jsonencode(["catalog", "passwords"]) && jsonencode(keys(output.alert_rule_arns)) == jsonencode(["keys", "security"])
    error_message = "Both keys are checked."
  }
}

run "lake_formation_decides" {
  command   = apply
  state_key = "all"

  variables {
    lake_formation = { admins = ["arn:aws:iam::111122223333:role/admin"], default_access = "lake_formation" }
  }

  assert {
    condition     = length(aws_lakeformation_data_lake_settings.this[0].create_database_default_permissions) + length(aws_lakeformation_data_lake_settings.this[0].create_table_default_permissions) == 0 && terraform_data.default_access.output == "lake_formation" && jsonencode(aws_lakeformation_data_lake_settings.this[0].parameters) == jsonencode({ CROSS_ACCOUNT_VERSION = "4" })
    error_message = "A change to lake_formation must make the settings again, because the provider does not remove the IAM default."
  }
}

run "back_to_defaults" {
  command   = apply
  state_key = "all"

  assert {
    condition     = aws_glue_data_catalog_encryption_settings.this.data_catalog_encryption_settings[0].encryption_at_rest[0].catalog_encryption_mode == "SSE-KMS-WITH-SERVICE-ROLE" && aws_glue_data_catalog_encryption_settings.this.data_catalog_encryption_settings[0].encryption_at_rest[0].sse_aws_kms_key_id == var.kms_key_arn && aws_glue_data_catalog_encryption_settings.this.data_catalog_encryption_settings[0].encryption_at_rest[0].catalog_encryption_service_role == "arn:aws:iam::111122223333:role/encryption"
    error_message = "The catalog uses your key through a role."
  }

  assert {
    condition     = aws_glue_data_catalog_encryption_settings.this.data_catalog_encryption_settings[0].connection_password_encryption[0].return_connection_password_encrypted && aws_glue_data_catalog_encryption_settings.this.data_catalog_encryption_settings[0].connection_password_encryption[0].aws_kms_key_id == var.kms_key_arn
    error_message = "Passwords of connections are encrypted too."
  }

  assert {
    condition     = length(aws_lakeformation_data_lake_settings.this) + length(aws_lakeformation_identity_center_configuration.this) + length(aws_glue_resource_policy.this) + length(aws_cloudwatch_event_rule.alert) + length(aws_cloudwatch_event_target.alert) == 0
    error_message = "Everything that could break a running account is left alone."
  }

  assert {
    condition     = output.id == "111122223333" && output.arn == "arn:aws:glue:eu-west-1:111122223333:catalog" && output.encryption_role_arn == "arn:aws:iam::111122223333:role/encryption" && output.identity_center_application_arn == null && length(output.alert_rule_arns) == 0
    error_message = "The outputs must be there."
  }

  assert {
    condition     = jsonencode(jsondecode(output.user_policy_json).Statement) == jsonencode([{ Action = ["kms:Decrypt"], Effect = "Allow", Resource = [var.kms_key_arn], Sid = "UseConnectionPasswords" }])
    error_message = "With the role a user needs the key only for passwords."
  }
}

run "own_role" {
  command   = apply
  state_key = "own"

  variables {
    encryption_role = { role = { arn = "arn:aws:iam::111122223333:role/own" } }
  }

  assert {
    condition     = aws_glue_data_catalog_encryption_settings.this.data_catalog_encryption_settings[0].encryption_at_rest[0].catalog_encryption_service_role == "arn:aws:iam::111122223333:role/own" && length(module.encryption_role) == 0 && output.encryption_role_arn == "arn:aws:iam::111122223333:role/own"
    error_message = "An own role must be used."
  }
}

run "no_role" {
  command   = apply
  state_key = "norole"

  variables {
    encryption_role = { create = false }
  }

  assert {
    condition     = aws_glue_data_catalog_encryption_settings.this.data_catalog_encryption_settings[0].encryption_at_rest[0].catalog_encryption_mode == "SSE-KMS" && aws_glue_data_catalog_encryption_settings.this.data_catalog_encryption_settings[0].encryption_at_rest[0].catalog_encryption_service_role == null && length(module.encryption_role) == 0 && output.encryption_role_arn == null && jsondecode(output.user_policy_json).Statement[0].Sid == "UseCatalogKey" && length(jsondecode(output.user_policy_json).Statement) == 3
    error_message = "Without the role each user needs the key."
  }

  assert {
    condition     = jsonencode(jsondecode(output.user_policy_json).Statement[1]) == jsonencode({ Action = ["kms:CreateGrant"], Condition = { Bool = { "kms:GrantIsForAWSResource" = "true" }, StringEquals = { "kms:CallerAccount" = "111122223333", "kms:EncryptionContext:glue_catalog_id" = "111122223333" } }, Effect = "Allow", Resource = [var.kms_key_arn], Sid = "LetGlueUseKeyInBackground" })
    error_message = "Without the role a user must let Glue make a grant, only for this catalog."
  }
}

run "aws_key" {
  command   = apply
  state_key = "aws"

  variables {
    encryption  = "aws_key"
    kms_key_arn = null
  }

  assert {
    condition     = aws_glue_data_catalog_encryption_settings.this.data_catalog_encryption_settings[0].encryption_at_rest[0].catalog_encryption_mode == "SSE-KMS" && aws_glue_data_catalog_encryption_settings.this.data_catalog_encryption_settings[0].encryption_at_rest[0].sse_aws_kms_key_id == null && !aws_glue_data_catalog_encryption_settings.this.data_catalog_encryption_settings[0].connection_password_encryption[0].return_connection_password_encrypted && aws_glue_data_catalog_encryption_settings.this.data_catalog_encryption_settings[0].connection_password_encryption[0].aws_kms_key_id == null && length(data.aws_kms_key.this) + length(module.encryption_role) == 0 && output.user_policy_json == null
    error_message = "The key of AWS needs nothing else."
  }
}

run "off_with_password_key" {
  command   = apply
  state_key = "off"

  variables {
    encryption   = "off"
    kms_key_arn  = null
    password_key = { arn = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e" }
  }

  assert {
    condition     = aws_glue_data_catalog_encryption_settings.this.data_catalog_encryption_settings[0].encryption_at_rest[0].catalog_encryption_mode == "DISABLED" && aws_glue_data_catalog_encryption_settings.this.data_catalog_encryption_settings[0].connection_password_encryption[0].return_connection_password_encrypted && aws_glue_data_catalog_encryption_settings.this.data_catalog_encryption_settings[0].connection_password_encryption[0].aws_kms_key_id == "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e" && length(jsondecode(output.user_policy_json).Statement) == 1
    error_message = "Passwords can have a key without the catalog."
  }
}

run "nulls_are_defaults" {
  command   = apply
  state_key = "nulls"

  variables {
    encryption_role = { create = null, role = null, managed_policy_arns = null, permissions_boundary_arn = null }
    lake_formation  = { admins = ["arn:aws:iam::111122223333:role/admin"], read_only_admins = null, default_access = null, cross_account_version = null, full_table_access_engines = null, data_filtering = null, log_query_roles = null, trusted_account_ids = null }
    catalog_access  = { a = { principal_arns = ["arn:aws:iam::444455556666:root"], databases = ["*"], write = null } }
    alerts          = { a = { sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:x", events = null, enabled = null } }
  }

  assert {
    condition     = jsonencode(aws_lakeformation_data_lake_settings.this[0].parameters) == jsonencode({ CROSS_ACCOUNT_VERSION = "4" }) && !aws_lakeformation_data_lake_settings.this[0].allow_external_data_filtering && !aws_lakeformation_data_lake_settings.this[0].allow_full_table_external_data_access && length(aws_lakeformation_data_lake_settings.this[0].read_only_admins) + length(aws_lakeformation_data_lake_settings.this[0].trusted_resource_owners) + length(aws_lakeformation_data_lake_settings.this[0].external_data_filtering_allow_list) == 0 && length(aws_lakeformation_data_lake_settings.this[0].create_table_default_permissions) == 1 && aws_cloudwatch_event_rule.alert["a"].state == "ENABLED"
    error_message = "Null must be the same as not set."
  }
}

run "china" {
  command   = apply
  state_key = "china"

  override_data {
    target = data.aws_partition.current
    values = { partition = "aws-cn", dns_suffix = "amazonaws.com.cn" }
  }

  override_data {
    target = data.aws_region.current
    values = { region = "cn-north-1" }
  }

  variables {
    encryption     = "aws_key"
    kms_key_arn    = null
    catalog_access = { a = { principal_arns = ["arn:aws-cn:iam::444455556666:root"], databases = ["x"] } }
  }

  assert {
    condition     = output.arn == "arn:aws-cn:glue:cn-north-1:111122223333:catalog" && jsondecode(aws_glue_resource_policy.this[0].policy).Statement[1].Resource[1] == "arn:aws-cn:glue:cn-north-1:111122223333:database/x"
    error_message = "ARNs must have the right partition."
  }
}

run "disabled_key_fails" {
  command = plan

  override_data {
    target = data.aws_kms_key.this["catalog"]
    values = { arn = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e", key_state = "PendingDeletion", enabled = false, key_usage = "ENCRYPT_DECRYPT", key_spec = "SYMMETRIC_DEFAULT", key_manager = "CUSTOMER", aws_account_id = "111122223333" }
  }

  expect_failures = [data.aws_kms_key.this["catalog"]]
}

run "signing_key_fails" {
  command = plan

  override_data {
    target = data.aws_kms_key.this["catalog"]
    values = { arn = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e", key_state = "Enabled", enabled = true, key_usage = "SIGN_VERIFY", key_spec = "RSA_2048", key_manager = "CUSTOMER", aws_account_id = "111122223333" }
  }

  expect_failures = [data.aws_kms_key.this["catalog"]]
}

run "key_of_other_region_fails" {
  command = plan

  override_data {
    target = data.aws_kms_key.this["catalog"]
    values = { arn = "arn:aws:kms:eu-central-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e", key_state = "Enabled", enabled = true, key_usage = "ENCRYPT_DECRYPT", key_spec = "SYMMETRIC_DEFAULT", key_manager = "CUSTOMER", aws_account_id = "111122223333" }
  }

  expect_failures = [data.aws_kms_key.this["catalog"]]
}

run "policy_too_long_fails" {
  command = plan

  variables {
    catalog_access = { for index in range(20) : "a${index}" => { principal_arns = ["arn:aws:iam::444455556666:root"], databases = ["b"], write = true } }
  }

  expect_failures = [aws_glue_resource_policy.this]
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

run "name_fails" {
  command = plan

  variables {
    name = "a b"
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
    encryption = "x"
  }

  expect_failures = [var.encryption]
}

run "key_alias_fails" {
  command = plan

  variables {
    kms_key_arn = "alias/x"
  }

  expect_failures = [var.kms_key_arn]
}

run "key_missing_fails" {
  command = plan

  variables {
    kms_key_arn = null
  }

  expect_failures = [var.kms_key_arn]
}

run "password_key_fails" {
  command = plan

  variables {
    password_key = { arn = "alias/x" }
  }

  expect_failures = [var.password_key]
}

run "role_arn_fails" {
  command = plan

  variables {
    encryption_role = { role = { arn = "x" } }
  }

  expect_failures = [var.encryption_role]
}

run "role_and_boundary_fails" {
  command = plan

  variables {
    encryption_role = { role = { arn = "arn:aws:iam::111122223333:role/a" }, permissions_boundary_arn = "arn:aws:iam::111122223333:policy/b" }
  }

  expect_failures = [var.encryption_role]
}

run "role_policy_fails" {
  command = plan

  variables {
    encryption_role = { managed_policy_arns = ["x"] }
  }

  expect_failures = [var.encryption_role]
}

run "role_not_created_fails" {
  command = plan

  variables {
    encryption_role = { create = false, role = { arn = "arn:aws:iam::111122223333:role/a" } }
  }

  expect_failures = [var.encryption_role]
}

run "role_with_aws_key_fails" {
  command = plan

  variables {
    encryption      = "aws_key"
    kms_key_arn     = null
    encryption_role = { role = { arn = "arn:aws:iam::111122223333:role/a" } }
  }

  expect_failures = [var.encryption_role]
}

run "no_admin_fails" {
  command = plan

  variables {
    lake_formation = { admins = [] }
  }

  expect_failures = [var.lake_formation]
}

run "admin_arn_fails" {
  command = plan

  variables {
    lake_formation = { admins = ["x"] }
  }

  expect_failures = [var.lake_formation]
}

run "admin_twice_fails" {
  command = plan

  variables {
    lake_formation = { admins = ["arn:aws:iam::111122223333:role/admin"], read_only_admins = ["arn:aws:iam::111122223333:role/admin"] }
  }

  expect_failures = [var.lake_formation]
}

run "default_access_fails" {
  command = plan

  variables {
    lake_formation = { admins = ["arn:aws:iam::111122223333:role/admin"], default_access = "x" }
  }

  expect_failures = [var.lake_formation]
}

run "version_fails" {
  command = plan

  variables {
    lake_formation = { admins = ["arn:aws:iam::111122223333:role/admin"], cross_account_version = 2 }
  }

  expect_failures = [var.lake_formation]
}

run "filter_empty_fails" {
  command = plan

  variables {
    lake_formation = { admins = ["arn:aws:iam::111122223333:role/admin"], data_filtering = { account_ids = [] } }
  }

  expect_failures = [var.lake_formation]
}

run "filter_tag_fails" {
  command = plan

  variables {
    lake_formation = { admins = ["arn:aws:iam::111122223333:role/admin"], data_filtering = { account_ids = ["111122223333"], session_tag_values = [""] } }
  }

  expect_failures = [var.lake_formation]
}

run "trusted_account_fails" {
  command = plan

  variables {
    lake_formation = { admins = ["arn:aws:iam::111122223333:role/admin"], trusted_account_ids = ["1"] }
  }

  expect_failures = [var.lake_formation]
}

run "identity_center_fails" {
  command = plan

  variables {
    identity_center = { instance_arn = "x" }
  }

  expect_failures = [var.identity_center]
}

run "access_nobody_fails" {
  command = plan

  variables {
    catalog_access = { a = { principal_arns = [], databases = ["a"] } }
  }

  expect_failures = [var.catalog_access]
}

run "access_no_database_fails" {
  command = plan

  variables {
    catalog_access = { a = { principal_arns = ["arn:aws:iam::444455556666:root"], databases = [] } }
  }

  expect_failures = [var.catalog_access]
}

run "access_principal_fails" {
  command = plan

  variables {
    catalog_access = { a = { principal_arns = ["*"], databases = ["a"] } }
  }

  expect_failures = [var.catalog_access]
}

run "access_database_fails" {
  command = plan

  variables {
    catalog_access = { a = { principal_arns = ["arn:aws:iam::444455556666:root"], databases = ["A*b"] } }
  }

  expect_failures = [var.catalog_access]
}

run "alert_label_fails" {
  command = plan

  variables {
    alerts = { A = { sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:x" } }
  }

  expect_failures = [var.alerts]
}

run "alert_long_fails" {
  command = plan

  variables {
    alerts = { "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa" = { sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:x" } }
  }

  expect_failures = [var.alerts]
}

run "alert_topic_fails" {
  command = plan

  variables {
    alerts = { a = { sns_topic_arn = "x.fifo" } }
  }

  expect_failures = [var.alerts]
}

run "alert_event_fails" {
  command = plan

  variables {
    alerts = { a = { sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:x", events = ["x"] } }
  }

  expect_failures = [var.alerts]
}

run "alert_no_event_fails" {
  command = plan

  variables {
    alerts = { a = { sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:x", events = [] } }
  }

  expect_failures = [var.alerts]
}

run "zero_etl_alone_makes_the_policy" {
  command   = apply
  state_key = "zero-etl"

  variables {
    zero_etl = {
      shop-orders = { source_arns = ["arn:aws:dynamodb:eu-west-1:111122223333:table/orders"], table_buckets = ["lake"] }
      sales       = { source_arns = ["arn:aws:glue:eu-west-1:111122223333:connection/b", "arn:aws:glue:eu-west-1:111122223333:connection/a"], databases = ["landing"] }
    }
  }

  assert {
    condition = jsonencode(slice(jsondecode(aws_glue_resource_policy.this[0].policy).Statement, 1, 3)) == jsonencode([
      {
        Sid       = "ZeroEtlSales"
        Effect    = "Allow"
        Principal = { Service = ["glue.amazonaws.com"] }
        Action    = ["glue:AuthorizeInboundIntegration"]
        Resource  = ["arn:aws:glue:eu-west-1:111122223333:catalog", "arn:aws:glue:eu-west-1:111122223333:database/landing"]
        Condition = { StringEquals = { "aws:SourceArn" = ["arn:aws:glue:eu-west-1:111122223333:connection/a", "arn:aws:glue:eu-west-1:111122223333:connection/b"] } }
      },
      {
        Sid       = "ZeroEtlShopOrders"
        Effect    = "Allow"
        Principal = { Service = ["glue.amazonaws.com"] }
        Action    = ["glue:AuthorizeInboundIntegration"]
        Resource  = ["arn:aws:glue:eu-west-1:111122223333:catalog/s3tablescatalog/lake"]
        Condition = { StringEquals = { "aws:SourceArn" = ["arn:aws:dynamodb:eu-west-1:111122223333:table/orders"] } }
      },
    ])
    error_message = "Glue may only copy the named sources into the named targets."
  }
}

run "zero_etl_off_again" {
  command   = apply
  state_key = "zero-etl"

  assert {
    condition     = length(aws_glue_resource_policy.this) == 0
    error_message = "Without entries there is no policy."
  }
}

run "zero_etl_without_target_fails" {
  command = plan

  variables {
    zero_etl = { a = { source_arns = ["arn:aws:dynamodb:eu-west-1:111122223333:table/orders"] } }
  }

  expect_failures = [var.zero_etl]
}

run "zero_etl_without_source_fails" {
  command = plan

  variables {
    zero_etl = { a = { source_arns = [], databases = ["a"] } }
  }

  expect_failures = [var.zero_etl]
}

run "zero_etl_label_fails" {
  command = plan

  variables {
    zero_etl = { A = { source_arns = ["arn:aws:dynamodb:eu-west-1:111122223333:table/orders"], databases = ["a"] } }
  }

  expect_failures = [var.zero_etl]
}

run "zero_etl_source_pattern_fails" {
  command = plan

  variables {
    zero_etl = { a = { source_arns = ["arn:aws:dynamodb:eu-west-1:111122223333:table/*"], databases = ["a"] } }
  }

  expect_failures = [var.zero_etl]
}

run "zero_etl_source_of_another_service_fails" {
  command = plan

  variables {
    zero_etl = { a = { source_arns = ["arn:aws:rds:eu-west-1:111122223333:cluster:a"], databases = ["a"] } }
  }

  expect_failures = [var.zero_etl]
}

run "zero_etl_database_pattern_fails" {
  command = plan

  variables {
    zero_etl = { a = { source_arns = ["arn:aws:dynamodb:eu-west-1:111122223333:table/orders"], databases = ["*"] } }
  }

  expect_failures = [var.zero_etl]
}

run "zero_etl_bucket_arn_fails" {
  command = plan

  variables {
    zero_etl = { a = { source_arns = ["arn:aws:dynamodb:eu-west-1:111122223333:table/orders"], table_buckets = ["arn:aws:s3tables:eu-west-1:111122223333:bucket/lake"] } }
  }

  expect_failures = [var.zero_etl]
}
