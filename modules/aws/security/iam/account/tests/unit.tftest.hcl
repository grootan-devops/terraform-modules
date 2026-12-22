variables {
  application = "shop"
  environment = "dev"
  name        = "core"
}

mock_provider "aws" {
  override_data {
    target = data.aws_caller_identity.current
    values = {
      account_id = "111122223333"
    }
  }

  override_data {
    target = data.aws_organizations_organization.current
    values = {
      master_account_id             = "111122223333"
      aws_service_access_principals = ["iam.amazonaws.com"]
    }
  }

  mock_resource "aws_iam_outbound_web_identity_federation" {
    defaults = {
      issuer_identifier = "https://example.tokens.sts.global.api.aws"
    }
  }
}

run "defaults" {
  command = plan

  assert {
    condition     = aws_iam_account_password_policy.this[0].minimum_password_length == 14 && aws_iam_account_password_policy.this[0].require_lowercase_characters && aws_iam_account_password_policy.this[0].require_uppercase_characters && aws_iam_account_password_policy.this[0].require_numbers && aws_iam_account_password_policy.this[0].require_symbols && aws_iam_account_password_policy.this[0].password_reuse_prevention == 24 && aws_iam_account_password_policy.this[0].max_password_age == 0 && !aws_iam_account_password_policy.this[0].hard_expiry && aws_iam_account_password_policy.this[0].allow_users_to_change_password
    error_message = "The password policy must be strong by default."
  }

  assert {
    condition     = length(aws_iam_account_alias.this) + length(aws_iam_security_token_service_preferences.this) + length(aws_iam_outbound_web_identity_federation.this) + length(aws_iam_organizations_features.this) == 0 && length(data.aws_organizations_organization.current) == 0 && length(data.aws_caller_identity.current) == 0
    error_message = "Every other setting must be left alone, and neither the account nor the organization must be read."
  }
}

run "password_policy_fields" {
  command = plan

  variables {
    password_policy = { minimum_length = 20, require_lowercase = false, require_uppercase = false, require_numbers = false, require_symbols = false, reuse_prevention = 0, max_age_days = 90, admin_reset_when_expired = true, users_can_change = false }
  }

  assert {
    condition     = aws_iam_account_password_policy.this[0].minimum_password_length == 20 && !aws_iam_account_password_policy.this[0].require_lowercase_characters && !aws_iam_account_password_policy.this[0].require_uppercase_characters && !aws_iam_account_password_policy.this[0].require_numbers && !aws_iam_account_password_policy.this[0].require_symbols && aws_iam_account_password_policy.this[0].password_reuse_prevention == 0 && aws_iam_account_password_policy.this[0].max_password_age == 90 && aws_iam_account_password_policy.this[0].hard_expiry && !aws_iam_account_password_policy.this[0].allow_users_to_change_password
    error_message = "Every field must reach the policy."
  }
}

run "only_require_lowercase" {
  command = plan

  variables {
    password_policy = { require_uppercase = false, require_numbers = false, require_symbols = false }
  }

  assert {
    condition     = aws_iam_account_password_policy.this[0].require_lowercase_characters && !aws_iam_account_password_policy.this[0].require_uppercase_characters && !aws_iam_account_password_policy.this[0].require_numbers && !aws_iam_account_password_policy.this[0].require_symbols
    error_message = "require_lowercase must set only its own rule."
  }
}

run "only_require_uppercase" {
  command = plan

  variables {
    password_policy = { require_lowercase = false, require_numbers = false, require_symbols = false }
  }

  assert {
    condition     = aws_iam_account_password_policy.this[0].require_uppercase_characters && !aws_iam_account_password_policy.this[0].require_lowercase_characters && !aws_iam_account_password_policy.this[0].require_numbers && !aws_iam_account_password_policy.this[0].require_symbols
    error_message = "require_uppercase must set only its own rule."
  }
}

run "only_require_numbers" {
  command = plan

  variables {
    password_policy = { require_lowercase = false, require_uppercase = false, require_symbols = false }
  }

  assert {
    condition     = aws_iam_account_password_policy.this[0].require_numbers && !aws_iam_account_password_policy.this[0].require_lowercase_characters && !aws_iam_account_password_policy.this[0].require_uppercase_characters && !aws_iam_account_password_policy.this[0].require_symbols
    error_message = "require_numbers must set only its own rule."
  }
}

run "only_require_symbols" {
  command = plan

  variables {
    password_policy = { require_lowercase = false, require_uppercase = false, require_numbers = false }
  }

  assert {
    condition     = aws_iam_account_password_policy.this[0].require_symbols && !aws_iam_account_password_policy.this[0].require_lowercase_characters && !aws_iam_account_password_policy.this[0].require_uppercase_characters && !aws_iam_account_password_policy.this[0].require_numbers
    error_message = "require_symbols must set only its own rule."
  }
}

run "password_policy_low_limits" {
  command = plan

  variables {
    password_policy = { minimum_length = 6, max_age_days = 1, reuse_prevention = 1 }
  }

  assert {
    condition     = aws_iam_account_password_policy.this[0].minimum_password_length == 6 && aws_iam_account_password_policy.this[0].max_password_age == 1
    error_message = "The lowest values must be accepted."
  }
}

run "password_policy_high_limits" {
  command = plan

  variables {
    password_policy = { minimum_length = 128, max_age_days = 1095, reuse_prevention = 24 }
  }

  assert {
    condition     = aws_iam_account_password_policy.this[0].minimum_password_length == 128 && aws_iam_account_password_policy.this[0].max_password_age == 1095
    error_message = "The highest values must be accepted."
  }
}

run "password_policy_too_short" {
  command = plan

  variables {
    password_policy = { minimum_length = 5 }
  }

  expect_failures = [var.password_policy]
}

run "password_policy_too_long" {
  command = plan

  variables {
    password_policy = { minimum_length = 129 }
  }

  expect_failures = [var.password_policy]
}

run "password_policy_fraction_length" {
  command = plan

  variables {
    password_policy = { minimum_length = 14.5 }
  }

  expect_failures = [var.password_policy]
}

run "password_policy_reuse_negative" {
  command = plan

  variables {
    password_policy = { reuse_prevention = -1 }
  }

  expect_failures = [var.password_policy]
}

run "password_policy_reuse_too_high" {
  command = plan

  variables {
    password_policy = { reuse_prevention = 25 }
  }

  expect_failures = [var.password_policy]
}

run "password_policy_reuse_fraction" {
  command = plan

  variables {
    password_policy = { reuse_prevention = 1.5 }
  }

  expect_failures = [var.password_policy]
}

run "password_policy_age_zero" {
  command = plan

  variables {
    password_policy = { max_age_days = 0 }
  }

  expect_failures = [var.password_policy]
}

run "password_policy_age_too_high" {
  command = plan

  variables {
    password_policy = { max_age_days = 1096 }
  }

  expect_failures = [var.password_policy]
}

run "password_policy_age_fraction" {
  command = plan

  variables {
    password_policy = { max_age_days = 1.5 }
  }

  expect_failures = [var.password_policy]
}

run "password_policy_reset_without_age" {
  command = plan

  variables {
    password_policy = { admin_reset_when_expired = true }
  }

  expect_failures = [var.password_policy]
}

run "account_alias_default" {
  command = plan

  variables {
    account_alias = { enabled = true }
  }

  assert {
    condition     = aws_iam_account_alias.this[0].account_alias == "shop-dev-core"
    error_message = "The default alias must be the full name."
  }
}

run "account_alias_name" {
  command = plan

  variables {
    account_alias = { enabled = true, name = "grootan-prod" }
  }

  assert {
    condition     = aws_iam_account_alias.this[0].account_alias == "grootan-prod"
    error_message = "The given alias must be used."
  }
}

run "account_alias_limits" {
  command = plan

  variables {
    account_alias = { enabled = true, name = replace(format("%63s", ""), " ", "a") }
  }

  assert {
    condition     = length(aws_iam_account_alias.this[0].account_alias) == 63
    error_message = "63 characters must be accepted."
  }
}

run "account_alias_shortest" {
  command = plan

  variables {
    account_alias = { enabled = true, name = "abc" }
  }

  assert {
    condition     = aws_iam_account_alias.this[0].account_alias == "abc"
    error_message = "3 characters must be accepted."
  }
}

run "account_alias_name_but_off" {
  command = plan

  variables {
    account_alias = { name = "grootan" }
  }

  expect_failures = [var.account_alias]
}

run "account_alias_too_short" {
  command = plan

  variables {
    account_alias = { enabled = true, name = "ab" }
  }

  expect_failures = [var.account_alias]
}

run "account_alias_too_long" {
  command = plan

  variables {
    account_alias = { enabled = true, name = replace(format("%64s", ""), " ", "a") }
  }

  expect_failures = [var.account_alias]
}

run "account_alias_upper_case" {
  command = plan

  variables {
    account_alias = { enabled = true, name = "Grootan" }
  }

  expect_failures = [var.account_alias]
}

run "account_alias_double_hyphen" {
  command = plan

  variables {
    account_alias = { enabled = true, name = "a--b" }
  }

  expect_failures = [var.account_alias]
}

run "account_alias_leading_hyphen" {
  command = plan

  variables {
    account_alias = { enabled = true, name = "-abc" }
  }

  expect_failures = [var.account_alias]
}

run "account_alias_trailing_hyphen" {
  command = plan

  variables {
    account_alias = { enabled = true, name = "abc-" }
  }

  expect_failures = [var.account_alias]
}

run "account_alias_twelve_digits" {
  command = plan

  variables {
    account_alias = { enabled = true, name = "111122223333" }
  }

  expect_failures = [var.account_alias]
}

run "account_alias_bad_default" {
  command = plan

  variables {
    name          = "Core"
    account_alias = { enabled = true }
  }

  expect_failures = [var.account_alias]
}

run "sts_v1token" {
  command = plan

  variables {
    sts_token_version = "v1Token"
  }

  assert {
    condition     = aws_iam_security_token_service_preferences.this[0].global_endpoint_token_version == "v1Token"
    error_message = "The version must reach STS."
  }
}

run "sts_v2token" {
  command = plan

  variables {
    sts_token_version = "v2Token"
  }

  assert {
    condition     = aws_iam_security_token_service_preferences.this[0].global_endpoint_token_version == "v2Token"
    error_message = "The version must reach STS."
  }
}

run "sts_token_version_unknown" {
  command = plan

  variables {
    sts_token_version = "v3Token"
  }

  expect_failures = [var.sts_token_version]
}

run "organization_features" {
  command = plan

  variables {
    organization_features = ["RootCredentialsManagement", "RootSessions"]
  }

  assert {
    condition     = aws_iam_organizations_features.this[0].enabled_features == toset(["RootCredentialsManagement", "RootSessions"])
    error_message = "Both features must be on."
  }
}

run "organization_features_unknown" {
  command = plan

  variables {
    organization_features = ["RootEverything"]
  }

  expect_failures = [var.organization_features]
}

run "organization_features_null_value" {
  command = plan

  variables {
    organization_features = [null]
  }

  expect_failures = [var.organization_features]
}

run "organization_features_member_account" {
  command = plan

  override_data {
    target = data.aws_organizations_organization.current
    values = { master_account_id = "444455556666", aws_service_access_principals = ["iam.amazonaws.com"] }
  }

  variables {
    organization_features = ["RootSessions"]
  }

  expect_failures = [aws_iam_organizations_features.this]
}

run "organization_features_no_trusted_access" {
  command = plan

  override_data {
    target = data.aws_organizations_organization.current
    values = { master_account_id = "111122223333", aws_service_access_principals = ["sso.amazonaws.com"] }
  }

  variables {
    organization_features = ["RootSessions"]
  }

  expect_failures = [aws_iam_organizations_features.this]
}

run "all_on" {
  state_key = "toggle"
  command   = apply

  variables {
    account_alias               = { enabled = true }
    sts_token_version           = "v2Token"
    outbound_federation_enabled = true
    organization_features       = ["RootSessions"]
  }

  assert {
    condition     = output.outbound_federation_issuer_url == "https://example.tokens.sts.global.api.aws"
    error_message = "The output must give the issuer."
  }

  assert {
    condition     = length(aws_iam_account_alias.this) + length(aws_iam_security_token_service_preferences.this) + length(aws_iam_outbound_web_identity_federation.this) + length(aws_iam_organizations_features.this) == 4
    error_message = "Every setting must be managed."
  }
}

run "all_off" {
  state_key = "toggle"
  command   = apply

  variables {
    password_policy = { enabled = false }
  }

  assert {
    condition     = length(aws_iam_account_alias.this) + length(aws_iam_security_token_service_preferences.this) + length(aws_iam_outbound_web_identity_federation.this) + length(aws_iam_organizations_features.this) + length(aws_iam_account_password_policy.this) == 0 && output.outbound_federation_issuer_url == null
    error_message = "Every setting must be released on the same state."
  }
}

run "null_inputs" {
  command = plan

  variables {
    account_alias               = null
    password_policy             = null
    sts_token_version           = null
    outbound_federation_enabled = null
    organization_features       = null
  }

  assert {
    condition     = aws_iam_account_password_policy.this[0].minimum_password_length == 14 && aws_iam_account_password_policy.this[0].require_lowercase_characters && aws_iam_account_password_policy.this[0].require_uppercase_characters && aws_iam_account_password_policy.this[0].require_numbers && aws_iam_account_password_policy.this[0].require_symbols && aws_iam_account_password_policy.this[0].password_reuse_prevention == 24 && aws_iam_account_password_policy.this[0].max_password_age == 0 && !aws_iam_account_password_policy.this[0].hard_expiry && aws_iam_account_password_policy.this[0].allow_users_to_change_password && length(aws_iam_account_alias.this) + length(aws_iam_security_token_service_preferences.this) + length(aws_iam_outbound_web_identity_federation.this) + length(aws_iam_organizations_features.this) == 0
    error_message = "Null must mean the default."
  }
}

run "null_object_fields" {
  command = plan

  variables {
    account_alias   = { enabled = null, name = null }
    password_policy = { enabled = null, minimum_length = null, require_lowercase = null, require_uppercase = null, require_numbers = null, require_symbols = null, reuse_prevention = null, max_age_days = null, admin_reset_when_expired = null, users_can_change = null }
  }

  assert {
    condition     = aws_iam_account_password_policy.this[0].minimum_password_length == 14 && aws_iam_account_password_policy.this[0].require_lowercase_characters && aws_iam_account_password_policy.this[0].require_uppercase_characters && aws_iam_account_password_policy.this[0].require_numbers && aws_iam_account_password_policy.this[0].require_symbols && aws_iam_account_password_policy.this[0].password_reuse_prevention == 24 && aws_iam_account_password_policy.this[0].max_password_age == 0 && !aws_iam_account_password_policy.this[0].hard_expiry && aws_iam_account_password_policy.this[0].allow_users_to_change_password
    error_message = "A null field must take its default."
  }
}

run "environment_unknown" {
  command = plan

  variables {
    environment = "qa"
  }

  expect_failures = [var.environment]
}

run "application_empty" {
  command = plan

  variables {
    application = ""
  }

  expect_failures = [var.application]
}

run "application_space" {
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

run "name_space" {
  command = plan

  variables {
    name = "a b"
  }

  expect_failures = [var.name]
}
