variables {
  application = "shop"
  environment = "dev"
  name        = "worker"
}

mock_provider "aws" {
  override_data {
    target = data.aws_partition.current
    values = {
      partition = "aws"
    }
  }

  mock_resource "aws_iam_user" {
    defaults = {
      id  = "shop-dev-worker"
      arn = "arn:aws:iam::111122223333:user/shop-dev-worker"
    }
  }

  mock_resource "aws_iam_user_login_profile" {
    defaults = {
      encrypted_password = "ZW5jcnlwdGVk"
    }
  }

  mock_resource "aws_iam_user_ssh_key" {
    defaults = {
      ssh_public_key_id = "APKAEXAMPLE"
    }
  }
}

run "defaults" {
  command = plan

  assert {
    condition     = aws_iam_user.this.name == "shop-dev-worker" && aws_iam_user.this.path == "/" && aws_iam_user.this.permissions_boundary == null && !aws_iam_user.this.force_destroy
    error_message = "Name and settings must be the defaults."
  }

  assert {
    condition     = aws_iam_user.this.tags == tomap({ Application = "shop", Environment = "dev", Name = "shop-dev-worker", ManagedBy = "Terraform" })
    error_message = "The user must carry the four governance tags."
  }

  assert {
    condition     = length(aws_iam_user_policy.this) + length(aws_iam_user_policy_attachment.this) + length(aws_iam_user_policies_exclusive.this) + length(aws_iam_user_policy_attachments_exclusive.this) + length(aws_iam_user_group_membership.this) + length(aws_iam_user_login_profile.this) + length(aws_iam_service_specific_credential.this) + length(aws_iam_user_ssh_key.this) + length(aws_iam_signing_certificate.this) == 2
    error_message = "By default a user must have only the two guards: no permissions, groups or credentials."
  }
}

run "environment_staging" {
  command = plan

  variables {
    environment = "staging"
  }

  assert {
    condition     = aws_iam_user.this.name == "shop-staging-worker" && aws_iam_user.this.path == "/"
    error_message = "The environment must only change the name."
  }
}

run "environment_prod" {
  command = plan

  variables {
    environment = "prod"
  }

  assert {
    condition     = aws_iam_user.this.name == "shop-prod-worker" && aws_iam_user.this.path == "/"
    error_message = "The environment must only change the name."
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
    application = "my shop"
  }

  expect_failures = [var.application]
}

run "application_slash" {
  command = plan

  variables {
    application = "a/b"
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
    name = "my shop"
  }

  expect_failures = [var.name]
}

run "name_slash" {
  command = plan

  variables {
    name = "a/b"
  }

  expect_failures = [var.name]
}

run "name_at_limit" {
  command = plan

  variables {
    name = replace(format("%55s", ""), " ", "x")
  }

  assert {
    condition     = length(aws_iam_user.this.name) == 64 && aws_iam_user.this.name == "shop-dev-${replace(format("%55s", ""), " ", "x")}"
    error_message = "64 characters must not be shortened."
  }
}

run "name_shortened" {
  command = plan

  variables {
    name = replace(format("%56s", ""), " ", "x")
  }

  assert {
    condition     = length(aws_iam_user.this.name) == 64 && aws_iam_user.this.name == "${substr("shop-dev-${replace(format("%56s", ""), " ", "x")}", 0, 58)}-${substr(md5("shop-dev-${replace(format("%56s", ""), " ", "x")}"), 0, 5)}"
    error_message = "A longer name must be cut to 58 characters plus a hash."
  }
}

run "rendered_name_at_limit" {
  command = plan

  variables {
    name = replace(format("%247s", ""), " ", "x")
  }

  assert {
    condition     = length(aws_iam_user.this.name) == 64
    error_message = "A 256-character full name must be accepted."
  }
}

run "name_rendered_too_long" {
  command = plan

  variables {
    name = replace(format("%248s", ""), " ", "x")
  }

  expect_failures = [var.name]
}

run "tags_merge" {
  command = plan

  variables {
    tags = { Team = "payments", Name = "other" }
  }

  assert {
    condition     = aws_iam_user.this.tags["Team"] == "payments" && aws_iam_user.this.tags["Name"] == "shop-dev-worker" && length(aws_iam_user.this.tags) == 5
    error_message = "Caller tags must be kept and governance tags must win."
  }
}

run "tags_at_limit" {
  command = plan

  variables {
    tags = { for i in range(46) : "key${i}" => "value" }
  }

  assert {
    condition     = length(aws_iam_user.this.tags) == 50
    error_message = "46 caller tags must be accepted."
  }
}

run "tags_too_many" {
  command = plan

  variables {
    tags = { for i in range(47) : "key${i}" => "value" }
  }

  expect_failures = [var.tags]
}

run "tags_bad_key" {
  command = plan

  variables {
    tags = { "bad*key" = "v" }
  }

  expect_failures = [var.tags]
}

run "tags_aws_prefix" {
  command = plan

  variables {
    tags = { "AWS:owner" = "v" }
  }

  expect_failures = [var.tags]
}

run "tags_case_duplicate" {
  command = plan

  variables {
    tags = { team = "a", Team = "b" }
  }

  expect_failures = [var.tags]
}

run "tags_governance_case" {
  command = plan

  variables {
    tags = { managedby = "v" }
  }

  expect_failures = [var.tags]
}

run "tags_long_value" {
  command = plan

  variables {
    tags = { Team = replace(format("%257s", ""), " ", "v") }
  }

  expect_failures = [var.tags]
}

run "path_at_limit" {
  command = plan

  variables {
    path = "/${replace(format("%510s", ""), " ", "p")}/"
  }

  assert {
    condition     = length(aws_iam_user.this.path) == 512
    error_message = "512 characters must be accepted."
  }
}

run "path_no_slashes" {
  command = plan

  variables {
    path = "app"
  }

  expect_failures = [var.path]
}

run "path_no_trailing_slash" {
  command = plan

  variables {
    path = "/app"
  }

  expect_failures = [var.path]
}

run "path_too_long" {
  command = plan

  variables {
    path = "/${replace(format("%511s", ""), " ", "p")}/"
  }

  expect_failures = [var.path]
}

run "inline_policy_statements" {
  command = plan

  variables {
    inline_policies = {
      orders = {
        statements = {
          Read = {
            actions   = ["s3:GetObject"]
            resources = ["arn:aws:s3:::orders/*"]
            conditions = [
              { test = "StringEquals", variable = "aws:SourceVpce", values = ["vpce-1a2b3c4d"] },
              { test = "StringEquals", variable = "aws:ResourceAccount", values = ["111122223333"] },
              { test = "Bool", variable = "aws:SecureTransport", values = ["true"] },
            ]
          }
          DenyDelete = { effect = "Deny", actions = ["s3:Delete*"], resources = ["*"] }
        }
      }
    }
  }

  assert {
    condition = aws_iam_user_policy.this["orders"].policy == jsonencode({
      Version = "2012-10-17"
      Statement = [
        { Sid = "DenyDelete", Effect = "Deny", Action = ["s3:Delete*"], Resource = ["*"] },
        {
          Sid      = "Read"
          Effect   = "Allow"
          Action   = ["s3:GetObject"]
          Resource = ["arn:aws:s3:::orders/*"]
          Condition = {
            StringEquals = { "aws:SourceVpce" = ["vpce-1a2b3c4d"], "aws:ResourceAccount" = ["111122223333"] }
            Bool         = { "aws:SecureTransport" = ["true"] }
          }
        },
      ]
    })
    error_message = "statements must become this policy document."
  }

  assert {
    condition     = aws_iam_user_policy.this["orders"].name == "orders" && aws_iam_user_policy.this["orders"].user == "shop-dev-worker"
    error_message = "The policy must be on the user, named after its key."
  }
}

run "inline_policy_json" {
  command = plan

  variables {
    inline_policies = { raw = { json = "{\"Version\":\"2012-10-17\",\"Statement\":[]}" } }
  }

  assert {
    condition     = aws_iam_user_policy.this["raw"].policy == "{\"Version\":\"2012-10-17\",\"Statement\":[]}"
    error_message = "json must pass unchanged."
  }
}

run "inline_size_at_limit" {
  command = plan

  variables {
    inline_policies = {
      a = { statements = { Read = { actions = ["s3:GetObject"], resources = ["arn:aws:s3:::${replace(format("%899s", ""), " ", "b")}"] } } }
      b = { statements = { Read = { actions = ["s3:GetObject"], resources = ["arn:aws:s3:::${replace(format("%899s", ""), " ", "b")}"] } } }
    }
  }

  assert {
    condition     = sum([for policy in aws_iam_user_policy.this : length(policy.policy)]) == 2048
    error_message = "2048 characters together must be accepted."
  }
}

run "inline_size_too_large" {
  command = plan

  variables {
    inline_policies = {
      a = { statements = { Read = { actions = ["s3:GetObject"], resources = ["arn:aws:s3:::${replace(format("%899s", ""), " ", "b")}"] } } }
      b = { statements = { Read = { actions = ["s3:GetObject"], resources = ["arn:aws:s3:::${replace(format("%900s", ""), " ", "b")}"] } } }
    }
  }

  expect_failures = [aws_iam_user_policy.this]
}

run "white_space_not_counted" {
  command = plan

  variables {
    inline_policies = { a = { json = "{\"Version\":\"2012-10-17\",${format("%14000s", "")}\"Statement\":[]}" } }
  }

  assert {
    condition     = length(aws_iam_user_policy.this) == 1
    error_message = "IAM does not count white space."
  }
}

run "attached_and_kept" {
  command = plan

  variables {
    inline_policies          = { read = { statements = { Read = { actions = ["s3:GetObject"], resources = ["*"] } } } }
    managed_policy_arns      = { read_only = "arn:aws:iam::aws:policy/ReadOnlyAccess" }
    keep_inline_policy_names = ["scanner"]
    keep_policy_arns         = ["arn:aws:iam::111122223333:policy/scanner"]
  }

  assert {
    condition     = aws_iam_user_policy_attachment.this["read_only"].policy_arn == "arn:aws:iam::aws:policy/ReadOnlyAccess" && aws_iam_user_policy_attachment.this["read_only"].user == "shop-dev-worker" && length(aws_iam_user_policy_attachment.this) == 1
    error_message = "Only the listed policy must be attached."
  }

  assert {
    condition     = aws_iam_user_policies_exclusive.this[0].policy_names == toset(["read", "scanner"]) && aws_iam_user_policies_exclusive.this[0].user_name == "shop-dev-worker"
    error_message = "The inline guard must list own and kept names."
  }

  assert {
    condition     = aws_iam_user_policy_attachments_exclusive.this[0].policy_arns == toset(["arn:aws:iam::aws:policy/ReadOnlyAccess", "arn:aws:iam::111122223333:policy/scanner"]) && aws_iam_user_policy_attachments_exclusive.this[0].user_name == "shop-dev-worker"
    error_message = "The attachment guard must list own and kept ARNs."
  }
}

run "inline_guard_off" {
  command = plan

  variables {
    remove_unlisted_inline_policies = false
  }

  assert {
    condition     = length(aws_iam_user_policies_exclusive.this) == 0 && length(aws_iam_user_policy_attachments_exclusive.this) == 1
    error_message = "Only the inline guard must be off."
  }
}

run "attachment_guard_off" {
  command = plan

  variables {
    remove_unlisted_policy_attachments = false
  }

  assert {
    condition     = length(aws_iam_user_policies_exclusive.this) == 1 && length(aws_iam_user_policy_attachments_exclusive.this) == 0
    error_message = "Only the attachment guard must be off."
  }
}

run "attachments_at_limit" {
  command = plan

  variables {
    managed_policy_arns = { for i in range(19) : "p${i}" => "arn:aws:iam::111122223333:policy/p${i}" }
    keep_policy_arns    = ["arn:aws:iam::aws:policy/ReadOnlyAccess", "arn:aws:iam::111122223333:policy/p0"]
  }

  assert {
    condition     = length(aws_iam_user_policy_attachments_exclusive.this[0].policy_arns) == 20
    error_message = "20 different policies must be accepted."
  }
}

run "attachments_too_many" {
  command = plan

  variables {
    managed_policy_arns = { for i in range(20) : "p${i}" => "arn:aws:iam::111122223333:policy/p${i}" }
    keep_policy_arns    = ["arn:aws:iam::aws:policy/ReadOnlyAccess"]
  }

  expect_failures = [var.keep_policy_arns]
}

run "inline_policies_null_entry" {
  command = plan

  variables {
    inline_policies = { x = null }
  }

  expect_failures = [var.inline_policies]
}

run "inline_policies_bad_key" {
  command = plan

  variables {
    inline_policies = { "bad key" = { json = "{}" } }
  }

  expect_failures = [var.inline_policies]
}

run "inline_policies_not_json" {
  command = plan

  variables {
    inline_policies = { x = { json = "Version: 1" } }
  }

  expect_failures = [var.inline_policies]
}

run "inline_policies_neither" {
  command = plan

  variables {
    inline_policies = { x = {} }
  }

  expect_failures = [var.inline_policies]
}

run "inline_policies_both" {
  command = plan

  variables {
    inline_policies = { x = { json = "{}", statements = { Read = { actions = ["s3:GetObject"], resources = ["*"] } } } }
  }

  expect_failures = [var.inline_policies]
}

run "inline_policies_bad_sid" {
  command = plan

  variables {
    inline_policies = { x = { statements = { "read-orders" = { actions = ["s3:GetObject"], resources = ["*"] } } } }
  }

  expect_failures = [var.inline_policies]
}

run "inline_policies_bad_effect" {
  command = plan

  variables {
    inline_policies = { x = { statements = { Read = { effect = "allow", actions = ["s3:GetObject"], resources = ["*"] } } } }
  }

  expect_failures = [var.inline_policies]
}

run "inline_policies_no_actions" {
  command = plan

  variables {
    inline_policies = { x = { statements = { Read = { actions = [], resources = ["*"] } } } }
  }

  expect_failures = [var.inline_policies]
}

run "inline_policies_allow_wildcard" {
  command = plan

  variables {
    inline_policies = { x = { statements = { Read = { actions = ["s3:*"], resources = ["*"] } } } }
  }

  expect_failures = [var.inline_policies]
}

run "inline_policies_no_resources" {
  command = plan

  variables {
    inline_policies = { x = { statements = { Read = { actions = ["s3:GetObject"], resources = [] } } } }
  }

  expect_failures = [var.inline_policies]
}

run "inline_policies_bad_resource" {
  command = plan

  variables {
    inline_policies = { x = { statements = { Read = { actions = ["s3:GetObject"], resources = ["orders"] } } } }
  }

  expect_failures = [var.inline_policies]
}

run "inline_policies_condition_no_values" {
  command = plan

  variables {
    inline_policies = { x = { statements = { Read = { actions = ["s3:GetObject"], resources = ["*"], conditions = [{ test = "Bool", variable = "aws:SecureTransport", values = [] }] } } } }
  }

  expect_failures = [var.inline_policies]
}

run "inline_policies_condition_twice" {
  command = plan

  variables {
    inline_policies = { x = { statements = { Read = { actions = ["s3:GetObject"], resources = ["*"], conditions = [{ test = "StringEquals", variable = "aws:SourceVpce", values = ["a"] }, { test = "StringEquals", variable = "AWS:sourcevpce", values = ["a"] }] } } } }
  }

  expect_failures = [var.inline_policies]
}

run "managed_policy_arns_bad_key" {
  command = plan

  variables {
    managed_policy_arns = { ReadOnly = "arn:aws:iam::aws:policy/ReadOnlyAccess" }
  }

  expect_failures = [var.managed_policy_arns]
}

run "managed_policy_arns_null_arn" {
  command = plan

  variables {
    managed_policy_arns = { read_only = null }
  }

  expect_failures = [var.managed_policy_arns]
}

run "managed_policy_arns_not_policy" {
  command = plan

  variables {
    managed_policy_arns = { read_only = "arn:aws:iam::111122223333:role/app" }
  }

  expect_failures = [var.managed_policy_arns]
}

run "managed_policy_arns_duplicate" {
  command = plan

  variables {
    managed_policy_arns = { a = "arn:aws:iam::aws:policy/ReadOnlyAccess", b = "arn:aws:iam::aws:policy/ReadOnlyAccess" }
  }

  expect_failures = [var.managed_policy_arns]
}

run "keep_inline_policy_names_bad_name" {
  command = plan

  variables {
    keep_inline_policy_names = ["bad name"]
  }

  expect_failures = [var.keep_inline_policy_names]
}

run "keep_inline_policy_names_guard_off" {
  command = plan

  variables {
    remove_unlisted_inline_policies = false
    keep_inline_policy_names        = ["scanner"]
  }

  expect_failures = [var.keep_inline_policy_names]
}

run "keep_policy_arns_bad_arn" {
  command = plan

  variables {
    keep_policy_arns = ["ReadOnlyAccess"]
  }

  expect_failures = [var.keep_policy_arns]
}

run "keep_policy_arns_guard_off" {
  command = plan

  variables {
    remove_unlisted_policy_attachments = false
    keep_policy_arns                   = ["arn:aws:iam::aws:policy/ReadOnlyAccess"]
  }

  expect_failures = [var.keep_policy_arns]
}

run "managed_policy_other_partition" {
  command = plan

  variables {
    managed_policy_arns = { read_only = "arn:aws-cn:iam::aws:policy/ReadOnlyAccess" }
  }

  expect_failures = [aws_iam_user_policy_attachment.this]
}

run "keep_policy_other_partition" {
  command = plan

  variables {
    keep_policy_arns = ["arn:aws-cn:iam::aws:policy/ReadOnlyAccess"]
  }

  expect_failures = [aws_iam_user_policy_attachments_exclusive.this]
}

run "user_settings" {
  command = plan

  variables {
    path                     = "/tools/"
    permissions_boundary_arn = "arn:aws:iam::111122223333:policy/boundary"
    force_destroy            = true
  }

  assert {
    condition     = aws_iam_user.this.path == "/tools/" && aws_iam_user.this.permissions_boundary == "arn:aws:iam::111122223333:policy/boundary" && aws_iam_user.this.force_destroy
    error_message = "The settings must reach the user."
  }
}

run "permissions_boundary_arn_not_policy" {
  command = plan

  variables {
    permissions_boundary_arn = "arn:aws:iam::111122223333:role/x"
  }

  expect_failures = [var.permissions_boundary_arn]
}

run "boundary_other_partition" {
  command = plan

  variables {
    permissions_boundary_arn = "arn:aws-cn:iam::111122223333:policy/boundary"
  }

  expect_failures = [aws_iam_user.this]
}

run "groups" {
  command = plan

  variables {
    groups = ["developers", "billing"]
  }

  assert {
    condition     = aws_iam_user_group_membership.this[0].groups == toset(["billing", "developers"]) && aws_iam_user_group_membership.this[0].user == "shop-dev-worker"
    error_message = "The user must be in both groups."
  }
}

run "groups_at_limit" {
  command = plan

  variables {
    groups = [for i in range(10) : "g${i}"]
  }

  assert {
    condition     = length(aws_iam_user_group_membership.this[0].groups) == 10
    error_message = "10 groups must be accepted."
  }
}

run "groups_too_many" {
  command = plan

  variables {
    groups = [for i in range(11) : "g${i}"]
  }

  expect_failures = [var.groups]
}

run "groups_arn" {
  command = plan

  variables {
    groups = ["arn:aws:iam::111122223333:group/x"]
  }

  expect_failures = [var.groups]
}

run "groups_null_name" {
  command = plan

  variables {
    groups = [null]
  }

  expect_failures = [var.groups]
}

run "login_profile" {
  command = plan

  variables {
    login_profile = { pgp_key = "keybase:jane" }
  }

  assert {
    condition     = aws_iam_user_login_profile.this[0].user == "shop-dev-worker" && aws_iam_user_login_profile.this[0].pgp_key == "keybase:jane" && aws_iam_user_login_profile.this[0].password_length == 20 && aws_iam_user_login_profile.this[0].password_reset_required
    error_message = "The password must be encrypted, 20 characters long and changed at first sign-in."
  }
}

run "login_profile_settings" {
  command = plan

  variables {
    login_profile = { pgp_key = replace(format("%200s", ""), " ", "A"), password_length = 14, password_reset_required = false }
  }

  assert {
    condition     = aws_iam_user_login_profile.this[0].password_length == 14 && !aws_iam_user_login_profile.this[0].password_reset_required
    error_message = "The settings must reach the login profile."
  }
}

run "password_length_at_limit" {
  command = plan

  variables {
    login_profile = { pgp_key = "keybase:jane", password_length = 128 }
  }

  assert {
    condition     = aws_iam_user_login_profile.this[0].password_length == 128
    error_message = "128 must be accepted."
  }
}

run "login_profile_null_key" {
  command = plan

  variables {
    login_profile = { pgp_key = null }
  }

  expect_failures = [var.login_profile]
}

run "login_profile_empty_key" {
  command = plan

  variables {
    login_profile = { pgp_key = "" }
  }

  expect_failures = [var.login_profile]
}

run "login_profile_armored_key" {
  command = plan

  variables {
    login_profile = { pgp_key = "-----BEGIN PGP PUBLIC KEY BLOCK-----" }
  }

  expect_failures = [var.login_profile]
}

run "login_profile_short_password" {
  command = plan

  variables {
    login_profile = { pgp_key = "keybase:jane", password_length = 13 }
  }

  expect_failures = [var.login_profile]
}

run "login_profile_long_password" {
  command = plan

  variables {
    login_profile = { pgp_key = "keybase:jane", password_length = 129 }
  }

  expect_failures = [var.login_profile]
}

run "login_profile_fraction" {
  command = plan

  variables {
    login_profile = { pgp_key = "keybase:jane", password_length = 20.5 }
  }

  expect_failures = [var.login_profile]
}

run "service_credentials" {
  command = plan

  variables {
    service_credentials = {
      bedrock = { service_name = "bedrock.amazonaws.com", expires_in_days = 30 }
      git     = { service_name = "codecommit.amazonaws.com" }
      git-old = { service_name = "codecommit.amazonaws.com", active = false }
    }
  }

  assert {
    condition     = aws_iam_service_specific_credential.this["bedrock"].credential_age_days == 30 && aws_iam_service_specific_credential.this["bedrock"].service_name == "bedrock.amazonaws.com" && aws_iam_service_specific_credential.this["bedrock"].user_name == "shop-dev-worker" && aws_iam_service_specific_credential.this["bedrock"].status == "Active"
    error_message = "An API key must be active and expire."
  }

  assert {
    condition     = aws_iam_service_specific_credential.this["git"].credential_age_days == null && aws_iam_service_specific_credential.this["git-old"].status == "Inactive"
    error_message = "A password must have no expiry, and active = false must switch it off."
  }
}

run "api_key_aws_external_anthropic" {
  command = plan

  variables {
    service_credentials = { x = { service_name = "aws-external-anthropic.amazonaws.com", expires_in_days = 36600 } }
  }

  assert {
    condition     = aws_iam_service_specific_credential.this["x"].credential_age_days == 36600
    error_message = "36600 days must be accepted."
  }
}

run "service_credentials_no_expiry_aws_external_anthropic" {
  command = plan

  variables {
    service_credentials = { x = { service_name = "aws-external-anthropic.amazonaws.com" } }
  }

  expect_failures = [var.service_credentials]
}

run "api_key_bedrock" {
  command = plan

  variables {
    service_credentials = { x = { service_name = "bedrock.amazonaws.com", expires_in_days = 36600 } }
  }

  assert {
    condition     = aws_iam_service_specific_credential.this["x"].credential_age_days == 36600
    error_message = "36600 days must be accepted."
  }
}

run "service_credentials_no_expiry_bedrock" {
  command = plan

  variables {
    service_credentials = { x = { service_name = "bedrock.amazonaws.com" } }
  }

  expect_failures = [var.service_credentials]
}

run "api_key_cloudwatch" {
  command = plan

  variables {
    service_credentials = { x = { service_name = "cloudwatch.amazonaws.com", expires_in_days = 36600 } }
  }

  assert {
    condition     = aws_iam_service_specific_credential.this["x"].credential_age_days == 36600
    error_message = "36600 days must be accepted."
  }
}

run "service_credentials_no_expiry_cloudwatch" {
  command = plan

  variables {
    service_credentials = { x = { service_name = "cloudwatch.amazonaws.com" } }
  }

  expect_failures = [var.service_credentials]
}

run "api_key_logs" {
  command = plan

  variables {
    service_credentials = { x = { service_name = "logs.amazonaws.com", expires_in_days = 36600 } }
  }

  assert {
    condition     = aws_iam_service_specific_credential.this["x"].credential_age_days == 36600
    error_message = "36600 days must be accepted."
  }
}

run "service_credentials_no_expiry_logs" {
  command = plan

  variables {
    service_credentials = { x = { service_name = "logs.amazonaws.com" } }
  }

  expect_failures = [var.service_credentials]
}

run "service_credentials_null_entry" {
  command = plan

  variables {
    service_credentials = { x = null }
  }

  expect_failures = [var.service_credentials]
}

run "service_credentials_bad_key" {
  command = plan

  variables {
    service_credentials = { Bad = { service_name = "codecommit.amazonaws.com" } }
  }

  expect_failures = [var.service_credentials]
}

run "service_credentials_null_service" {
  command = plan

  variables {
    service_credentials = { x = { service_name = null } }
  }

  expect_failures = [var.service_credentials]
}

run "service_credentials_unknown_service" {
  command = plan

  variables {
    service_credentials = { x = { service_name = "s3.amazonaws.com" } }
  }

  expect_failures = [var.service_credentials]
}

run "service_credentials_zero_days" {
  command = plan

  variables {
    service_credentials = { x = { service_name = "bedrock.amazonaws.com", expires_in_days = 0 } }
  }

  expect_failures = [var.service_credentials]
}

run "service_credentials_fraction_days" {
  command = plan

  variables {
    service_credentials = { x = { service_name = "bedrock.amazonaws.com", expires_in_days = 1.5 } }
  }

  expect_failures = [var.service_credentials]
}

run "service_credentials_too_many_days" {
  command = plan

  variables {
    service_credentials = { x = { service_name = "bedrock.amazonaws.com", expires_in_days = 36601 } }
  }

  expect_failures = [var.service_credentials]
}

run "service_credentials_password_expiry" {
  command = plan

  variables {
    service_credentials = { x = { service_name = "cassandra.amazonaws.com", expires_in_days = 30 } }
  }

  expect_failures = [var.service_credentials]
}

run "service_credentials_three_per_service" {
  command = plan

  variables {
    service_credentials = { for i in range(3) : "c${i}" => { service_name = "codecommit.amazonaws.com" } }
  }

  expect_failures = [var.service_credentials]
}

run "ssh_public_keys" {
  command = plan

  variables {
    ssh_public_keys = {
      laptop = { public_key = "ssh-rsa ${replace(format("%372s", ""), " ", "A")} jane@example.com" }
      old    = { public_key = "-----BEGIN PUBLIC KEY-----\nMIIB\n-----END PUBLIC KEY-----\n", active = false }
    }
  }

  assert {
    condition     = aws_iam_user_ssh_key.this["laptop"].encoding == "SSH" && aws_iam_user_ssh_key.this["laptop"].status == "Active" && aws_iam_user_ssh_key.this["laptop"].username == "shop-dev-worker" && startswith(aws_iam_user_ssh_key.this["laptop"].public_key, "ssh-rsa ")
    error_message = "An ssh-rsa key must use the SSH encoding."
  }

  assert {
    condition     = aws_iam_user_ssh_key.this["old"].encoding == "PEM" && aws_iam_user_ssh_key.this["old"].status == "Inactive"
    error_message = "A PEM key must use the PEM encoding, and active = false must switch it off."
  }
}

run "ssh_public_keys_at_limit" {
  command = plan

  variables {
    ssh_public_keys = { for i in range(5) : "k${i}" => { public_key = "-----BEGIN PUBLIC KEY-----\nMIIB\n-----END PUBLIC KEY-----\n" } }
  }

  assert {
    condition     = length(aws_iam_user_ssh_key.this) == 5
    error_message = "5 keys must be accepted."
  }
}

run "ssh_public_keys_null_entry" {
  command = plan

  variables {
    ssh_public_keys = { x = null }
  }

  expect_failures = [var.ssh_public_keys]
}

run "ssh_public_keys_bad_key" {
  command = plan

  variables {
    ssh_public_keys = { Bad = { public_key = "-----BEGIN PUBLIC KEY-----\nMIIB\n-----END PUBLIC KEY-----\n" } }
  }

  expect_failures = [var.ssh_public_keys]
}

run "ssh_public_keys_null_value" {
  command = plan

  variables {
    ssh_public_keys = { x = { public_key = null } }
  }

  expect_failures = [var.ssh_public_keys]
}

run "ssh_public_keys_ed25519" {
  command = plan

  variables {
    ssh_public_keys = { x = { public_key = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAI" } }
  }

  expect_failures = [var.ssh_public_keys]
}

run "ssh_public_keys_too_short" {
  command = plan

  variables {
    ssh_public_keys = { x = { public_key = "ssh-rsa AAAA" } }
  }

  expect_failures = [var.ssh_public_keys]
}

run "ssh_public_keys_private_key" {
  command = plan

  variables {
    ssh_public_keys = { x = { public_key = "-----BEGIN PRIVATE KEY-----\nMIIB\n-----END PRIVATE KEY-----" } }
  }

  expect_failures = [var.ssh_public_keys]
}

run "ssh_public_keys_too_many" {
  command = plan

  variables {
    ssh_public_keys = { for i in range(6) : "k${i}" => { public_key = "-----BEGIN PUBLIC KEY-----\nMIIB\n-----END PUBLIC KEY-----\n" } }
  }

  expect_failures = [var.ssh_public_keys]
}

run "signing_certificates" {
  command = plan

  variables {
    signing_certificates = {
      current = { certificate_body = "-----BEGIN CERTIFICATE-----\nMIIB\n-----END CERTIFICATE-----\n" }
      old     = { certificate_body = "-----BEGIN CERTIFICATE-----\nMIIB\n-----END CERTIFICATE-----\n", active = false }
    }
  }

  assert {
    condition     = aws_iam_signing_certificate.this["current"].status == "Active" && aws_iam_signing_certificate.this["current"].user_name == "shop-dev-worker" && startswith(aws_iam_signing_certificate.this["current"].certificate_body, "-----BEGIN CERTIFICATE-----") && aws_iam_signing_certificate.this["old"].status == "Inactive"
    error_message = "Both certificates must reach IAM with their status."
  }
}

run "signing_certificates_null_entry" {
  command = plan

  variables {
    signing_certificates = { x = null }
  }

  expect_failures = [var.signing_certificates]
}

run "signing_certificates_bad_key" {
  command = plan

  variables {
    signing_certificates = { Bad = { certificate_body = "-----BEGIN CERTIFICATE-----\nMIIB\n-----END CERTIFICATE-----\n" } }
  }

  expect_failures = [var.signing_certificates]
}

run "signing_certificates_null_value" {
  command = plan

  variables {
    signing_certificates = { x = { certificate_body = null } }
  }

  expect_failures = [var.signing_certificates]
}

run "signing_certificates_private_key" {
  command = plan

  variables {
    signing_certificates = { x = { certificate_body = "-----BEGIN CERTIFICATE-----\nMIIB\n-----END CERTIFICATE-----\n-----BEGIN PRIVATE KEY-----\nMIIB\n-----END PRIVATE KEY-----" } }
  }

  expect_failures = [var.signing_certificates]
}

run "signing_certificates_too_long" {
  command = plan

  variables {
    signing_certificates = { x = { certificate_body = "-----BEGIN CERTIFICATE-----\n${replace(format("%16384s", ""), " ", "A")}\n-----END CERTIFICATE-----" } }
  }

  expect_failures = [var.signing_certificates]
}

run "signing_certificates_too_many" {
  command = plan

  variables {
    signing_certificates = { for i in range(3) : "c${i}" => { certificate_body = "-----BEGIN CERTIFICATE-----\nMIIB\n-----END CERTIFICATE-----\n" } }
  }

  expect_failures = [var.signing_certificates]
}

run "all_on" {
  state_key = "toggle"
  command   = apply

  variables {
    inline_policies      = { read = { statements = { Read = { actions = ["s3:GetObject"], resources = ["*"] } } } }
    managed_policy_arns  = { read_only = "arn:aws:iam::aws:policy/ReadOnlyAccess" }
    groups               = ["developers"]
    login_profile        = { pgp_key = "keybase:jane" }
    service_credentials  = { git = { service_name = "codecommit.amazonaws.com" } }
    ssh_public_keys      = { laptop = { public_key = "ssh-rsa ${replace(format("%372s", ""), " ", "A")} jane@example.com" } }
    signing_certificates = { current = { certificate_body = "-----BEGIN CERTIFICATE-----\nMIIB\n-----END CERTIFICATE-----\n" } }
  }

  assert {
    condition     = output.id == "shop-dev-worker" && output.arn == "arn:aws:iam::111122223333:user/shop-dev-worker" && output.encrypted_password == "ZW5jcnlwdGVk" && output.ssh_key_ids == tomap({ laptop = "APKAEXAMPLE" })
    error_message = "The outputs must describe the user."
  }

  assert {
    condition     = output.service_credentials["git"].username == aws_iam_service_specific_credential.this["git"].service_user_name && output.service_credentials["git"].secret == aws_iam_service_specific_credential.this["git"].service_password
    error_message = "A password credential must give its user name and password."
  }

  assert {
    condition     = issensitive(output.service_credentials)
    error_message = "The secrets must be hidden in the output."
  }

  assert {
    condition     = length(aws_iam_user_policy.this) + length(aws_iam_user_policy_attachment.this) + length(aws_iam_user_policies_exclusive.this) + length(aws_iam_user_policy_attachments_exclusive.this) + length(aws_iam_user_group_membership.this) + length(aws_iam_user_login_profile.this) + length(aws_iam_service_specific_credential.this) + length(aws_iam_user_ssh_key.this) + length(aws_iam_signing_certificate.this) == 9
    error_message = "Every optional resource must exist."
  }
}

run "all_off" {
  state_key = "toggle"
  command   = apply

  variables {
    remove_unlisted_inline_policies    = false
    remove_unlisted_policy_attachments = false
  }

  assert {
    condition     = length(aws_iam_user_policy.this) + length(aws_iam_user_policy_attachment.this) + length(aws_iam_user_policies_exclusive.this) + length(aws_iam_user_policy_attachments_exclusive.this) + length(aws_iam_user_group_membership.this) + length(aws_iam_user_login_profile.this) + length(aws_iam_service_specific_credential.this) + length(aws_iam_user_ssh_key.this) + length(aws_iam_signing_certificate.this) == 0 && output.encrypted_password == null && length(output.ssh_key_ids) == 0 && length(output.service_credentials) == 0
    error_message = "Every optional resource and output must go away on the same state."
  }
}

run "api_key_output" {
  command = apply

  override_resource {
    target = aws_iam_service_specific_credential.this
    values = {
      service_user_name         = ""
      service_password          = ""
      service_credential_alias  = "shop-dev-worker-at-1"
      service_credential_secret = "example-secret"
    }
  }

  variables {
    service_credentials = { bedrock = { service_name = "bedrock.amazonaws.com", expires_in_days = 30 } }
  }

  assert {
    condition     = nonsensitive(output.service_credentials)["bedrock"].username == "shop-dev-worker-at-1" && nonsensitive(output.service_credentials)["bedrock"].secret == "example-secret"
    error_message = "An API key must give its alias and secret."
  }
}

run "null_inputs" {
  command = plan

  variables {
    path                               = null
    inline_policies                    = null
    managed_policy_arns                = null
    remove_unlisted_inline_policies    = null
    remove_unlisted_policy_attachments = null
    keep_inline_policy_names           = null
    keep_policy_arns                   = null
    tags                               = null
    force_destroy                      = null
    permissions_boundary_arn           = null
    groups                             = null
    login_profile                      = null
    service_credentials                = null
    ssh_public_keys                    = null
    signing_certificates               = null
  }

  assert {
    condition     = length(aws_iam_user_policy.this) + length(aws_iam_user_policy_attachment.this) + length(aws_iam_user_policies_exclusive.this) + length(aws_iam_user_policy_attachments_exclusive.this) + length(aws_iam_user_group_membership.this) + length(aws_iam_user_login_profile.this) + length(aws_iam_service_specific_credential.this) + length(aws_iam_user_ssh_key.this) + length(aws_iam_signing_certificate.this) == 2 && aws_iam_user.this.path == "/" && !aws_iam_user.this.force_destroy
    error_message = "Null must mean the default."
  }
}

run "null_object_fields" {
  command = plan

  variables {
    login_profile        = { pgp_key = "keybase:jane", password_length = null, password_reset_required = null }
    service_credentials  = { git = { service_name = "codecommit.amazonaws.com", active = null, expires_in_days = null } }
    ssh_public_keys      = { laptop = { public_key = "-----BEGIN PUBLIC KEY-----\nMIIB\n-----END PUBLIC KEY-----\n", active = null } }
    signing_certificates = { current = { certificate_body = "-----BEGIN CERTIFICATE-----\nMIIB\n-----END CERTIFICATE-----\n", active = null } }
  }

  assert {
    condition     = aws_iam_user_login_profile.this[0].password_length == 20 && aws_iam_user_login_profile.this[0].password_reset_required && aws_iam_service_specific_credential.this["git"].status == "Active" && aws_iam_user_ssh_key.this["laptop"].status == "Active" && aws_iam_signing_certificate.this["current"].status == "Active"
    error_message = "A null field must take its default."
  }
}

run "china_partition" {
  command = plan

  override_data {
    target = data.aws_partition.current
    values = { partition = "aws-cn" }
  }

  variables {
    managed_policy_arns      = { read_only = "arn:aws-cn:iam::aws:policy/ReadOnlyAccess" }
    permissions_boundary_arn = "arn:aws-cn:iam::111122223333:policy/boundary"
  }

  assert {
    condition     = aws_iam_user.this.permissions_boundary == "arn:aws-cn:iam::111122223333:policy/boundary"
    error_message = "aws-cn ARNs must be accepted in aws-cn."
  }
}
