mock_provider "aws" {
  mock_resource "aws_ssoadmin_permission_set" {
    defaults = {
      arn = "arn:aws:sso:::permissionSet/ssoins-0123456789abcdef/ps-1111111111111111"
    }
  }

  override_data {
    target = data.aws_ssoadmin_instances.this
    values = {
      arns               = ["arn:aws:sso:::instance/ssoins-0123456789abcdef"]
      identity_store_ids = ["d-1234567890"]
    }
  }
}

variables {
  application = "payments"
  environment = "dev"
  name        = "workforce"
}

# ---------------------------------------------------------------------------
# Baseline (standard 07)
# ---------------------------------------------------------------------------

run "defaults" {
  command = apply

  assert {
    condition     = length(data.aws_ssoadmin_instances.this) == 1
    error_message = "With instance_arn null the module must look up the instance."
  }

  assert {
    condition     = output.instance_arn == "arn:aws:sso:::instance/ssoins-0123456789abcdef"
    error_message = "instance_arn must come from the lookup."
  }

  assert {
    condition     = output.identity_store_id == "d-1234567890"
    error_message = "identity_store_id must come from the lookup."
  }

  assert {
    condition     = length(aws_ssoadmin_permission_set.this) == 0 && length(aws_ssoadmin_account_assignment.this) == 0
    error_message = "The module must create no permission set and no assignment by default."
  }

  assert {
    condition     = output.permission_set_arns == {} && output.account_assignment_ids == {}
    error_message = "Map outputs must be empty by default."
  }

  assert {
    condition     = output.name == "payments-dev-workforce"
    error_message = "name must be application-environment-name."
  }
}

run "defaults_one_set" {
  command = plan

  variables {
    permission_sets = {
      ReadOnly = {}
    }
  }

  assert {
    condition     = aws_ssoadmin_permission_set.this["ReadOnly"].name == "ReadOnly"
    error_message = "The permission set name must be the map key."
  }

  assert {
    condition     = aws_ssoadmin_permission_set.this["ReadOnly"].session_duration == "PT1H"
    error_message = "session_duration must default to PT1H."
  }

  assert {
    condition = aws_ssoadmin_permission_set.this["ReadOnly"].tags == tomap({
      Application = "payments"
      Environment = "dev"
      Name        = "payments-dev-workforce-ReadOnly"
      ManagedBy   = "Terraform"
    })
    error_message = "A permission set must carry exactly the governance tags by default."
  }

  assert {
    condition = (
      length(aws_ssoadmin_managed_policy_attachment.this) == 0 &&
      length(aws_ssoadmin_customer_managed_policy_attachment.this) == 0 &&
      length(aws_ssoadmin_permission_set_inline_policy.this) == 0 &&
      length(aws_ssoadmin_permissions_boundary_attachment.this) == 0
    )
    error_message = "A set with no policies must create no attachment."
  }
}

run "caller_tags" {
  command = plan

  variables {
    tags = { CostCentre = "42" }
    permission_sets = {
      ReadOnly = { tags = { Team = "platform" } }
    }
  }

  assert {
    condition     = aws_ssoadmin_permission_set.this["ReadOnly"].tags["CostCentre"] == "42" && aws_ssoadmin_permission_set.this["ReadOnly"].tags["Team"] == "platform"
    error_message = "Caller tags and per-set tags must be kept."
  }
}

run "tag_precedence" {
  command = plan

  variables {
    tags = { Name = "caller", ManagedBy = "caller", Application = "caller" }
    permission_sets = {
      ReadOnly = { tags = { Environment = "caller" } }
    }
  }

  assert {
    condition = (
      aws_ssoadmin_permission_set.this["ReadOnly"].tags["Name"] == "payments-dev-workforce-ReadOnly" &&
      aws_ssoadmin_permission_set.this["ReadOnly"].tags["ManagedBy"] == "Terraform" &&
      aws_ssoadmin_permission_set.this["ReadOnly"].tags["Application"] == "payments" &&
      aws_ssoadmin_permission_set.this["ReadOnly"].tags["Environment"] == "dev"
    )
    error_message = "Governance tags must win over caller tags."
  }
}

run "environment_label_qa" {
  command = plan

  variables {
    environment = "qa"
  }

  expect_failures = [var.environment]
}

run "environment_label_dev" {
  command = apply

  variables {
    environment     = "dev"
    permission_sets = { ReadOnly = { managed_policy_arns = ["arn:aws:iam::aws:policy/ReadOnlyAccess"] } }
  }

  assert {
    condition     = aws_ssoadmin_permission_set.this["ReadOnly"].session_duration == "PT1H" && length(aws_ssoadmin_managed_policy_attachment.this) == 1
    error_message = "dev must use the same defaults as every environment."
  }
}

run "environment_label_prod" {
  command = apply

  variables {
    environment     = "prod"
    permission_sets = { ReadOnly = { managed_policy_arns = ["arn:aws:iam::aws:policy/ReadOnlyAccess"] } }
  }

  assert {
    condition     = aws_ssoadmin_permission_set.this["ReadOnly"].session_duration == "PT1H" && length(aws_ssoadmin_managed_policy_attachment.this) == 1
    error_message = "prod must use the same defaults as dev."
  }

  assert {
    condition     = output.name == "payments-prod-workforce" && run.environment_label_dev.name == "payments-dev-workforce"
    error_message = "dev and prod may differ only in labels."
  }

  assert {
    condition     = keys(output.permission_set_arns) == keys(run.environment_label_dev.permission_set_arns)
    error_message = "dev and prod must create the same permission sets."
  }
}

run "long_name" {
  command = plan

  variables {
    permission_sets = { "ThisPermissionSetNameIsLongerThan32" = {} }
  }

  expect_failures = [var.permission_sets]
}

# The rendered Name tag <application>-<environment>-<name>-<key> must be at most 256 characters.
# application passes its own pattern; only the Name tag check fails.
run "name_tag_too_long" {
  command = plan

  variables {
    application     = join("-", [for i in range(30) : "abcdefghi"])
    permission_sets = { Admin = {} }
  }

  expect_failures = [var.permission_sets]
}

# A comma is valid in a permission set name but not in an Identity Center tag value.
run "name_tag_comma" {
  command = plan

  variables {
    permission_sets = { "Read,Only" = {} }
  }

  expect_failures = [var.permission_sets]
}

# Positive limit: a rendered Name tag of exactly 256 characters plans.
run "name_tag_at_limit" {
  command = plan

  variables {
    # "payments-dev-" (13) + name (241) + "-A" (2) = 256 characters.
    name            = "${join("-", [for i in range(9) : "abcdefghijklmnopqrstuvwxy"])}-abcdefg"
    permission_sets = { A = {} }
  }

  assert {
    condition     = length(aws_ssoadmin_permission_set.this["A"].tags["Name"]) == 256
    error_message = "The Name tag must be exactly 256 characters in this run."
  }
}

# ---------------------------------------------------------------------------
# Identity Center tag rules on tags and permission_sets.*.tags: key 1 to 128 characters, value at
# most 256, ASCII form of [\p{L}\p{Z}\p{N}_.:/=+\-@], no aws: prefix. Each negative run breaks
# exactly one rule.
# ---------------------------------------------------------------------------

# Positive limits: every allowed character, a 128-character key and a 256-character value pass.
run "tag_rules_at_limits" {
  command = plan

  variables {
    tags = {
      "Cost Centre_1.a:b/c=d+e-f@g"                        = "Team 1_x.y:z/a=b+c-d@e"
      (join("", [for i in range(8) : "abcdefghijklmnop"])) = join("", [for i in range(16) : "ABCDEFGHIJKLMNOP"])
      "Empty"                                              = ""
    }
    permission_sets = {
      ReadOnly = {
        tags = {
          "Owner:team/a=b+c-d@e_f.g h"                         = "x"
          (join("", [for i in range(8) : "qrstuvwxyzabcdef"])) = join("", [for i in range(16) : "0123456789abcdef"])
        }
      }
    }
  }

  assert {
    condition     = length(aws_ssoadmin_permission_set.this["ReadOnly"].tags) == 9
    error_message = "Tags at the character set and length limits must be kept (3 caller, 2 set, 4 governance)."
  }

  assert {
    condition     = aws_ssoadmin_permission_set.this["ReadOnly"].tags["Name"] == "payments-dev-workforce-ReadOnly"
    error_message = "The Name tag rule must still pass with caller tags present."
  }
}

run "tags_comma_in_key" {
  command = plan

  variables {
    tags = { "Cost,Centre" = "42" }
  }

  expect_failures = [var.tags]
}

run "tags_hash_in_value" {
  command = plan

  variables {
    tags = { CostCentre = "#42" }
  }

  expect_failures = [var.tags]
}

run "tags_key_too_long" {
  command = plan

  variables {
    tags = { (join("", [for i in range(129) : "a"])) = "x" }
  }

  expect_failures = [var.tags]
}

run "tags_value_too_long" {
  command = plan

  variables {
    tags = { CostCentre = join("", [for i in range(257) : "a"]) }
  }

  expect_failures = [var.tags]
}

run "tags_aws_prefix" {
  command = plan

  variables {
    tags = { "aws:team" = "platform" }
  }

  expect_failures = [var.tags]
}

run "set_tags_comma_in_value" {
  command = plan

  variables {
    permission_sets = { ReadOnly = { tags = { Team = "platform,ops" } } }
  }

  expect_failures = [var.permission_sets]
}

run "set_tags_hash_in_key" {
  command = plan

  variables {
    permission_sets = { ReadOnly = { tags = { "Team#1" = "platform" } } }
  }

  expect_failures = [var.permission_sets]
}

run "set_tags_key_too_long" {
  command = plan

  variables {
    permission_sets = { ReadOnly = { tags = { (join("", [for i in range(129) : "a"])) = "x" } } }
  }

  expect_failures = [var.permission_sets]
}

run "set_tags_value_too_long" {
  command = plan

  variables {
    permission_sets = { ReadOnly = { tags = { Team = join("", [for i in range(257) : "a"]) } } }
  }

  expect_failures = [var.permission_sets]
}

run "set_tags_aws_prefix" {
  command = plan

  variables {
    permission_sets = { ReadOnly = { tags = { "AWS:team" = "platform" } } }
  }

  expect_failures = [var.permission_sets]
}

# B6 kms_key: not applicable. Identity Center takes no customer managed key for these resources, so
# the module declares no kms_key_arn; this run plans a set with no key input.
run "kms_not_applicable" {
  command = plan

  variables {
    permission_sets = { ReadOnly = {} }
  }

  assert {
    condition     = length(aws_ssoadmin_permission_set.this) == 1
    error_message = "The module must plan without any key input."
  }
}

run "integration_contracts_non_iam_policy" {
  command = plan

  variables {
    permission_sets = { ReadOnly = { managed_policy_arns = ["arn:aws:s3:::example-bucket"] } }
  }

  expect_failures = [var.permission_sets]
}

run "integration_contracts_bad_principal" {
  command = plan

  variables {
    permission_sets = { ReadOnly = {} }
    account_assignments = {
      readers = {
        permission_set_key = "ReadOnly"
        principal_type     = "GROUP"
        principal_id       = "not-a-guid"
        account_id         = "123456789012"
      }
    }
  }

  expect_failures = [var.account_assignments]
}

# B8 alarms and B9 role: not applicable (no CloudWatch metric for these resources, no role created).

# ---------------------------------------------------------------------------
# Positive runs
# ---------------------------------------------------------------------------

run "read_only_instance" {
  command = apply

  variables {
    instance_arn = "arn:aws:sso:::instance/ssoins-fedcba9876543210"
  }

  assert {
    condition     = length(data.aws_ssoadmin_instances.this) == 0
    error_message = "No lookup may run when instance_arn is given."
  }

  assert {
    condition     = output.instance_arn == "arn:aws:sso:::instance/ssoins-fedcba9876543210"
    error_message = "instance_arn must be read back from the input."
  }

  assert {
    condition     = output.identity_store_id == null
    error_message = "identity_store_id must be null when no lookup ran."
  }
}

run "admin_group_set" {
  command = apply

  variables {
    permission_sets = {
      AdministratorAccess = {
        description         = "Administrators"
        session_duration    = "PT2H"
        managed_policy_arns = ["arn:aws:iam::aws:policy/AdministratorAccess"]
      }
    }
    account_assignments = {
      platform-admins-prod = {
        permission_set_key = "AdministratorAccess"
        principal_type     = "GROUP"
        principal_id       = "f81d4fae-7dec-11d0-a765-00a0c91e6bf6"
        account_id         = "123456789012"
      }
    }
  }

  assert {
    condition     = aws_ssoadmin_permission_set.this["AdministratorAccess"].session_duration == "PT2H"
    error_message = "session_duration must be passed through."
  }

  assert {
    condition     = aws_ssoadmin_managed_policy_attachment.this["AdministratorAccess/arn:aws:iam::aws:policy/AdministratorAccess"].managed_policy_arn == "arn:aws:iam::aws:policy/AdministratorAccess"
    error_message = "Managed policy attachments must be keyed by <set>/<policy ARN>."
  }

  assert {
    condition     = aws_ssoadmin_managed_policy_attachment.this["AdministratorAccess/arn:aws:iam::aws:policy/AdministratorAccess"].permission_set_arn == aws_ssoadmin_permission_set.this["AdministratorAccess"].arn
    error_message = "The attachment must target the module's permission set."
  }

  assert {
    condition = (
      aws_ssoadmin_account_assignment.this["platform-admins-prod"].target_type == "AWS_ACCOUNT" &&
      aws_ssoadmin_account_assignment.this["platform-admins-prod"].target_id == "123456789012" &&
      aws_ssoadmin_account_assignment.this["platform-admins-prod"].principal_type == "GROUP" &&
      aws_ssoadmin_account_assignment.this["platform-admins-prod"].instance_arn == "arn:aws:sso:::instance/ssoins-0123456789abcdef"
    )
    error_message = "The assignment must target the account for the group in the looked-up instance."
  }

  assert {
    condition     = aws_ssoadmin_account_assignment.this["platform-admins-prod"].permission_set_arn == output.permission_set_arns["AdministratorAccess"]
    error_message = "The assignment must resolve permission_set_key to the module's set ARN."
  }

  assert {
    condition     = keys(output.account_assignment_ids) == ["platform-admins-prod"]
    error_message = "account_assignment_ids must be keyed by assignment key."
  }
}

run "customer_managed_and_boundary" {
  command = plan

  variables {
    permission_sets = {
      Developer = {
        session_duration          = "PT90M"
        customer_managed_policies = [{ name = "team-read", path = "/teams/" }, { name = "team-write" }]
        permissions_boundary      = { managed_policy_arn = "arn:aws:iam::123456789012:policy/boundaries/developer" }
      }
    }
  }

  assert {
    condition     = aws_ssoadmin_customer_managed_policy_attachment.this["Developer/team-read"].customer_managed_policy_reference[0].path == "/teams/"
    error_message = "Customer managed policy path must be passed through."
  }

  assert {
    condition     = aws_ssoadmin_customer_managed_policy_attachment.this["Developer/team-write"].customer_managed_policy_reference[0].path == "/"
    error_message = "Customer managed policy path must default to /."
  }

  assert {
    condition = (
      aws_ssoadmin_permissions_boundary_attachment.this["Developer"].permissions_boundary[0].managed_policy_arn == "arn:aws:iam::123456789012:policy/boundaries/developer" &&
      length(aws_ssoadmin_permissions_boundary_attachment.this["Developer"].permissions_boundary[0].customer_managed_policy_reference) == 0
    )
    error_message = "A managed boundary must set only managed_policy_arn."
  }
}

run "customer_managed_boundary" {
  command = plan

  variables {
    permission_sets = {
      Developer = {
        permissions_boundary = { customer_managed_policy = { name = "developer-boundary", path = "/boundaries/" } }
      }
    }
  }

  assert {
    condition = (
      aws_ssoadmin_permissions_boundary_attachment.this["Developer"].permissions_boundary[0].managed_policy_arn == null &&
      aws_ssoadmin_permissions_boundary_attachment.this["Developer"].permissions_boundary[0].customer_managed_policy_reference[0].name == "developer-boundary" &&
      aws_ssoadmin_permissions_boundary_attachment.this["Developer"].permissions_boundary[0].customer_managed_policy_reference[0].path == "/boundaries/"
    )
    error_message = "A customer managed boundary must set only the policy reference."
  }
}

run "inline_policy" {
  command = plan

  variables {
    permission_sets = {
      S3Reader = {
        inline_policy = "{\"Version\":\"2012-10-17\",\"Statement\":[{\"Effect\":\"Allow\",\"Action\":[\"s3:GetObject\"],\"Resource\":[\"arn:aws:s3:::example-bucket/*\"]}]}"
      }
    }
  }

  assert {
    condition     = jsondecode(aws_ssoadmin_permission_set_inline_policy.this["S3Reader"].inline_policy).Statement[0].Action[0] == "s3:GetObject"
    error_message = "The inline policy must be passed through."
  }
}

run "existing_set_assignment" {
  command = apply

  variables {
    existing_permission_set_arns = {
      Billing = "arn:aws:sso:::permissionSet/ssoins-0123456789abcdef/ps-0123456789abcdef"
    }
    account_assignments = {
      finance-billing = {
        permission_set_key = "Billing"
        principal_type     = "GROUP"
        principal_id       = "9067e1b0c2-f81d4fae-7dec-11d0-a765-00a0c91e6bf6"
        account_id         = "123456789012"
      }
    }
  }

  assert {
    condition     = aws_ssoadmin_account_assignment.this["finance-billing"].permission_set_arn == "arn:aws:sso:::permissionSet/ssoins-0123456789abcdef/ps-0123456789abcdef"
    error_message = "The assignment must use the existing permission set ARN."
  }

  assert {
    condition     = length(aws_ssoadmin_permission_set.this) == 0 && output.permission_set_arns == {}
    error_message = "permission_set_arns must list only sets this module creates."
  }
}

# ---------------------------------------------------------------------------
# Negative runs (standard 08 section 8.9), one or more per validation block
# ---------------------------------------------------------------------------

run "application_invalid" {
  command = plan

  variables {
    application = "Payments App"
  }

  expect_failures = [var.application]
}

run "name_invalid" {
  command = plan

  variables {
    name = "work_force"
  }

  expect_failures = [var.name]
}

run "tags_over_limit" {
  command = plan

  variables {
    tags = { for index in range(43) : "key${index}" => "value" }
  }

  expect_failures = [var.tags]
}

run "v1_bad_instance_arn" {
  command = plan

  variables {
    instance_arn = "arn:aws:sso:::instance/not-an-instance"
  }

  expect_failures = [var.instance_arn]
}

run "v2_lookup_zero_instances" {
  command = plan

  override_data {
    target = data.aws_ssoadmin_instances.this
    values = {
      arns               = []
      identity_store_ids = []
    }
  }

  expect_failures = [data.aws_ssoadmin_instances.this]
}

run "v2_lookup_two_instances" {
  command = plan

  override_data {
    target = data.aws_ssoadmin_instances.this
    values = {
      arns               = ["arn:aws:sso:::instance/ssoins-0123456789abcdef", "arn:aws:sso:::instance/ssoins-fedcba9876543210"]
      identity_store_ids = ["d-1234567890", "d-0987654321"]
    }
  }

  expect_failures = [data.aws_ssoadmin_instances.this]
}

run "v3_bad_key_characters" {
  command = plan

  variables {
    permission_sets = { "Read Only" = {} }
  }

  expect_failures = [var.permission_sets]
}

# Description and relay state lengths (CreatePermissionSet: Description 1 to 700, RelayState 1 to 240).
run "description_empty" {
  command = plan

  variables {
    permission_sets = { ReadOnly = { description = "" } }
  }

  expect_failures = [var.permission_sets]
}

run "description_over_700" {
  command = plan

  variables {
    permission_sets = { ReadOnly = { description = join("", [for i in range(701) : "d"]) } }
  }

  expect_failures = [var.permission_sets]
}

run "relay_state_empty" {
  command = plan

  variables {
    permission_sets = { ReadOnly = { relay_state = "" } }
  }

  expect_failures = [var.permission_sets]
}

run "relay_state_over_240" {
  command = plan

  variables {
    permission_sets = { ReadOnly = { relay_state = "https://console.aws.amazon.com/${join("", [for i in range(210) : "r"])}" } }
  }

  expect_failures = [var.permission_sets]
}

run "description_and_relay_state_at_limits" {
  command = plan

  variables {
    permission_sets = {
      ReadOnly = {
        description = join("", [for i in range(700) : "d"])
        relay_state = "https://console.aws.amazon.com/${join("", [for i in range(209) : "r"])}"
      }
    }
  }

  assert {
    condition     = length(aws_ssoadmin_permission_set.this["ReadOnly"].description) == 700 && length(aws_ssoadmin_permission_set.this["ReadOnly"].relay_state) == 240
    error_message = "A 700-character description and a 240-character relay_state are accepted."
  }
}

run "v4_malformed_duration" {
  command = plan

  variables {
    permission_sets = { ReadOnly = { session_duration = "1H" } }
  }

  expect_failures = [var.permission_sets]
}

run "v4_duration_over_12_hours" {
  command = plan

  variables {
    permission_sets = { ReadOnly = { session_duration = "PT13H" } }
  }

  expect_failures = [var.permission_sets]
}

run "v4_duration_under_1_hour" {
  command = plan

  variables {
    permission_sets = { ReadOnly = { session_duration = "PT30M" } }
  }

  expect_failures = [var.permission_sets]
}

run "v5_bad_boundary_managed_arn" {
  command = plan

  variables {
    permission_sets = { ReadOnly = { permissions_boundary = { managed_policy_arn = "arn:aws:iam::123456789012:role/not-a-policy" } } }
  }

  expect_failures = [var.permission_sets]
}

run "v6_bad_customer_managed_name" {
  command = plan

  variables {
    permission_sets = { ReadOnly = { customer_managed_policies = [{ name = "bad name" }] } }
  }

  expect_failures = [var.permission_sets]
}

run "v6_bad_customer_managed_path" {
  command = plan

  variables {
    permission_sets = { ReadOnly = { customer_managed_policies = [{ name = "team-read", path = "teams" }] } }
  }

  expect_failures = [var.permission_sets]
}

run "v6_duplicate_customer_managed_name" {
  command = plan

  variables {
    permission_sets = { ReadOnly = { customer_managed_policies = [{ name = "team-read" }, { name = "team-read", path = "/teams/" }] } }
  }

  expect_failures = [var.permission_sets]
}

run "v6_bad_boundary_customer_path" {
  command = plan

  variables {
    permission_sets = { ReadOnly = { permissions_boundary = { customer_managed_policy = { name = "boundary", path = "/no-trailing-slash" } } } }
  }

  expect_failures = [var.permission_sets]
}

run "v7_invalid_json" {
  command = plan

  variables {
    permission_sets = { ReadOnly = { inline_policy = "{not json" } }
  }

  expect_failures = [var.permission_sets]
}

run "v8_boundary_both_forms" {
  command = plan

  variables {
    permission_sets = {
      ReadOnly = {
        permissions_boundary = {
          managed_policy_arn      = "arn:aws:iam::aws:policy/ReadOnlyAccess"
          customer_managed_policy = { name = "boundary" }
        }
      }
    }
  }

  expect_failures = [var.permission_sets]
}

run "v8_boundary_neither_form" {
  command = plan

  variables {
    permission_sets = { ReadOnly = { permissions_boundary = {} } }
  }

  expect_failures = [var.permission_sets]
}

run "set_tags_over_limit" {
  command = plan

  variables {
    tags            = { for index in range(30) : "caller${index}" => "value" }
    permission_sets = { ReadOnly = { tags = { for index in range(13) : "set${index}" => "value" } } }
  }

  expect_failures = [var.permission_sets]
}

run "v9_principal_type_role" {
  command = plan

  variables {
    permission_sets = { ReadOnly = {} }
    account_assignments = {
      readers = {
        permission_set_key = "ReadOnly"
        principal_type     = "ROLE"
        principal_id       = "f81d4fae-7dec-11d0-a765-00a0c91e6bf6"
        account_id         = "123456789012"
      }
    }
  }

  expect_failures = [var.account_assignments]
}

run "v11_account_id_11_digits" {
  command = plan

  variables {
    permission_sets = { ReadOnly = {} }
    account_assignments = {
      readers = {
        permission_set_key = "ReadOnly"
        principal_type     = "GROUP"
        principal_id       = "f81d4fae-7dec-11d0-a765-00a0c91e6bf6"
        account_id         = "12345678901"
      }
    }
  }

  expect_failures = [var.account_assignments]
}

run "v12_unknown_permission_set_key" {
  command = plan

  variables {
    permission_sets = { ReadOnly = {} }
    account_assignments = {
      readers = {
        permission_set_key = "Missing"
        principal_type     = "GROUP"
        principal_id       = "f81d4fae-7dec-11d0-a765-00a0c91e6bf6"
        account_id         = "123456789012"
      }
    }
  }

  expect_failures = [var.account_assignments]
}

run "v13_bad_existing_arn" {
  command = plan

  variables {
    existing_permission_set_arns = { Billing = "arn:aws:sso:::instance/ssoins-0123456789abcdef" }
  }

  expect_failures = [var.existing_permission_set_arns]
}

run "existing_key_overlaps_created_set" {
  command = plan

  variables {
    permission_sets              = { Billing = {} }
    existing_permission_set_arns = { Billing = "arn:aws:sso:::permissionSet/ssoins-0123456789abcdef/ps-0123456789abcdef" }
  }

  expect_failures = [var.existing_permission_set_arns]
}

run "v14_duplicate_tuple" {
  command = plan

  variables {
    permission_sets = { ReadOnly = {} }
    account_assignments = {
      readers = {
        permission_set_key = "ReadOnly"
        principal_type     = "GROUP"
        principal_id       = "f81d4fae-7dec-11d0-a765-00a0c91e6bf6"
        account_id         = "123456789012"
      }
      readers-again = {
        permission_set_key = "ReadOnly"
        principal_type     = "GROUP"
        principal_id       = "F81D4FAE-7DEC-11D0-A765-00A0C91E6BF6"
        account_id         = "123456789012"
      }
    }
  }

  expect_failures = [var.account_assignments]
}

run "v14_duplicate_tuple_via_existing_arns" {
  command = plan

  variables {
    existing_permission_set_arns = {
      Billing      = "arn:aws:sso:::permissionSet/ssoins-0123456789abcdef/ps-0123456789abcdef"
      BillingAlias = "arn:aws:sso:::permissionSet/ssoins-0123456789abcdef/ps-0123456789abcdef"
    }
    account_assignments = {
      finance = {
        permission_set_key = "Billing"
        principal_type     = "GROUP"
        principal_id       = "f81d4fae-7dec-11d0-a765-00a0c91e6bf6"
        account_id         = "123456789012"
      }
      finance-alias = {
        permission_set_key = "BillingAlias"
        principal_type     = "GROUP"
        principal_id       = "f81d4fae-7dec-11d0-a765-00a0c91e6bf6"
        account_id         = "123456789012"
      }
    }
  }

  expect_failures = [var.account_assignments]
}
