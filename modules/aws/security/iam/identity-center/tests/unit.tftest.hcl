variables {
  application = "platform"
  environment = "prod"
  name        = "sso"
}

mock_provider "aws" {
  mock_data "aws_partition" {
    defaults = { partition = "aws" }
  }

  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_region" {
    defaults = { region = "us-east-1" }
  }

  mock_data "aws_kms_key" {
    defaults = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = { arn = "arn:aws:logs:us-east-1:111122223333:log-group:mocked" }
  }

  mock_resource "aws_cloudwatch_log_delivery_source" {
    defaults = { arn = "arn:aws:logs:us-east-1:111122223333:delivery-source:mocked" }
  }

  mock_resource "aws_cloudwatch_log_delivery_destination" {
    defaults = { arn = "arn:aws:logs:us-east-1:111122223333:delivery-destination:mocked" }
  }

  override_data {
    target = data.aws_partition.current
    values = {
      partition = "aws"
    }
  }

  override_data {
    target = data.aws_ssoadmin_instances.current
    values = {
      arns               = ["arn:aws:sso:::instance/ssoins-1234567890abcdef"]
      identity_store_ids = ["d-1234567890"]
    }
  }

  mock_data "aws_identitystore_group" {
    defaults = {
      group_id = "33333333-3333-3333-3333-333333333333"
    }
  }

  mock_data "aws_identitystore_user" {
    defaults = {
      user_id = "44444444-4444-4444-4444-444444444444"
    }
  }

  mock_data "aws_ssoadmin_permission_set" {
    defaults = {
      arn = "arn:aws:sso:::permissionSet/ssoins-1234567890abcdef/ps-existing000000"
    }
  }

  mock_resource "aws_identitystore_group" {
    defaults = {
      group_id = "11111111-1111-1111-1111-111111111111"
    }
  }

  mock_resource "aws_identitystore_user" {
    defaults = {
      user_id = "22222222-2222-2222-2222-222222222222"
    }
  }

  mock_resource "aws_ssoadmin_permission_set" {
    defaults = {
      arn = "arn:aws:sso:::permissionSet/ssoins-1234567890abcdef/ps-1234567890abcdef"
    }
  }

  mock_resource "aws_ssoadmin_application" {
    defaults = {
      arn = "arn:aws:sso::111122223333:application/ssoins-1234567890abcdef/apl-1234567890abcdef"
    }
  }

  mock_resource "aws_ssoadmin_trusted_token_issuer" {
    defaults = {
      arn = "arn:aws:sso::111122223333:trustedTokenIssuer/ssoins-1234567890abcdef/tti-11111111-1111-1111-1111-111111111111"
    }
  }
}

run "defaults" {
  command = plan

  assert {
    condition     = length(aws_identitystore_group.this) + length(aws_identitystore_user.this) + length(aws_identitystore_group_membership.this) + length(aws_ssoadmin_permission_set.this) + length(aws_ssoadmin_managed_policy_attachment.this) + length(aws_ssoadmin_customer_managed_policy_attachment.this) + length(aws_ssoadmin_permission_set_inline_policy.this) + length(aws_ssoadmin_permissions_boundary_attachment.this) + length(aws_ssoadmin_account_assignment.this) + length(aws_ssoadmin_application.this) + length(aws_ssoadmin_application_assignment_configuration.this) + length(aws_ssoadmin_application_assignment.this) + length(aws_ssoadmin_application_access_scope.this) + length(aws_ssoadmin_trusted_token_issuer.this) + length(aws_ssoadmin_instance_access_control_attributes.this) + length(aws_ssoadmin_region.this) == 0
    error_message = "Nothing may be created by default."
  }

  assert {
    condition     = output.instance_arn == "arn:aws:sso:::instance/ssoins-1234567890abcdef" && output.identity_store_id == "d-1234567890"
    error_message = "The outputs must describe the instance."
  }

  assert {
    condition     = length(data.aws_identitystore_group.existing) + length(data.aws_identitystore_user.existing) + length(data.aws_ssoadmin_permission_set.existing) == 0
    error_message = "Nothing may be looked up without a reason."
  }
}

run "no_instance" {
  command = plan

  override_data {
    target = data.aws_ssoadmin_instances.current
    values = { arns = [], identity_store_ids = [] }
  }

  expect_failures = [data.aws_ssoadmin_instances.current]
}

run "directory" {
  state_key = "directory"
  command   = apply

  variables {
    groups = { developers = { description = "Builds things." }, empty = {} }
    users = {
      "jane@example.com" = { given_name = "Jane", family_name = "Doe", groups = ["developers", "okta-admins"] }
      sam                = { given_name = "Sam", family_name = "Lee", email = "sam@example.com", display_name = "Sammy", title = "Lead" }
    }
  }

  assert {
    condition     = aws_identitystore_group.this["developers"].display_name == "developers" && aws_identitystore_group.this["developers"].description == "Builds things." && aws_identitystore_group.this["developers"].identity_store_id == "d-1234567890" && aws_identitystore_group.this["empty"].description == null
    error_message = "Each group must be created in the directory."
  }

  assert {
    condition     = aws_identitystore_user.this["jane@example.com"].user_name == "jane@example.com" && aws_identitystore_user.this["jane@example.com"].display_name == "Jane Doe" && aws_identitystore_user.this["jane@example.com"].name[0].given_name == "Jane" && aws_identitystore_user.this["jane@example.com"].name[0].family_name == "Doe" && aws_identitystore_user.this["jane@example.com"].emails[0].value == "jane@example.com" && aws_identitystore_user.this["jane@example.com"].emails[0].primary && aws_identitystore_user.this["jane@example.com"].title == null && aws_identitystore_user.this["jane@example.com"].identity_store_id == "d-1234567890"
    error_message = "The user name must be the email, and the display name the full name."
  }

  assert {
    condition     = aws_identitystore_user.this["sam"].emails[0].value == "sam@example.com" && aws_identitystore_user.this["sam"].display_name == "Sammy" && aws_identitystore_user.this["sam"].title == "Lead"
    error_message = "Given values must win."
  }

  assert {
    condition     = keys(aws_identitystore_group_membership.this) == ["developers/jane@example.com", "okta-admins/jane@example.com"] && aws_identitystore_group_membership.this["developers/jane@example.com"].group_id == "11111111-1111-1111-1111-111111111111" && aws_identitystore_group_membership.this["okta-admins/jane@example.com"].group_id == "33333333-3333-3333-3333-333333333333" && aws_identitystore_group_membership.this["developers/jane@example.com"].member_id == "22222222-2222-2222-2222-222222222222"
    error_message = "A user must join both new and existing groups."
  }

  assert {
    condition     = data.aws_identitystore_group.existing["okta-admins"].alternate_identifier[0].unique_attribute[0].attribute_path == "DisplayName" && data.aws_identitystore_group.existing["okta-admins"].alternate_identifier[0].unique_attribute[0].attribute_value == "okta-admins"
    error_message = "An existing group must be found by its name."
  }

  assert {
    condition     = output.group_ids == tomap({ developers = "11111111-1111-1111-1111-111111111111", empty = "11111111-1111-1111-1111-111111111111", okta-admins = "33333333-3333-3333-3333-333333333333" })
    error_message = "The output must give every group ID."
  }
}

run "group_limits" {
  command = plan

  variables {
    groups = { (replace(format("%1024s", ""), " ", "g")) = { description = replace(format("%1024s", ""), " ", "d") } }
    users  = { (replace(format("%100s", ""), " ", "u")) = { given_name = replace(format("%1024s", ""), " ", "a"), family_name = replace(format("%1024s", ""), " ", "b"), email = "x@example.com", display_name = replace(format("%1024s", ""), " ", "c") } }
  }

  assert {
    condition     = length(aws_identitystore_group.this) == 1 && length(aws_identitystore_user.this) == 1
    error_message = "The highest values must be accepted."
  }
}

run "groups_null_entry" {
  command = plan

  variables {
    groups = { x = null }
  }

  expect_failures = [var.groups]
}

run "groups_slash" {
  command = plan

  variables {
    groups = { "a/b" = {} }
  }

  expect_failures = [var.groups]
}

run "groups_empty_name" {
  command = plan

  variables {
    groups = { "" = {} }
  }

  expect_failures = [var.groups]
}

run "groups_empty_description" {
  command = plan

  variables {
    groups = { x = { description = "" } }
  }

  expect_failures = [var.groups]
}

run "users_null_entry" {
  command = plan

  variables {
    users = { x = null }
  }

  expect_failures = [var.users]
}

run "users_space" {
  command = plan

  variables {
    users = { "a b@example.com" = { given_name = "A", family_name = "B" } }
  }

  expect_failures = [var.users]
}

run "users_too_long" {
  command = plan

  variables {
    users = { (replace(format("%129s", ""), " ", "u")) = { given_name = "A", family_name = "B", email = "x@example.com" } }
  }

  expect_failures = [var.users]
}

run "users_accents_and_length" {
  command = plan

  variables {
    users = {
      "müller@example.com"                     = { given_name = "A", family_name = "Müller" }
      (replace(format("%128s", ""), " ", "u")) = { given_name = "A", family_name = "B", email = "x@example.com" }
    }
  }

  assert {
    condition     = length(aws_identitystore_user.this) == 2 && aws_identitystore_user.this["müller@example.com"].user_name == "müller@example.com"
    error_message = "AWS allows accents and 128 characters in a user name."
  }
}

run "users_slash" {
  command = plan

  variables {
    users = { "a/b" = { given_name = "A", family_name = "B", email = "x@example.com" } }
  }

  expect_failures = [var.users]
}

run "users_null_name" {
  command = plan

  variables {
    users = { "x@example.com" = { given_name = null, family_name = "B" } }
  }

  expect_failures = [var.users]
}

run "users_empty_name" {
  command = plan

  variables {
    users = { "x@example.com" = { given_name = "", family_name = "B" } }
  }

  expect_failures = [var.users]
}

run "users_no_email" {
  command = plan

  variables {
    users = { sam = { given_name = "A", family_name = "B" } }
  }

  expect_failures = [var.users]
}

run "users_bad_email" {
  command = plan

  variables {
    users = { "x@example.com" = { given_name = "A", family_name = "B", email = "sam" } }
  }

  expect_failures = [var.users]
}

run "users_empty_title" {
  command = plan

  variables {
    users = { "x@example.com" = { given_name = "A", family_name = "B", title = "" } }
  }

  expect_failures = [var.users]
}

run "users_null_group" {
  command = plan

  variables {
    users = { "x@example.com" = { given_name = "A", family_name = "B", groups = [null] } }
  }

  expect_failures = [var.users]
}

run "permission_sets" {
  state_key = "sets"
  command   = apply

  variables {
    tags = { Team = "platform" }
    permission_sets = {
      ReadOnly = { managed_policy_arns = ["arn:aws:iam::aws:policy/ReadOnlyAccess"] }
      Developer = {
        description               = "Daily work."
        session_hours             = 8
        relay_state               = "https://console.aws.amazon.com/ecs"
        managed_policy_arns       = ["arn:aws:iam::aws:policy/ReadOnlyAccess", "arn:aws:iam::aws:policy/job-function/ViewOnlyAccess"]
        customer_managed_policies = [{ name = "deploy", path = "/teams/" }, { name = "logs" }]
        statements = {
          Assume = {
            actions   = ["sts:AssumeRole"]
            resources = ["arn:aws:iam::*:role/deploy"]
            conditions = [
              { test = "StringEquals", variable = "aws:PrincipalTag/Department", values = ["eng"] },
              { test = "StringEquals", variable = "aws:RequestedRegion", values = ["us-east-1"] },
              { test = "Bool", variable = "aws:SecureTransport", values = ["true"] },
            ]
          }
          NoIam = { effect = "Deny", actions = ["iam:*"], resources = ["*"] }
        }
        permissions_boundary = { customer_managed_policy = { name = "boundary", path = "/b/" } }
        tags                 = { Owner = "dev", ManagedBy = "x" }
      }
      Raw = { json = "{\"Version\":\"2012-10-17\",\"Statement\":[]}", permissions_boundary = { managed_policy_arn = "arn:aws:iam::aws:policy/PowerUserAccess" } }
    }
  }

  assert {
    condition     = aws_ssoadmin_permission_set.this["ReadOnly"].session_duration == "PT1H" && aws_ssoadmin_permission_set.this["ReadOnly"].description == null && aws_ssoadmin_permission_set.this["ReadOnly"].relay_state == null && aws_ssoadmin_permission_set.this["ReadOnly"].instance_arn == "arn:aws:sso:::instance/ssoins-1234567890abcdef"
    error_message = "The shortest session must be the default."
  }

  assert {
    condition     = aws_ssoadmin_permission_set.this["Developer"].name == "Developer" && aws_ssoadmin_permission_set.this["Developer"].description == "Daily work." && aws_ssoadmin_permission_set.this["Developer"].session_duration == "PT8H" && aws_ssoadmin_permission_set.this["Developer"].relay_state == "https://console.aws.amazon.com/ecs"
    error_message = "Every field must reach the permission set."
  }

  assert {
    condition     = aws_ssoadmin_permission_set.this["Developer"].tags == tomap({ Application = "platform", Environment = "prod", Name = "platform-prod-sso-Developer", ManagedBy = "Terraform", Team = "platform", Owner = "dev" })
    error_message = "Tags must merge, and governance tags must win."
  }

  assert {
    condition     = keys(aws_ssoadmin_managed_policy_attachment.this) == ["Developer/arn:aws:iam::aws:policy/ReadOnlyAccess", "Developer/arn:aws:iam::aws:policy/job-function/ViewOnlyAccess", "ReadOnly/arn:aws:iam::aws:policy/ReadOnlyAccess"] && aws_ssoadmin_managed_policy_attachment.this["ReadOnly/arn:aws:iam::aws:policy/ReadOnlyAccess"].managed_policy_arn == "arn:aws:iam::aws:policy/ReadOnlyAccess" && aws_ssoadmin_managed_policy_attachment.this["ReadOnly/arn:aws:iam::aws:policy/ReadOnlyAccess"].permission_set_arn == "arn:aws:sso:::permissionSet/ssoins-1234567890abcdef/ps-1234567890abcdef" && aws_ssoadmin_managed_policy_attachment.this["ReadOnly/arn:aws:iam::aws:policy/ReadOnlyAccess"].instance_arn == "arn:aws:sso:::instance/ssoins-1234567890abcdef"
    error_message = "Each AWS policy must be attached."
  }

  assert {
    condition     = keys(aws_ssoadmin_customer_managed_policy_attachment.this) == ["Developer/deploy", "Developer/logs"] && aws_ssoadmin_customer_managed_policy_attachment.this["Developer/deploy"].customer_managed_policy_reference[0].name == "deploy" && aws_ssoadmin_customer_managed_policy_attachment.this["Developer/deploy"].customer_managed_policy_reference[0].path == "/teams/" && aws_ssoadmin_customer_managed_policy_attachment.this["Developer/logs"].customer_managed_policy_reference[0].path == "/"
    error_message = "Each own policy must be attached by name and path."
  }

  assert {
    condition = aws_ssoadmin_permission_set_inline_policy.this["Developer"].inline_policy == jsonencode({
      Version = "2012-10-17"
      Statement = [
        {
          Sid      = "Assume"
          Effect   = "Allow"
          Action   = ["sts:AssumeRole"]
          Resource = ["arn:aws:iam::*:role/deploy"]
          Condition = {
            StringEquals = { "aws:PrincipalTag/Department" = ["eng"], "aws:RequestedRegion" = ["us-east-1"] }
            Bool         = { "aws:SecureTransport" = ["true"] }
          }
        },
        { Sid = "NoIam", Effect = "Deny", Action = ["iam:*"], Resource = ["*"] },
      ]
    })
    error_message = "statements must become this inline policy."
  }

  assert {
    condition     = keys(aws_ssoadmin_permission_set_inline_policy.this) == ["Developer", "Raw"] && aws_ssoadmin_permission_set_inline_policy.this["Raw"].inline_policy == "{\"Version\":\"2012-10-17\",\"Statement\":[]}"
    error_message = "json must pass unchanged, and a set without a policy must have none."
  }

  assert {
    condition     = keys(aws_ssoadmin_permissions_boundary_attachment.this) == ["Developer", "Raw"] && aws_ssoadmin_permissions_boundary_attachment.this["Developer"].permissions_boundary[0].customer_managed_policy_reference[0].name == "boundary" && aws_ssoadmin_permissions_boundary_attachment.this["Developer"].permissions_boundary[0].customer_managed_policy_reference[0].path == "/b/" && aws_ssoadmin_permissions_boundary_attachment.this["Developer"].permissions_boundary[0].managed_policy_arn == null && aws_ssoadmin_permissions_boundary_attachment.this["Raw"].permissions_boundary[0].managed_policy_arn == "arn:aws:iam::aws:policy/PowerUserAccess" && length(aws_ssoadmin_permissions_boundary_attachment.this["Raw"].permissions_boundary[0].customer_managed_policy_reference) == 0
    error_message = "Each boundary must be one kind of policy."
  }

  assert {
    condition     = output.permission_set_arns == tomap({ ReadOnly = "arn:aws:sso:::permissionSet/ssoins-1234567890abcdef/ps-1234567890abcdef", Developer = "arn:aws:sso:::permissionSet/ssoins-1234567890abcdef/ps-1234567890abcdef", Raw = "arn:aws:sso:::permissionSet/ssoins-1234567890abcdef/ps-1234567890abcdef" })
    error_message = "The output must give each ARN by name."
  }
}

run "permission_sets_null_entry" {
  command = plan

  variables {
    permission_sets = { x = null }
  }

  expect_failures = [var.permission_sets]
}

run "permission_sets_bad_name" {
  command = plan

  variables {
    permission_sets = { "a b" = {} }
  }

  expect_failures = [var.permission_sets]
}

run "permission_sets_long_name" {
  command = plan

  variables {
    permission_sets = { (replace(format("%33s", ""), " ", "x")) = {} }
  }

  expect_failures = [var.permission_sets]
}

run "permission_sets_comma" {
  command = plan

  variables {
    permission_sets = { "a,b" = {} }
  }

  expect_failures = [var.permission_sets]
}

run "permission_sets_empty_description" {
  command = plan

  variables {
    permission_sets = { x = { description = "" } }
  }

  expect_failures = [var.permission_sets]
}

run "permission_sets_long_description" {
  command = plan

  variables {
    permission_sets = { x = { description = replace(format("%701s", ""), " ", "d") } }
  }

  expect_failures = [var.permission_sets]
}

run "permission_sets_zero_hours" {
  command = plan

  variables {
    permission_sets = { x = { session_hours = 0 } }
  }

  expect_failures = [var.permission_sets]
}

run "permission_sets_thirteen_hours" {
  command = plan

  variables {
    permission_sets = { x = { session_hours = 13 } }
  }

  expect_failures = [var.permission_sets]
}

run "permission_sets_half_hour" {
  command = plan

  variables {
    permission_sets = { x = { session_hours = 1.5 } }
  }

  expect_failures = [var.permission_sets]
}

run "permission_sets_long_relay_state" {
  command = plan

  variables {
    permission_sets = { x = { relay_state = replace(format("%241s", ""), " ", "r") } }
  }

  expect_failures = [var.permission_sets]
}

run "permission_sets_empty_relay_state" {
  command = plan

  variables {
    permission_sets = { x = { relay_state = "" } }
  }

  expect_failures = [var.permission_sets]
}

run "permission_sets_own_policy_arn" {
  command = plan

  variables {
    permission_sets = { x = { managed_policy_arns = ["arn:aws:iam::111122223333:policy/x"] } }
  }

  expect_failures = [var.permission_sets]
}

run "permission_sets_null_policy_arn" {
  command = plan

  variables {
    permission_sets = { x = { managed_policy_arns = [null] } }
  }

  expect_failures = [var.permission_sets]
}

run "permission_sets_policy_arn_as_name" {
  command = plan

  variables {
    permission_sets = { x = { customer_managed_policies = [{ name = "arn:aws:iam::111122223333:policy/x" }] } }
  }

  expect_failures = [var.permission_sets]
}

run "permission_sets_bad_policy_path" {
  command = plan

  variables {
    permission_sets = { x = { customer_managed_policies = [{ name = "x", path = "teams" }] } }
  }

  expect_failures = [var.permission_sets]
}

run "permission_sets_policy_twice" {
  command = plan

  variables {
    permission_sets = { x = { customer_managed_policies = [{ name = "x" }, { name = "x", path = "/a/" }] } }
  }

  expect_failures = [var.permission_sets]
}

run "permission_sets_too_many_policies" {
  command = plan

  variables {
    permission_sets = { x = { customer_managed_policies = [for i in range(25) : { name = "p${i}" }], managed_policy_arns = ["arn:aws:iam::aws:policy/ReadOnlyAccess"] } }
  }

  expect_failures = [var.permission_sets]
}

run "permission_sets_both" {
  command = plan

  variables {
    permission_sets = { x = { json = "{}", statements = { A = { actions = ["s3:GetObject"], resources = ["*"] } } } }
  }

  expect_failures = [var.permission_sets]
}

run "permission_sets_not_json" {
  command = plan

  variables {
    permission_sets = { x = { json = "x" } }
  }

  expect_failures = [var.permission_sets]
}

run "permission_sets_json_array" {
  command = plan

  variables {
    permission_sets = { x = { json = "[]" } }
  }

  expect_failures = [var.permission_sets]
}

run "permission_sets_bad_sid" {
  command = plan

  variables {
    permission_sets = { x = { statements = { "a-b" = { actions = ["s3:GetObject"], resources = ["*"] } } } }
  }

  expect_failures = [var.permission_sets]
}

run "permission_sets_bad_effect" {
  command = plan

  variables {
    permission_sets = { x = { statements = { A = { effect = "allow", actions = ["s3:GetObject"], resources = ["*"] } } } }
  }

  expect_failures = [var.permission_sets]
}

run "permission_sets_no_actions" {
  command = plan

  variables {
    permission_sets = { x = { statements = { A = { actions = [], resources = ["*"] } } } }
  }

  expect_failures = [var.permission_sets]
}

run "permission_sets_allow_wildcard" {
  command = plan

  variables {
    permission_sets = { x = { statements = { A = { actions = ["s3:*"], resources = ["*"] } } } }
  }

  expect_failures = [var.permission_sets]
}

run "permission_sets_no_resources" {
  command = plan

  variables {
    permission_sets = { x = { statements = { A = { actions = ["s3:GetObject"], resources = [] } } } }
  }

  expect_failures = [var.permission_sets]
}

run "permission_sets_bad_resource" {
  command = plan

  variables {
    permission_sets = { x = { statements = { A = { actions = ["s3:GetObject"], resources = ["bucket"] } } } }
  }

  expect_failures = [var.permission_sets]
}

run "permission_sets_condition_no_values" {
  command = plan

  variables {
    permission_sets = { x = { statements = { A = { actions = ["s3:GetObject"], resources = ["*"], conditions = [{ test = "Bool", variable = "aws:SecureTransport", values = [] }] } } } }
  }

  expect_failures = [var.permission_sets]
}

run "permission_sets_condition_twice" {
  command = plan

  variables {
    permission_sets = { x = { statements = { A = { actions = ["s3:GetObject"], resources = ["*"], conditions = [{ test = "Bool", variable = "aws:SecureTransport", values = ["true"] }, { test = "Bool", variable = "AWS:securetransport", values = ["true"] }] } } } }
  }

  expect_failures = [var.permission_sets]
}

run "permission_sets_empty_boundary" {
  command = plan

  variables {
    permission_sets = { x = { permissions_boundary = {} } }
  }

  expect_failures = [var.permission_sets]
}

run "permission_sets_two_boundaries" {
  command = plan

  variables {
    permission_sets = { x = { permissions_boundary = { managed_policy_arn = "arn:aws:iam::aws:policy/PowerUserAccess", customer_managed_policy = { name = "x" } } } }
  }

  expect_failures = [var.permission_sets]
}

run "permission_sets_own_boundary_arn" {
  command = plan

  variables {
    permission_sets = { x = { permissions_boundary = { managed_policy_arn = "arn:aws:iam::111122223333:policy/x" } } }
  }

  expect_failures = [var.permission_sets]
}

run "permission_sets_bad_boundary_name" {
  command = plan

  variables {
    permission_sets = { x = { permissions_boundary = { customer_managed_policy = { name = "a/b" } } } }
  }

  expect_failures = [var.permission_sets]
}

run "permission_sets_aws_tag" {
  command = plan

  variables {
    permission_sets = { x = { tags = { "aws:x" = "y" } } }
  }

  expect_failures = [var.permission_sets]
}

run "permission_sets_comma_tag" {
  command = plan

  variables {
    permission_sets = { x = { tags = { x = "a,b" } } }
  }

  expect_failures = [var.permission_sets]
}

run "permission_sets_too_many_tags" {
  command = plan

  variables {
    permission_sets = { x = { tags = { for i in range(47) : "k${i}" => "v" } } }
  }

  expect_failures = [var.permission_sets]
}

run "permission_set_limits" {
  command = plan

  variables {
    permission_sets = { (replace(format("%32s", ""), " ", "x")) = { description = replace(format("%700s", ""), " ", "d"), session_hours = 12, relay_state = replace(format("%240s", ""), " ", "r"), managed_policy_arns = ["arn:aws:iam::aws:policy/ReadOnlyAccess"], customer_managed_policies = [for i in range(24) : { name = "p${i}" }], tags = { for i in range(46) : "k${i}" => "v" } } }
  }

  assert {
    condition     = length(aws_ssoadmin_customer_managed_policy_attachment.this) == 24 && one(values(aws_ssoadmin_permission_set.this)).session_duration == "PT12H" && length(one(values(aws_ssoadmin_permission_set.this)).tags) == 50
    error_message = "The highest values must be accepted."
  }
}

run "inline_policy_at_limit" {
  command = plan

  variables {
    permission_sets = { x = { statements = { A = { actions = ["s3:GetObject"], resources = ["arn:aws:s3:::${replace(format("%10118s", ""), " ", "b")}"] } } } }
  }

  assert {
    condition     = length(aws_ssoadmin_permission_set_inline_policy.this["x"].inline_policy) == 10240
    error_message = "10,240 characters must be accepted."
  }
}

run "inline_policy_too_large" {
  command = plan

  variables {
    permission_sets = { x = { statements = { A = { actions = ["s3:GetObject"], resources = ["arn:aws:s3:::${replace(format("%10119s", ""), " ", "b")}"] } } } }
  }

  expect_failures = [aws_ssoadmin_permission_set_inline_policy.this]
}

run "inline_policy_white_space_at_limit" {
  command = plan

  variables {
    permission_sets = { x = { json = "{\"a\":${format("%32761s", "")}1}" } }
  }

  assert {
    condition     = length(aws_ssoadmin_permission_set_inline_policy.this["x"].inline_policy) == 32768
    error_message = "White space must count only for the larger limit."
  }
}

run "inline_policy_white_space_too_large" {
  command = plan

  variables {
    permission_sets = { x = { json = "{\"a\":${format("%32762s", "")}1}" } }
  }

  expect_failures = [aws_ssoadmin_permission_set_inline_policy.this]
}

run "managed_policy_other_partition" {
  command = plan

  variables {
    permission_sets = { x = { managed_policy_arns = ["arn:aws-cn:iam::aws:policy/ReadOnlyAccess"] } }
  }

  expect_failures = [aws_ssoadmin_managed_policy_attachment.this]
}

run "china_partition" {
  command = plan

  override_data {
    target = data.aws_partition.current
    values = { partition = "aws-cn" }
  }

  variables {
    permission_sets = { x = { managed_policy_arns = ["arn:aws-cn:iam::aws:policy/ReadOnlyAccess"] } }
    applications    = { a = {} }
  }

  assert {
    condition     = length(aws_ssoadmin_managed_policy_attachment.this) == 1 && aws_ssoadmin_application.this["a"].application_provider_arn == "arn:aws-cn:sso::aws:applicationProvider/custom"
    error_message = "aws-cn ARNs must be used in aws-cn."
  }
}

run "account_access" {
  state_key = "access"
  command   = apply

  variables {
    groups          = { developers = {} }
    users           = { "jane@example.com" = { given_name = "Jane", family_name = "Doe" } }
    permission_sets = { ReadOnly = {} }
    accounts        = { dev = "111122223333", prod = "444455556666" }
    account_access = {
      developers = { groups = ["developers", "okta-admins"], permission_sets = ["ReadOnly"], accounts = ["dev", "prod"] }
      jane       = { users = ["jane@example.com", "sam"], permission_sets = ["ReadOnly", "Admin"], accounts = ["777788889999"] }
      overlap    = { groups = ["developers"], permission_sets = ["ReadOnly"], accounts = ["dev"] }
    }
  }

  assert {
    condition     = keys(aws_ssoadmin_account_assignment.this) == ["777788889999/Admin/user/jane@example.com", "777788889999/Admin/user/sam", "777788889999/ReadOnly/user/jane@example.com", "777788889999/ReadOnly/user/sam", "dev/ReadOnly/group/developers", "dev/ReadOnly/group/okta-admins", "prod/ReadOnly/group/developers", "prod/ReadOnly/group/okta-admins"]
    error_message = "Every person must get every set in every account, and an overlap must count once."
  }

  assert {
    condition     = aws_ssoadmin_account_assignment.this["dev/ReadOnly/group/developers"].principal_type == "GROUP" && aws_ssoadmin_account_assignment.this["dev/ReadOnly/group/developers"].principal_id == "11111111-1111-1111-1111-111111111111" && aws_ssoadmin_account_assignment.this["dev/ReadOnly/group/developers"].target_id == "111122223333" && aws_ssoadmin_account_assignment.this["dev/ReadOnly/group/developers"].target_type == "AWS_ACCOUNT" && aws_ssoadmin_account_assignment.this["dev/ReadOnly/group/developers"].permission_set_arn == "arn:aws:sso:::permissionSet/ssoins-1234567890abcdef/ps-1234567890abcdef" && aws_ssoadmin_account_assignment.this["dev/ReadOnly/group/developers"].instance_arn == "arn:aws:sso:::instance/ssoins-1234567890abcdef" && aws_ssoadmin_account_assignment.this["prod/ReadOnly/group/okta-admins"].principal_id == "33333333-3333-3333-3333-333333333333" && aws_ssoadmin_account_assignment.this["prod/ReadOnly/group/okta-admins"].target_id == "444455556666"
    error_message = "A group assignment must use the right IDs."
  }

  assert {
    condition     = aws_ssoadmin_account_assignment.this["777788889999/Admin/user/jane@example.com"].principal_type == "USER" && aws_ssoadmin_account_assignment.this["777788889999/Admin/user/jane@example.com"].principal_id == "22222222-2222-2222-2222-222222222222" && aws_ssoadmin_account_assignment.this["777788889999/Admin/user/sam"].principal_id == "44444444-4444-4444-4444-444444444444" && aws_ssoadmin_account_assignment.this["777788889999/Admin/user/sam"].permission_set_arn == "arn:aws:sso:::permissionSet/ssoins-1234567890abcdef/ps-existing000000" && aws_ssoadmin_account_assignment.this["777788889999/Admin/user/sam"].target_id == "777788889999"
    error_message = "A user assignment must use the right IDs."
  }

  assert {
    condition     = keys(data.aws_identitystore_group.existing) == ["okta-admins"] && keys(data.aws_identitystore_user.existing) == ["sam"] && data.aws_identitystore_user.existing["sam"].alternate_identifier[0].unique_attribute[0].attribute_path == "UserName" && data.aws_identitystore_user.existing["sam"].alternate_identifier[0].unique_attribute[0].attribute_value == "sam" && keys(data.aws_ssoadmin_permission_set.existing) == ["Admin"] && data.aws_ssoadmin_permission_set.existing["Admin"].name == "Admin"
    error_message = "Only names that are not created here may be looked up."
  }

  assert {
    condition     = output.permission_set_arns == tomap({ ReadOnly = "arn:aws:sso:::permissionSet/ssoins-1234567890abcdef/ps-1234567890abcdef", Admin = "arn:aws:sso:::permissionSet/ssoins-1234567890abcdef/ps-existing000000" })
    error_message = "The output must include the sets that were looked up."
  }
}

run "account_access_null_entry" {
  command = plan

  variables {
    account_access = { x = null }
  }

  expect_failures = [var.account_access]
}

run "account_access_bad_key" {
  command = plan

  variables {
    account_access = { X = { groups = ["g"], permission_sets = ["S"], accounts = ["111122223333"] } }
  }

  expect_failures = [var.account_access]
}

run "account_access_nobody" {
  command = plan

  variables {
    account_access = { x = { permission_sets = ["S"], accounts = ["111122223333"] } }
  }

  expect_failures = [var.account_access]
}

run "account_access_no_sets" {
  command = plan

  variables {
    account_access = { x = { groups = ["g"], permission_sets = [], accounts = ["111122223333"] } }
  }

  expect_failures = [var.account_access]
}

run "account_access_no_accounts" {
  command = plan

  variables {
    account_access = { x = { groups = ["g"], permission_sets = ["S"], accounts = [] } }
  }

  expect_failures = [var.account_access]
}

run "account_access_null_group" {
  command = plan

  variables {
    account_access = { x = { groups = [null], permission_sets = ["S"], accounts = ["111122223333"] } }
  }

  expect_failures = [var.account_access]
}

run "account_access_set_arn" {
  command = plan

  variables {
    account_access = { x = { groups = ["g"], permission_sets = ["arn:aws:sso:::permissionSet/ssoins-1234567890abcdef/ps-1234567890abcdef"], accounts = ["111122223333"] } }
  }

  expect_failures = [var.account_access]
}

run "account_access_unknown_account" {
  command = plan

  variables {
    account_access = { x = { groups = ["g"], permission_sets = ["S"], accounts = ["dev"] } }
  }

  expect_failures = [var.account_access]
}

run "accounts_not_an_id" {
  command = plan

  variables {
    accounts = { dev = "123" }
  }

  expect_failures = [var.accounts]
}

run "accounts_same_id_twice" {
  command = plan

  variables {
    accounts = { dev = "111122223333", development = "111122223333" }
  }

  expect_failures = [var.accounts]
}

run "applications" {
  state_key = "apps"
  command   = apply

  variables {
    groups = { developers = {} }
    applications = {
      portal = { name = "Portal", description = "Our portal.", url = "https://portal.example.com", groups = ["developers"], users = ["sam"], access_scopes = { "sso:account:access" = ["arn:aws:sso::111122223333:application/ssoins-1234567890abcdef/apl-1234567890abcdef"], openid = [] } }
      hidden = { enabled = false, assignment_required = false }
    }
    trusted_token_issuers = {
      okta  = { issuer_url = "https://example.okta.com" }
      entra = { issuer_url = "https://login.example.com/x", claim = "sub", identity_store_attribute = "userName" }
    }
  }

  assert {
    condition     = aws_ssoadmin_application.this["portal"].name == "Portal" && aws_ssoadmin_application.this["portal"].description == "Our portal." && aws_ssoadmin_application.this["portal"].status == "ENABLED" && aws_ssoadmin_application.this["portal"].portal_options[0].visibility == "ENABLED" && aws_ssoadmin_application.this["portal"].portal_options[0].sign_in_options[0].application_url == "https://portal.example.com" && aws_ssoadmin_application.this["portal"].portal_options[0].sign_in_options[0].origin == "APPLICATION" && aws_ssoadmin_application.this["portal"].application_provider_arn == "arn:aws:sso::aws:applicationProvider/custom" && aws_ssoadmin_application.this["portal"].instance_arn == "arn:aws:sso:::instance/ssoins-1234567890abcdef"
    error_message = "Every field must reach the application."
  }

  assert {
    condition     = aws_ssoadmin_application.this["hidden"].name == "hidden" && aws_ssoadmin_application.this["hidden"].status == "DISABLED" && length(aws_ssoadmin_application.this["hidden"].portal_options) == 0
    error_message = "An application must work without a URL, and off."
  }

  assert {
    condition     = aws_ssoadmin_application.this["portal"].tags == tomap({ Application = "platform", Environment = "prod", Name = "platform-prod-sso-portal", ManagedBy = "Terraform" }) && aws_ssoadmin_trusted_token_issuer.this["okta"].tags["Name"] == "platform-prod-sso-okta"
    error_message = "The tags must be set."
  }

  assert {
    condition     = aws_ssoadmin_application_assignment_configuration.this["portal"].assignment_required && !aws_ssoadmin_application_assignment_configuration.this["hidden"].assignment_required && aws_ssoadmin_application_assignment_configuration.this["portal"].application_arn == "arn:aws:sso::111122223333:application/ssoins-1234567890abcdef/apl-1234567890abcdef"
    error_message = "An assignment must be required by default."
  }

  assert {
    condition     = keys(aws_ssoadmin_application_assignment.this) == ["portal/group/developers", "portal/user/sam"] && aws_ssoadmin_application_assignment.this["portal/group/developers"].principal_id == "11111111-1111-1111-1111-111111111111" && aws_ssoadmin_application_assignment.this["portal/group/developers"].principal_type == "GROUP" && aws_ssoadmin_application_assignment.this["portal/user/sam"].principal_id == "44444444-4444-4444-4444-444444444444" && aws_ssoadmin_application_assignment.this["portal/user/sam"].application_arn == "arn:aws:sso::111122223333:application/ssoins-1234567890abcdef/apl-1234567890abcdef"
    error_message = "Groups and users must be assigned."
  }

  assert {
    condition     = keys(aws_ssoadmin_application_access_scope.this) == ["portal/openid", "portal/sso:account:access"] && aws_ssoadmin_application_access_scope.this["portal/sso:account:access"].scope == "sso:account:access" && aws_ssoadmin_application_access_scope.this["portal/sso:account:access"].authorized_targets == tolist(["arn:aws:sso::111122223333:application/ssoins-1234567890abcdef/apl-1234567890abcdef"]) && aws_ssoadmin_application_access_scope.this["portal/openid"].authorized_targets == null && aws_ssoadmin_application_access_scope.this["portal/openid"].application_arn == "arn:aws:sso::111122223333:application/ssoins-1234567890abcdef/apl-1234567890abcdef"
    error_message = "Each scope must have its targets."
  }

  assert {
    condition     = aws_ssoadmin_trusted_token_issuer.this["okta"].trusted_token_issuer_configuration[0].oidc_jwt_configuration[0].issuer_url == "https://example.okta.com" && aws_ssoadmin_trusted_token_issuer.this["okta"].trusted_token_issuer_configuration[0].oidc_jwt_configuration[0].claim_attribute_path == "email" && aws_ssoadmin_trusted_token_issuer.this["okta"].trusted_token_issuer_configuration[0].oidc_jwt_configuration[0].identity_store_attribute_path == "emails.value" && aws_ssoadmin_trusted_token_issuer.this["okta"].trusted_token_issuer_configuration[0].oidc_jwt_configuration[0].jwks_retrieval_option == "OPEN_ID_DISCOVERY" && aws_ssoadmin_trusted_token_issuer.this["okta"].trusted_token_issuer_type == "OIDC_JWT" && aws_ssoadmin_trusted_token_issuer.this["okta"].name == "okta" && aws_ssoadmin_trusted_token_issuer.this["okta"].instance_arn == "arn:aws:sso:::instance/ssoins-1234567890abcdef"
    error_message = "An issuer must match on the email by default."
  }

  assert {
    condition     = aws_ssoadmin_trusted_token_issuer.this["entra"].trusted_token_issuer_configuration[0].oidc_jwt_configuration[0].claim_attribute_path == "sub" && aws_ssoadmin_trusted_token_issuer.this["entra"].trusted_token_issuer_configuration[0].oidc_jwt_configuration[0].identity_store_attribute_path == "userName"
    error_message = "Given attributes must be used."
  }

  assert {
    condition     = output.application_arns == tomap({ portal = "arn:aws:sso::111122223333:application/ssoins-1234567890abcdef/apl-1234567890abcdef", hidden = "arn:aws:sso::111122223333:application/ssoins-1234567890abcdef/apl-1234567890abcdef" }) && output.trusted_token_issuer_arns == tomap({ okta = "arn:aws:sso::111122223333:trustedTokenIssuer/ssoins-1234567890abcdef/tti-11111111-1111-1111-1111-111111111111", entra = "arn:aws:sso::111122223333:trustedTokenIssuer/ssoins-1234567890abcdef/tti-11111111-1111-1111-1111-111111111111" })
    error_message = "The outputs must give each ARN by label."
  }
}

run "applications_null_entry" {
  command = plan

  variables {
    applications = { x = null }
  }

  expect_failures = [var.applications]
}

run "applications_bad_key" {
  command = plan

  variables {
    applications = { X = {} }
  }

  expect_failures = [var.applications]
}

run "applications_long_name" {
  command = plan

  variables {
    applications = { x = { name = replace(format("%101s", ""), " ", "n") } }
  }

  expect_failures = [var.applications]
}

run "applications_long_description" {
  command = plan

  variables {
    applications = { x = { description = replace(format("%129s", ""), " ", "d") } }
  }

  expect_failures = [var.applications]
}

run "applications_empty_description" {
  command = plan

  variables {
    applications = { x = { description = "" } }
  }

  expect_failures = [var.applications]
}

run "applications_bad_url" {
  command = plan

  variables {
    applications = { x = { url = "portal" } }
  }

  expect_failures = [var.applications]
}

run "applications_long_url" {
  command = plan

  variables {
    applications = { x = { url = "https://${replace(format("%505s", ""), " ", "a")}" } }
  }

  expect_failures = [var.applications]
}

run "applications_null_user" {
  command = plan

  variables {
    applications = { x = { users = [null] } }
  }

  expect_failures = [var.applications]
}

run "applications_bad_scope" {
  command = plan

  variables {
    applications = { x = { access_scopes = { "a b" = [] } } }
  }

  expect_failures = [var.applications]
}

run "applications_bad_target" {
  command = plan

  variables {
    applications = { x = { access_scopes = { a = ["x"] } } }
  }

  expect_failures = [var.applications]
}

run "applications_too_many_targets" {
  command = plan

  variables {
    applications = { x = { access_scopes = { a = [for i in range(11) : "arn:aws:sso::111122223333:application/${i}"] } } }
  }

  expect_failures = [var.applications]
}

run "applications_too_many_scopes" {
  command = plan

  variables {
    applications = { x = { access_scopes = { for i in range(26) : "s${i}" => [] } } }
  }

  expect_failures = [var.applications]
}

run "trusted_token_issuers_null_entry" {
  command = plan

  variables {
    trusted_token_issuers = { x = null }
  }

  expect_failures = [var.trusted_token_issuers]
}

run "trusted_token_issuers_bad_key" {
  command = plan

  variables {
    trusted_token_issuers = { X = { issuer_url = "https://a.example.com" } }
  }

  expect_failures = [var.trusted_token_issuers]
}

run "trusted_token_issuers_http" {
  command = plan

  variables {
    trusted_token_issuers = { x = { issuer_url = "http://a.example.com" } }
  }

  expect_failures = [var.trusted_token_issuers]
}

run "trusted_token_issuers_null_url" {
  command = plan

  variables {
    trusted_token_issuers = { x = { issuer_url = null } }
  }

  expect_failures = [var.trusted_token_issuers]
}

run "trusted_token_issuers_bad_claim" {
  command = plan

  variables {
    trusted_token_issuers = { x = { issuer_url = "https://a.example.com", claim = "a b" } }
  }

  expect_failures = [var.trusted_token_issuers]
}

run "trusted_token_issuers_bad_attribute" {
  command = plan

  variables {
    trusted_token_issuers = { x = { issuer_url = "https://a.example.com", identity_store_attribute = "a_b" } }
  }

  expect_failures = [var.trusted_token_issuers]
}

run "trusted_token_issuers_too_many" {
  command = plan

  variables {
    trusted_token_issuers = { for i in range(11) : "i${i}" => { issuer_url = "https://a.example.com" } }
  }

  expect_failures = [var.trusted_token_issuers]
}

run "trusted_token_issuers_at_limit" {
  command = plan

  variables {
    trusted_token_issuers = { for i in range(10) : "i${i}" => { issuer_url = "https://a.example.com" } }
  }

  assert {
    condition     = length(aws_ssoadmin_trusted_token_issuer.this) == 10
    error_message = "10 issuers must be accepted."
  }
}

run "access_control_attributes" {
  command = plan

  variables {
    access_control_attributes = { Department = "enterprise.department", Team = "title" }
  }

  assert {
    condition     = length(aws_ssoadmin_instance_access_control_attributes.this) == 1 && aws_ssoadmin_instance_access_control_attributes.this[0].instance_arn == "arn:aws:sso:::instance/ssoins-1234567890abcdef" && length(aws_ssoadmin_instance_access_control_attributes.this[0].attribute) == 2 && contains(flatten([for attribute in aws_ssoadmin_instance_access_control_attributes.this[0].attribute : [for value in attribute.value : [for source in value.source : "${attribute.key}=${source}"]]]), "Department=$${path:enterprise.department}")
    error_message = "Each attribute must be read from its path."
  }
}

run "access_control_attributes_brackets" {
  command = plan

  variables {
    access_control_attributes = { Email = "emails[primary eq true].value", Street = "addresses[type eq \"work\"].streetAddress" }
  }

  assert {
    condition     = toset(flatten([for attribute in aws_ssoadmin_instance_access_control_attributes.this[0].attribute : [for value in attribute.value : tolist(value.source)]])) == toset(["$${path:emails[primary eq true].value}", "$${path:addresses[type eq \"work\"].streetAddress}"])
    error_message = "The paths of AWS for email and address must be taken."
  }
}

run "access_control_attributes_expression" {
  command = plan

  variables {
    access_control_attributes = { Department = "$${path:enterprise.department}" }
  }

  expect_failures = [var.access_control_attributes]
}

run "access_control_attributes_null_path" {
  command = plan

  variables {
    access_control_attributes = { Department = null }
  }

  expect_failures = [var.access_control_attributes]
}

run "access_control_attributes_bad_name" {
  command = plan

  variables {
    access_control_attributes = { "a,b" = "title" }
  }

  expect_failures = [var.access_control_attributes]
}

run "access_control_attributes_too_many" {
  command = plan

  variables {
    access_control_attributes = { for i in range(51) : "k${i}" => "title" }
  }

  expect_failures = [var.access_control_attributes]
}

run "additional_regions" {
  command = plan

  variables {
    additional_regions = ["eu-west-1", "ap-south-1"]
  }

  assert {
    condition     = keys(aws_ssoadmin_region.this) == ["ap-south-1", "eu-west-1"] && aws_ssoadmin_region.this["eu-west-1"].region_name == "eu-west-1" && aws_ssoadmin_region.this["eu-west-1"].instance_arn == "arn:aws:sso:::instance/ssoins-1234567890abcdef"
    error_message = "Each Region must be added."
  }
}

run "additional_regions_bad_name" {
  command = plan

  variables {
    additional_regions = ["Ireland"]
  }

  expect_failures = [var.additional_regions]
}

run "additional_regions_null_name" {
  command = plan

  variables {
    additional_regions = [null]
  }

  expect_failures = [var.additional_regions]
}

run "additional_regions_raised_quota" {
  command = plan

  variables {
    additional_regions = ["us-east-1", "us-east-2", "us-west-1", "us-west-2", "eu-west-1", "eu-west-2"]
  }

  assert {
    condition     = length(aws_ssoadmin_region.this) == 6
    error_message = "AWS can raise the quota, so the number must not be fixed."
  }
}

run "all_on" {
  state_key = "toggle"
  command   = apply

  variables {
    groups                    = { g = {} }
    users                     = { "x@example.com" = { given_name = "A", family_name = "B", groups = ["g"] } }
    permission_sets           = { S = { managed_policy_arns = ["arn:aws:iam::aws:policy/ReadOnlyAccess"], customer_managed_policies = [{ name = "p" }], json = "{}", permissions_boundary = { customer_managed_policy = { name = "b" } } } }
    account_access            = { x = { groups = ["g"], permission_sets = ["S"], accounts = ["111122223333"] } }
    applications              = { a = { groups = ["g"], access_scopes = { openid = [] } } }
    trusted_token_issuers     = { i = { issuer_url = "https://a.example.com" } }
    access_control_attributes = { Team = "title" }
    additional_regions        = ["eu-west-1"]
  }

  assert {
    condition     = length(aws_identitystore_group.this) + length(aws_identitystore_user.this) + length(aws_identitystore_group_membership.this) + length(aws_ssoadmin_permission_set.this) + length(aws_ssoadmin_managed_policy_attachment.this) + length(aws_ssoadmin_customer_managed_policy_attachment.this) + length(aws_ssoadmin_permission_set_inline_policy.this) + length(aws_ssoadmin_permissions_boundary_attachment.this) + length(aws_ssoadmin_account_assignment.this) + length(aws_ssoadmin_application.this) + length(aws_ssoadmin_application_assignment_configuration.this) + length(aws_ssoadmin_application_assignment.this) + length(aws_ssoadmin_application_access_scope.this) + length(aws_ssoadmin_trusted_token_issuer.this) + length(aws_ssoadmin_instance_access_control_attributes.this) + length(aws_ssoadmin_region.this) == 16
    error_message = "Every resource must exist."
  }
}

run "all_off" {
  state_key = "toggle"
  command   = apply

  assert {
    condition     = length(aws_identitystore_group.this) + length(aws_identitystore_user.this) + length(aws_identitystore_group_membership.this) + length(aws_ssoadmin_permission_set.this) + length(aws_ssoadmin_managed_policy_attachment.this) + length(aws_ssoadmin_customer_managed_policy_attachment.this) + length(aws_ssoadmin_permission_set_inline_policy.this) + length(aws_ssoadmin_permissions_boundary_attachment.this) + length(aws_ssoadmin_account_assignment.this) + length(aws_ssoadmin_application.this) + length(aws_ssoadmin_application_assignment_configuration.this) + length(aws_ssoadmin_application_assignment.this) + length(aws_ssoadmin_application_access_scope.this) + length(aws_ssoadmin_trusted_token_issuer.this) + length(aws_ssoadmin_instance_access_control_attributes.this) + length(aws_ssoadmin_region.this) + length(output.group_ids) + length(output.permission_set_arns) + length(output.application_arns) + length(output.trusted_token_issuer_arns) == 0
    error_message = "Everything must go away on the same state."
  }
}

run "null_inputs" {
  command = plan

  variables {
    tags                      = null
    groups                    = null
    users                     = null
    permission_sets           = null
    accounts                  = null
    account_access            = null
    applications              = null
    access_control_attributes = null
    trusted_token_issuers     = null
    additional_regions        = null
  }

  assert {
    condition     = length(aws_identitystore_group.this) + length(aws_identitystore_user.this) + length(aws_identitystore_group_membership.this) + length(aws_ssoadmin_permission_set.this) + length(aws_ssoadmin_managed_policy_attachment.this) + length(aws_ssoadmin_customer_managed_policy_attachment.this) + length(aws_ssoadmin_permission_set_inline_policy.this) + length(aws_ssoadmin_permissions_boundary_attachment.this) + length(aws_ssoadmin_account_assignment.this) + length(aws_ssoadmin_application.this) + length(aws_ssoadmin_application_assignment_configuration.this) + length(aws_ssoadmin_application_assignment.this) + length(aws_ssoadmin_application_access_scope.this) + length(aws_ssoadmin_trusted_token_issuer.this) + length(aws_ssoadmin_instance_access_control_attributes.this) + length(aws_ssoadmin_region.this) == 0
    error_message = "Null must mean the default."
  }
}

run "null_object_fields" {
  command = plan

  variables {
    groups                = { g = { description = null } }
    users                 = { "x@example.com" = { given_name = "A", family_name = "B", email = null, display_name = null, title = null, groups = null } }
    permission_sets       = { S = { description = null, session_hours = null, relay_state = null, managed_policy_arns = null, customer_managed_policies = [{ name = "p", path = null }], json = null, statements = { A = { effect = null, actions = ["s3:GetObject"], resources = ["*"], conditions = null } }, permissions_boundary = null, tags = null } }
    account_access        = { x = { groups = null, users = ["x@example.com"], permission_sets = ["S"], accounts = ["111122223333"] } }
    applications          = { a = { name = null, description = null, url = null, enabled = null, assignment_required = null, groups = null, users = null, access_scopes = null } }
    trusted_token_issuers = { i = { issuer_url = "https://a.example.com", claim = null, identity_store_attribute = null } }
  }

  assert {
    condition     = aws_ssoadmin_permission_set.this["S"].session_duration == "PT1H" && jsondecode(aws_ssoadmin_permission_set_inline_policy.this["S"].inline_policy).Statement[0].Effect == "Allow" && aws_ssoadmin_customer_managed_policy_attachment.this["S/p"].customer_managed_policy_reference[0].path == "/" && aws_ssoadmin_application.this["a"].status == "ENABLED" && aws_ssoadmin_application_assignment_configuration.this["a"].assignment_required && aws_ssoadmin_trusted_token_issuer.this["i"].trusted_token_issuer_configuration[0].oidc_jwt_configuration[0].claim_attribute_path == "email" && length(aws_ssoadmin_account_assignment.this) == 1
    error_message = "A null field must take its default."
  }
}

run "environment_unknown" {
  command = plan

  variables {
    environment = "production"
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

run "governance_tags_win" {
  command = plan

  variables {
    tags                  = { Application = "x", Environment = "x", ManagedBy = "x" }
    applications          = { a = {} }
    trusted_token_issuers = { i = { issuer_url = "https://a.example.com" } }
  }

  assert {
    condition     = aws_ssoadmin_application.this["a"].tags == tomap({ Application = "platform", Environment = "prod", Name = "platform-prod-sso-a", ManagedBy = "Terraform" }) && aws_ssoadmin_trusted_token_issuer.this["i"].tags["ManagedBy"] == "Terraform"
    error_message = "Caller tags must not replace governance tags."
  }
}

run "user_details" {
  command = plan

  variables {
    users = {
      "sam@example.com" = {
        given_name         = "Sam"
        middle_name        = "Lee"
        family_name        = "Carter"
        honorific_prefix   = "Dr."
        honorific_suffix   = "Jr."
        nickname           = "Sammy"
        user_type          = "Employee"
        phone_number       = "+1 555 0100"
        locale             = "en-US"
        preferred_language = "en"
        timezone           = "America/New_York"
        profile_url        = "https://people.example.com/sam"
        address            = { street_address = "1 Main Street", locality = "Springfield", region = "NY", postal_code = "10001", country = "US" }
      }
      "jane@example.com" = { given_name = "Jane", family_name = "Doe", address = { country = "IN" } }
      "alex@example.com" = { given_name = "Alex", family_name = "Kim" }
    }
  }

  assert {
    condition     = aws_identitystore_user.this["sam@example.com"].name[0].middle_name == "Lee" && aws_identitystore_user.this["sam@example.com"].name[0].honorific_prefix == "Dr." && aws_identitystore_user.this["sam@example.com"].name[0].honorific_suffix == "Jr."
    error_message = "Every part of the name must reach the user."
  }

  assert {
    condition     = aws_identitystore_user.this["sam@example.com"].nickname == "Sammy" && aws_identitystore_user.this["sam@example.com"].user_type == "Employee" && aws_identitystore_user.this["sam@example.com"].locale == "en-US" && aws_identitystore_user.this["sam@example.com"].preferred_language == "en" && aws_identitystore_user.this["sam@example.com"].timezone == "America/New_York" && aws_identitystore_user.this["sam@example.com"].profile_url == "https://people.example.com/sam"
    error_message = "Every detail must reach the user."
  }

  assert {
    condition     = aws_identitystore_user.this["sam@example.com"].phone_numbers[0].value == "+1 555 0100" && aws_identitystore_user.this["sam@example.com"].phone_numbers[0].primary
    error_message = "The phone number must be the primary one."
  }

  assert {
    condition     = aws_identitystore_user.this["sam@example.com"].addresses[0].street_address == "1 Main Street" && aws_identitystore_user.this["sam@example.com"].addresses[0].locality == "Springfield" && aws_identitystore_user.this["sam@example.com"].addresses[0].region == "NY" && aws_identitystore_user.this["sam@example.com"].addresses[0].postal_code == "10001" && aws_identitystore_user.this["sam@example.com"].addresses[0].country == "US" && aws_identitystore_user.this["sam@example.com"].addresses[0].primary
    error_message = "The address must be the primary one, with every field."
  }

  assert {
    condition     = aws_identitystore_user.this["jane@example.com"].addresses[0].country == "IN" && aws_identitystore_user.this["jane@example.com"].addresses[0].locality == null && length(aws_identitystore_user.this["alex@example.com"].addresses) == 0 && length(aws_identitystore_user.this["alex@example.com"].phone_numbers) == 0 && aws_identitystore_user.this["alex@example.com"].nickname == null
    error_message = "Details that are left out must stay empty."
  }
}

run "users_empty_address" {
  command = plan

  variables {
    users = { "x@example.com" = { given_name = "A", family_name = "B", address = {} } }
  }

  expect_failures = [var.users]
}

run "users_empty_country" {
  command = plan

  variables {
    users = { "x@example.com" = { given_name = "A", family_name = "B", address = { country = "" } } }
  }

  expect_failures = [var.users]
}

run "users_empty_middle_name" {
  command = plan

  variables {
    users = { "x@example.com" = { given_name = "A", family_name = "B", middle_name = "" } }
  }

  expect_failures = [var.users]
}

run "users_empty_honorific_prefix" {
  command = plan

  variables {
    users = { "x@example.com" = { given_name = "A", family_name = "B", honorific_prefix = "" } }
  }

  expect_failures = [var.users]
}

run "users_empty_honorific_suffix" {
  command = plan

  variables {
    users = { "x@example.com" = { given_name = "A", family_name = "B", honorific_suffix = "" } }
  }

  expect_failures = [var.users]
}

run "users_empty_nickname" {
  command = plan

  variables {
    users = { "x@example.com" = { given_name = "A", family_name = "B", nickname = "" } }
  }

  expect_failures = [var.users]
}

run "users_empty_user_type" {
  command = plan

  variables {
    users = { "x@example.com" = { given_name = "A", family_name = "B", user_type = "" } }
  }

  expect_failures = [var.users]
}

run "users_empty_phone_number" {
  command = plan

  variables {
    users = { "x@example.com" = { given_name = "A", family_name = "B", phone_number = "" } }
  }

  expect_failures = [var.users]
}

run "users_empty_locale" {
  command = plan

  variables {
    users = { "x@example.com" = { given_name = "A", family_name = "B", locale = "" } }
  }

  expect_failures = [var.users]
}

run "users_empty_preferred_language" {
  command = plan

  variables {
    users = { "x@example.com" = { given_name = "A", family_name = "B", preferred_language = "" } }
  }

  expect_failures = [var.users]
}

run "users_empty_timezone" {
  command = plan

  variables {
    users = { "x@example.com" = { given_name = "A", family_name = "B", timezone = "" } }
  }

  expect_failures = [var.users]
}

run "users_empty_profile_url" {
  command = plan

  variables {
    users = { "x@example.com" = { given_name = "A", family_name = "B", profile_url = "" } }
  }

  expect_failures = [var.users]
}

run "logs_on" {
  command = apply

  variables {
    kms_key_arn     = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
    sync_error_logs = { create = true, retention_in_days = 30, sync_profile_arn = "arn:aws:identity-sync:us-east-1:111122223333:profile/main" }
  }

  assert {
    condition     = output.log_group_name == module.log_group[0].name && module.log_group[0].kms_key_arn == "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab" && keys(module.log_export[0].log_delivery_ids) == tolist(["sync-errors"])
    error_message = "The logs must go to a log group with your key."
  }
}

run "logs_with_aws_key" {
  command = plan

  variables {
    encryption      = "aws_key"
    sync_error_logs = { create = true, sync_profile_arn = "arn:aws:identity-sync:us-east-1:111122223333:profile/main" }
  }

  assert {
    condition     = length(module.log_group) == 1 && length(module.log_export) == 1
    error_message = "The key of AWS must work without kms_key_arn."
  }

  assert {
    condition     = var.sync_error_logs.retention_in_days == 3
    error_message = "The log group must keep 3 days by default."
  }
}

run "logs_off" {
  command = plan

  assert {
    condition     = length(module.log_group) + length(module.log_export) == 0 && output.log_group_name == null
    error_message = "Logs must be off by default."
  }
}

run "logs_without_key" {
  command = plan

  variables {
    sync_error_logs = { create = true, sync_profile_arn = "arn:aws:identity-sync:us-east-1:111122223333:profile/main" }
  }

  expect_failures = [var.kms_key_arn]
}

run "logs_key_not_used" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
  }

  expect_failures = [var.kms_key_arn]
}

run "logs_key_with_aws_key" {
  command = plan

  variables {
    encryption      = "aws_key"
    kms_key_arn     = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
    sync_error_logs = { create = true, sync_profile_arn = "arn:aws:identity-sync:us-east-1:111122223333:profile/main" }
  }

  expect_failures = [var.kms_key_arn]
}

run "logs_key_alias" {
  command = plan

  variables {
    kms_key_arn     = "alias/logs"
    sync_error_logs = { create = true, sync_profile_arn = "arn:aws:identity-sync:us-east-1:111122223333:profile/main" }
  }

  expect_failures = [var.kms_key_arn]
}

run "logs_encryption" {
  command = plan

  variables {
    encryption = "off"
  }

  expect_failures = [var.encryption]
}

run "logs_retention" {
  command = plan

  variables {
    encryption      = "aws_key"
    sync_error_logs = { create = true, retention_in_days = 8, sync_profile_arn = "arn:aws:identity-sync:us-east-1:111122223333:profile/main" }
  }

  expect_failures = [var.sync_error_logs]
}

run "logs_no_profile" {
  command = plan

  variables {
    encryption      = "aws_key"
    sync_error_logs = { create = true }
  }

  expect_failures = [var.sync_error_logs]
}

run "logs_wrong_profile" {
  command = plan

  variables {
    encryption      = "aws_key"
    sync_error_logs = { create = true, sync_profile_arn = "main" }
  }

  expect_failures = [var.sync_error_logs]
}

run "logs_long_name" {
  command = plan

  variables {
    encryption      = "aws_key"
    name            = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
    sync_error_logs = { create = true, sync_profile_arn = "arn:aws:identity-sync:us-east-1:111122223333:profile/main" }
  }

  expect_failures = [var.sync_error_logs]
}
