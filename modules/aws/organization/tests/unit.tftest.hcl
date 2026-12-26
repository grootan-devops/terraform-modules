variables {
  application = "platform"
  environment = "prod"
  name        = "org"
}

mock_provider "aws" {
  mock_resource "aws_organizations_organization" {
    defaults = {
      id                   = "o-a1b2c3d4e5"
      arn                  = "arn:aws:organizations::111122223333:organization/o-a1b2c3d4e5"
      master_account_id    = "111122223333"
      master_account_email = "aws@example.com"
      roots                = [{ id = "r-ab12", arn = "arn:aws:organizations::111122223333:root/o-a1b2c3d4e5/r-ab12", name = "Root", policy_types = [] }]
    }
  }

  mock_resource "aws_organizations_organizational_unit" {
    defaults = {
      id  = "ou-ab12-00000000"
      arn = "arn:aws:organizations::111122223333:ou/o-a1b2c3d4e5/ou-ab12-00000000"
    }
  }

  mock_resource "aws_organizations_account" {
    defaults = {
      id = "222233334444"
    }
  }

  mock_resource "aws_organizations_policy" {
    defaults = {
      id = "p-abcd1234"
    }
  }

  mock_data "aws_caller_identity" {
    defaults = {
      account_id = "111122223333"
    }
  }

  mock_data "aws_organizations_organization" {
    defaults = {
      id                   = "o-existing000"
      arn                  = "arn:aws:organizations::111122223333:organization/o-existing000"
      master_account_id    = "111122223333"
      master_account_email = "aws@example.com"
      roots                = [{ id = "r-ex01", arn = "arn:aws:organizations::111122223333:root/o-existing000/r-ex01", name = "Root", policy_types = [{ status = "ENABLED", type = "SERVICE_CONTROL_POLICY" }] }]
    }
  }
}

run "defaults" {
  command = plan

  assert {
    condition     = aws_organizations_organization.this[0].feature_set == "ALL" && length(aws_organizations_organization.this[0].aws_service_access_principals) == 0 && length(aws_organizations_organization.this[0].enabled_policy_types) == 0
    error_message = "The organization must have all features and nothing switched on."
  }

  assert {
    condition     = length(aws_organizations_account.this) + length(aws_organizations_policy.this) + length(aws_organizations_policy_attachment.this) + length(aws_organizations_organizational_unit.level_1) + length(aws_organizations_organizational_unit.level_2) + length(aws_organizations_organizational_unit.level_3) + length(aws_organizations_organizational_unit.level_4) + length(aws_organizations_organizational_unit.level_5) + length(aws_organizations_aws_service_access.this) + length(aws_organizations_delegated_administrator.this) + length(aws_organizations_resource_policy.this) + length(aws_organizations_tag.root) + length(aws_iam_organizations_features.this) + length(module.management_account_settings) == 0 && length(data.aws_organizations_organization.existing) == 0
    error_message = "Nothing else may exist by default."
  }
}

run "ou_tree" {
  state_key = "tree"
  command   = apply

  override_resource {
    target = aws_organizations_organizational_unit.level_1
    values = {
      id  = "ou-ab12-11111111"
      arn = "arn:aws:organizations::111122223333:ou/o-a1b2c3d4e5/ou-ab12-11111111"
    }
  }

  override_resource {
    target = aws_organizations_organizational_unit.level_2
    values = {
      id  = "ou-ab12-22222222"
      arn = "arn:aws:organizations::111122223333:ou/o-a1b2c3d4e5/ou-ab12-22222222"
    }
  }

  override_resource {
    target = aws_organizations_organizational_unit.level_3
    values = {
      id  = "ou-ab12-33333333"
      arn = "arn:aws:organizations::111122223333:ou/o-a1b2c3d4e5/ou-ab12-33333333"
    }
  }

  override_resource {
    target = aws_organizations_organizational_unit.level_4
    values = {
      id  = "ou-ab12-44444444"
      arn = "arn:aws:organizations::111122223333:ou/o-a1b2c3d4e5/ou-ab12-44444444"
    }
  }

  override_resource {
    target = aws_organizations_organizational_unit.level_5
    values = {
      id  = "ou-ab12-55555555"
      arn = "arn:aws:organizations::111122223333:ou/o-a1b2c3d4e5/ou-ab12-55555555"
    }
  }

  variables {
    organizational_units = ["security", "workloads", "workloads/prod", "workloads/prod/eu", "workloads/prod/eu/west", "workloads/prod/eu/west/one"]
  }

  assert {
    condition     = keys(aws_organizations_organizational_unit.level_1) == ["security", "workloads"] && keys(aws_organizations_organizational_unit.level_2) == ["workloads/prod"] && keys(aws_organizations_organizational_unit.level_3) == ["workloads/prod/eu"] && keys(aws_organizations_organizational_unit.level_4) == ["workloads/prod/eu/west"] && keys(aws_organizations_organizational_unit.level_5) == ["workloads/prod/eu/west/one"]
    error_message = "Each path must be created at its level."
  }

  assert {
    condition     = aws_organizations_organizational_unit.level_1["workloads"].parent_id == "r-ab12" && aws_organizations_organizational_unit.level_2["workloads/prod"].parent_id == aws_organizations_organizational_unit.level_1["workloads"].id && aws_organizations_organizational_unit.level_3["workloads/prod/eu"].parent_id == aws_organizations_organizational_unit.level_2["workloads/prod"].id && aws_organizations_organizational_unit.level_4["workloads/prod/eu/west"].parent_id == aws_organizations_organizational_unit.level_3["workloads/prod/eu"].id && aws_organizations_organizational_unit.level_5["workloads/prod/eu/west/one"].parent_id == aws_organizations_organizational_unit.level_4["workloads/prod/eu/west"].id
    error_message = "Each OU must be inside its parent."
  }

  assert {
    condition     = aws_organizations_organizational_unit.level_1["workloads"].name == "workloads" && aws_organizations_organizational_unit.level_2["workloads/prod"].name == "prod" && aws_organizations_organizational_unit.level_3["workloads/prod/eu"].name == "eu" && aws_organizations_organizational_unit.level_4["workloads/prod/eu/west"].name == "west" && aws_organizations_organizational_unit.level_5["workloads/prod/eu/west/one"].name == "one"
    error_message = "An OU must be named after the last part of its path."
  }

  assert {
    condition     = alltrue([for path, unit in aws_organizations_organizational_unit.level_1 : unit.tags == tomap({ Application = "platform", Environment = "prod", Name = basename(path), ManagedBy = "Terraform" })]) && alltrue([for path, unit in aws_organizations_organizational_unit.level_2 : unit.tags == tomap({ Application = "platform", Environment = "prod", Name = basename(path), ManagedBy = "Terraform" })]) && alltrue([for path, unit in aws_organizations_organizational_unit.level_3 : unit.tags == tomap({ Application = "platform", Environment = "prod", Name = basename(path), ManagedBy = "Terraform" })]) && alltrue([for path, unit in aws_organizations_organizational_unit.level_4 : unit.tags == tomap({ Application = "platform", Environment = "prod", Name = basename(path), ManagedBy = "Terraform" })]) && alltrue([for path, unit in aws_organizations_organizational_unit.level_5 : unit.tags == tomap({ Application = "platform", Environment = "prod", Name = basename(path), ManagedBy = "Terraform" })])
    error_message = "Every OU must carry the tags."
  }

  assert {
    condition     = keys(output.organizational_unit_ids) == tolist(["security", "workloads", "workloads/prod", "workloads/prod/eu", "workloads/prod/eu/west", "workloads/prod/eu/west/one"]) && output.organizational_unit_arns["workloads/prod"] == aws_organizations_organizational_unit.level_2["workloads/prod"].arn && output.organizational_unit_ids["workloads/prod"] == aws_organizations_organizational_unit.level_2["workloads/prod"].id
    error_message = "The outputs must give each OU by path."
  }
}

run "organizational_units_missing_parent" {
  command = plan

  variables {
    organizational_units = ["workloads/prod"]
  }

  expect_failures = [var.organizational_units]
}

run "organizational_units_six_levels" {
  command = plan

  variables {
    organizational_units = ["a", "a/b", "a/b/c", "a/b/c/d", "a/b/c/d/e", "a/b/c/d/e/f"]
  }

  expect_failures = [var.organizational_units]
}

run "organizational_units_empty_part" {
  command = plan

  variables {
    organizational_units = ["a", "a//b"]
  }

  expect_failures = [var.organizational_units]
}

run "organizational_units_bad_character" {
  command = plan

  variables {
    organizational_units = ["work*"]
  }

  expect_failures = [var.organizational_units]
}

run "organizational_units_null_path" {
  command = plan

  variables {
    organizational_units = [null]
  }

  expect_failures = [var.organizational_units]
}

run "organizational_units_leading_slash" {
  command = plan

  variables {
    organizational_units = ["/a"]
  }

  expect_failures = [var.organizational_units]
}

run "organizational_units_long_name" {
  command = plan

  variables {
    organizational_units = [replace(format("%129s", ""), " ", "a")]
  }

  expect_failures = [var.organizational_units]
}

run "ou_name_at_limit" {
  command = plan

  variables {
    organizational_units = [replace(format("%128s", ""), " ", "a"), "Dev Team"]
  }

  assert {
    condition     = length(aws_organizations_organizational_unit.level_1) == 2
    error_message = "128 characters and spaces must be accepted."
  }
}

run "accounts" {
  state_key = "accounts"
  command   = apply

  override_resource {
    target = aws_organizations_organizational_unit.level_1
    values = {
      id  = "ou-ab12-11111111"
      arn = "arn:aws:organizations::111122223333:ou/o-a1b2c3d4e5/ou-ab12-11111111"
    }
  }

  override_resource {
    target = aws_organizations_organizational_unit.level_2
    values = {
      id  = "ou-ab12-22222222"
      arn = "arn:aws:organizations::111122223333:ou/o-a1b2c3d4e5/ou-ab12-22222222"
    }
  }

  override_resource {
    target = aws_organizations_organizational_unit.level_3
    values = {
      id  = "ou-ab12-33333333"
      arn = "arn:aws:organizations::111122223333:ou/o-a1b2c3d4e5/ou-ab12-33333333"
    }
  }

  override_resource {
    target = aws_organizations_organizational_unit.level_4
    values = {
      id  = "ou-ab12-44444444"
      arn = "arn:aws:organizations::111122223333:ou/o-a1b2c3d4e5/ou-ab12-44444444"
    }
  }

  override_resource {
    target = aws_organizations_organizational_unit.level_5
    values = {
      id  = "ou-ab12-55555555"
      arn = "arn:aws:organizations::111122223333:ou/o-a1b2c3d4e5/ou-ab12-55555555"
    }
  }

  variables {
    tags                 = { Team = "platform" }
    organizational_units = ["workloads", "workloads/prod"]
    accounts = {
      orders  = { email = "orders@example.com", ou = "workloads/prod" }
      sandbox = { email = "sandbox@example.com", name = "Team Sandbox", role_name = "Admin", billing_access = false, close_on_deletion = true, tags = { Owner = "dev", Name = "x" } }
    }
  }

  assert {
    condition     = aws_organizations_account.this["orders"].name == "orders" && aws_organizations_account.this["orders"].email == "orders@example.com" && aws_organizations_account.this["orders"].role_name == "OrganizationAccountAccessRole" && aws_organizations_account.this["orders"].iam_user_access_to_billing == "ALLOW" && !aws_organizations_account.this["orders"].close_on_deletion
    error_message = "An account must use its label and the defaults."
  }

  assert {
    condition     = aws_organizations_account.this["orders"].parent_id == aws_organizations_organizational_unit.level_2["workloads/prod"].id && aws_organizations_account.this["sandbox"].parent_id == "r-ab12"
    error_message = "An account must be in its OU, or in the root without one."
  }

  assert {
    condition     = aws_organizations_account.this["sandbox"].name == "Team Sandbox" && aws_organizations_account.this["sandbox"].role_name == "Admin" && aws_organizations_account.this["sandbox"].iam_user_access_to_billing == "DENY" && aws_organizations_account.this["sandbox"].close_on_deletion
    error_message = "Every field must reach the account."
  }

  assert {
    condition     = aws_organizations_account.this["sandbox"].tags == tomap({ Application = "platform", Environment = "prod", Name = "Team Sandbox", ManagedBy = "Terraform", Team = "platform", Owner = "dev" }) && aws_organizations_account.this["orders"].tags["Name"] == "orders"
    error_message = "Tags must merge, and governance tags must win."
  }

  assert {
    condition     = output.account_ids == tomap({ orders = aws_organizations_account.this["orders"].id, sandbox = aws_organizations_account.this["sandbox"].id })
    error_message = "The output must give each account ID by label."
  }
}

run "accounts_null_entry" {
  command = plan

  variables {
    accounts = { x = null }
  }

  expect_failures = [var.accounts]
}

run "accounts_bad_key" {
  command = plan

  variables {
    accounts = { "Orders" = { email = "x@example.com" } }
  }

  expect_failures = [var.accounts]
}

run "accounts_null_email" {
  command = plan

  variables {
    accounts = { x = { email = null } }
  }

  expect_failures = [var.accounts]
}

run "accounts_bad_email" {
  command = plan

  variables {
    accounts = { x = { email = "x" } }
  }

  expect_failures = [var.accounts]
}

run "accounts_long_email" {
  command = plan

  variables {
    accounts = { x = { email = "${replace(format("%53s", ""), " ", "a")}@example.com" } }
  }

  expect_failures = [var.accounts]
}

run "accounts_long_name" {
  command = plan

  variables {
    accounts = { x = { email = "x@example.com", name = replace(format("%51s", ""), " ", "n") } }
  }

  expect_failures = [var.accounts]
}

run "accounts_unknown_ou" {
  command = plan

  variables {
    accounts = { x = { email = "x@example.com", ou = "nope" } }
  }

  expect_failures = [var.accounts]
}

run "accounts_bad_role_name" {
  command = plan

  variables {
    accounts = { x = { email = "x@example.com", role_name = "a b" } }
  }

  expect_failures = [var.accounts]
}

run "accounts_aws_tag" {
  command = plan

  variables {
    accounts = { x = { email = "x@example.com", tags = { "aws:x" = "y" } } }
  }

  expect_failures = [var.accounts]
}

run "accounts_too_many_tags" {
  command = plan

  variables {
    accounts = { x = { email = "x@example.com", tags = { for i in range(47) : "k${i}" => "v" } } }
  }

  expect_failures = [var.accounts]
}

run "accounts_same_email" {
  command = plan

  variables {
    accounts = { a = { email = "x@example.com" }, b = { email = "X@example.com" } }
  }

  expect_failures = [var.accounts]
}

run "account_limits" {
  command = plan

  variables {
    accounts = { x = { email = "${replace(format("%52s", ""), " ", "a")}@example.com", name = replace(format("%50s", ""), " ", "n"), tags = { for i in range(46) : "k${i}" => "v" } } }
  }

  assert {
    condition     = length(aws_organizations_account.this["x"].name) == 50 && length(aws_organizations_account.this["x"].email) == 64 && length(aws_organizations_account.this["x"].tags) == 50
    error_message = "The highest values must be accepted."
  }
}

run "management_email_reused" {
  command = plan

  variables {
    create_organization = false
    accounts            = { x = { email = "AWS@example.com" } }
  }

  expect_failures = [aws_organizations_account.this]
}

run "policies" {
  state_key = "policies"
  command   = apply

  override_resource {
    target = aws_organizations_organizational_unit.level_1
    values = {
      id  = "ou-ab12-11111111"
      arn = "arn:aws:organizations::111122223333:ou/o-a1b2c3d4e5/ou-ab12-11111111"
    }
  }

  override_resource {
    target = aws_organizations_organizational_unit.level_2
    values = {
      id  = "ou-ab12-22222222"
      arn = "arn:aws:organizations::111122223333:ou/o-a1b2c3d4e5/ou-ab12-22222222"
    }
  }

  override_resource {
    target = aws_organizations_organizational_unit.level_3
    values = {
      id  = "ou-ab12-33333333"
      arn = "arn:aws:organizations::111122223333:ou/o-a1b2c3d4e5/ou-ab12-33333333"
    }
  }

  override_resource {
    target = aws_organizations_organizational_unit.level_4
    values = {
      id  = "ou-ab12-44444444"
      arn = "arn:aws:organizations::111122223333:ou/o-a1b2c3d4e5/ou-ab12-44444444"
    }
  }

  override_resource {
    target = aws_organizations_organizational_unit.level_5
    values = {
      id  = "ou-ab12-55555555"
      arn = "arn:aws:organizations::111122223333:ou/o-a1b2c3d4e5/ou-ab12-55555555"
    }
  }

  variables {
    tags                 = { Team = "platform" }
    organizational_units = ["workloads", "workloads/prod"]
    accounts             = { orders = { email = "orders@example.com" } }
    policies = {
      protect-org = {
        description = "Keep accounts in the organization."
        root        = true
        statements = {
          DenyLeave = { actions = ["organizations:LeaveOrganization"] }
          Regions = {
            not_actions = ["iam:*", "sts:*"]
            conditions = [
              { test = "StringNotEquals", variable = "aws:RequestedRegion", values = ["us-east-1", "eu-west-1"] },
              { test = "ArnNotLike", variable = "aws:PrincipalArn", values = ["arn:aws:iam::*:role/Admin"] },
              { test = "ArnNotLike", variable = "aws:SourceArn", values = ["arn:aws:iam::*:role/B"] },
            ]
          }
        }
      }
      only-org = {
        type       = "RESOURCE_CONTROL_POLICY"
        ous        = ["workloads", "workloads/prod"]
        accounts   = ["orders", "444455556666"]
        statements = { OnlyOrg = { actions = ["s3:*"], resources = ["arn:aws:s3:::*"] } }
      }
      tags = { type = "TAG_POLICY", json = "{ \"tags\" : { } }" }
    }
  }

  assert {
    condition = aws_organizations_policy.this["protect-org"].content == jsonencode({
      Version = "2012-10-17"
      Statement = [
        { Sid = "DenyLeave", Effect = "Deny", Action = ["organizations:LeaveOrganization"], Resource = ["*"] },
        {
          Sid       = "Regions"
          Effect    = "Deny"
          NotAction = ["iam:*", "sts:*"]
          Resource  = ["*"]
          Condition = {
            StringNotEquals = { "aws:RequestedRegion" = ["us-east-1", "eu-west-1"] }
            ArnNotLike      = { "aws:PrincipalArn" = ["arn:aws:iam::*:role/Admin"], "aws:SourceArn" = ["arn:aws:iam::*:role/B"] }
          }
        },
      ]
    })
    error_message = "SCP statements must become this document."
  }

  assert {
    condition     = aws_organizations_policy.this["only-org"].content == jsonencode({ Version = "2012-10-17", Statement = [{ Sid = "OnlyOrg", Effect = "Deny", Principal = "*", Action = ["s3:*"], Resource = ["arn:aws:s3:::*"] }] })
    error_message = "An RCP statement must have the principal *."
  }

  assert {
    condition     = aws_organizations_policy.this["tags"].content == "{\"tags\":{}}"
    error_message = "json must be saved without white space, because AWS counts it."
  }

  assert {
    condition     = aws_organizations_policy.this["protect-org"].type == "SERVICE_CONTROL_POLICY" && aws_organizations_policy.this["protect-org"].description == "Keep accounts in the organization." && aws_organizations_policy.this["protect-org"].name == "protect-org" && aws_organizations_policy.this["tags"].type == "TAG_POLICY" && aws_organizations_policy.this["tags"].description == ""
    error_message = "Name, type and description must reach the policy."
  }

  assert {
    condition     = aws_organizations_policy.this["tags"].tags == tomap({ Application = "platform", Environment = "prod", Name = "tags", ManagedBy = "Terraform", Team = "platform" })
    error_message = "The policy must carry the tags."
  }

  assert {
    condition     = keys(aws_organizations_policy_attachment.this) == ["only-org/account/444455556666", "only-org/account/orders", "only-org/ou/workloads", "only-org/ou/workloads/prod", "protect-org/root"]
    error_message = "Each target must be one attachment."
  }

  assert {
    condition     = aws_organizations_policy_attachment.this["protect-org/root"].target_id == "r-ab12" && aws_organizations_policy_attachment.this["only-org/ou/workloads/prod"].target_id == aws_organizations_organizational_unit.level_2["workloads/prod"].id && aws_organizations_policy_attachment.this["only-org/account/orders"].target_id == aws_organizations_account.this["orders"].id && aws_organizations_policy_attachment.this["only-org/account/444455556666"].target_id == "444455556666" && aws_organizations_policy_attachment.this["protect-org/root"].policy_id == aws_organizations_policy.this["protect-org"].id && aws_organizations_policy_attachment.this["only-org/ou/workloads"].policy_id == aws_organizations_policy.this["only-org"].id
    error_message = "Each attachment must join the right policy and target."
  }

  assert {
    condition     = aws_organizations_organization.this[0].enabled_policy_types == toset(["RESOURCE_CONTROL_POLICY", "SERVICE_CONTROL_POLICY", "TAG_POLICY"])
    error_message = "The types in use must be switched on."
  }
}

run "policies_null_entry" {
  command = plan

  variables {
    policies = { x = null }
  }

  expect_failures = [var.policies]
}

run "policies_bad_key" {
  command = plan

  variables {
    policies = { "a b" = { statements = { A = { actions = ["s3:GetObject"] } } } }
  }

  expect_failures = [var.policies]
}

run "policies_unknown_type" {
  command = plan

  variables {
    policies = { x = { type = "X", json = "{}" } }
  }

  expect_failures = [var.policies]
}

run "policies_long_description" {
  command = plan

  variables {
    policies = { x = { statements = { A = { actions = ["s3:GetObject"] } }, description = replace(format("%513s", ""), " ", "d") } }
  }

  expect_failures = [var.policies]
}

run "policies_neither" {
  command = plan

  variables {
    policies = { x = { root = true } }
  }

  expect_failures = [var.policies]
}

run "policies_both" {
  command = plan

  variables {
    policies = { x = { statements = { A = { actions = ["s3:GetObject"] } }, json = "{}" } }
  }

  expect_failures = [var.policies]
}

run "policies_not_json" {
  command = plan

  variables {
    policies = { x = { json = "x" } }
  }

  expect_failures = [var.policies]
}

run "policies_json_array" {
  command = plan

  variables {
    policies = { x = { json = "[]" } }
  }

  expect_failures = [var.policies]
}

run "policies_statements_for_tag_policy" {
  command = plan

  variables {
    policies = { x = { type = "TAG_POLICY", statements = { A = { actions = ["s3:GetObject"] } } } }
  }

  expect_failures = [var.policies]
}

run "policies_bad_sid" {
  command = plan

  variables {
    policies = { x = { statements = { "a-b" = { actions = ["s3:GetObject"] } } } }
  }

  expect_failures = [var.policies]
}

run "policies_bad_effect" {
  command = plan

  variables {
    policies = { x = { statements = { A = { effect = "deny", actions = ["s3:GetObject"] } } } }
  }

  expect_failures = [var.policies]
}

run "policies_no_actions" {
  command = plan

  variables {
    policies = { x = { statements = { A = { resources = ["*"] } } } }
  }

  expect_failures = [var.policies]
}

run "policies_both_actions" {
  command = plan

  variables {
    policies = { x = { statements = { A = { actions = ["s3:GetObject"], not_actions = ["iam:*"] } } } }
  }

  expect_failures = [var.policies]
}

run "policies_malformed_action" {
  command = plan

  variables {
    policies = { x = { statements = { A = { actions = ["s3"] } } } }
  }

  expect_failures = [var.policies]
}

run "policies_no_resources" {
  command = plan

  variables {
    policies = { x = { statements = { A = { actions = ["s3:GetObject"], resources = [] } } } }
  }

  expect_failures = [var.policies]
}

run "policies_bad_resource" {
  command = plan

  variables {
    policies = { x = { statements = { A = { actions = ["s3:GetObject"], resources = ["bucket"] } } } }
  }

  expect_failures = [var.policies]
}

run "policies_condition_no_values" {
  command = plan

  variables {
    policies = { x = { statements = { A = { actions = ["s3:GetObject"], conditions = [{ test = "Bool", variable = "aws:SecureTransport", values = [] }] } } } }
  }

  expect_failures = [var.policies]
}

run "policies_condition_twice" {
  command = plan

  variables {
    policies = { x = { statements = { A = { actions = ["s3:GetObject"], conditions = [{ test = "Bool", variable = "aws:SecureTransport", values = ["true"] }, { test = "Bool", variable = "AWS:securetransport", values = ["false"] }] } } } }
  }

  expect_failures = [var.policies]
}

run "policies_rcp_allow" {
  command = plan

  variables {
    policies = { x = { type = "RESOURCE_CONTROL_POLICY", statements = { A = { effect = "Allow", actions = ["s3:GetObject"] } } } }
  }

  expect_failures = [var.policies]
}

run "policies_rcp_not_actions" {
  command = plan

  variables {
    policies = { x = { type = "RESOURCE_CONTROL_POLICY", statements = { A = { not_actions = ["s3:*"] } } } }
  }

  expect_failures = [var.policies]
}

run "policies_rcp_any_action" {
  command = plan

  variables {
    policies = { x = { type = "RESOURCE_CONTROL_POLICY", statements = { A = { actions = ["*"] } } } }
  }

  expect_failures = [var.policies]
}

run "policies_unknown_ou" {
  command = plan

  variables {
    policies = { x = { statements = { A = { actions = ["s3:GetObject"] } }, ous = ["nope"] } }
  }

  expect_failures = [var.policies]
}

run "policies_unknown_account" {
  command = plan

  variables {
    policies = { x = { statements = { A = { actions = ["s3:GetObject"] } }, accounts = ["nope"] } }
  }

  expect_failures = [var.policies]
}

run "scp_allow_all" {
  command = plan

  variables {
    policies = { x = { statements = { A = { effect = "Allow", actions = ["*"] } } } }
  }

  assert {
    condition     = jsondecode(aws_organizations_policy.this["x"].content).Statement[0].Effect == "Allow"
    error_message = "An SCP may use Allow, for an allow list."
  }
}

run "service_control_size_at_limit" {
  command = plan

  variables {
    policies = { x = { type = "SERVICE_CONTROL_POLICY", json = "{\"a\":\"${replace(format("%10232s", ""), " ", "x")}\"}" } }
  }

  assert {
    condition     = length(aws_organizations_policy.this["x"].content) == 10240
    error_message = "10240 characters must be accepted."
  }
}

run "service_control_size_too_large" {
  command = plan

  variables {
    policies = { x = { type = "SERVICE_CONTROL_POLICY", json = "{\"a\":\"${replace(format("%10233s", ""), " ", "x")}\"}" } }
  }

  expect_failures = [aws_organizations_policy.this]
}

run "resource_control_size_at_limit" {
  command = plan

  variables {
    policies = { x = { type = "RESOURCE_CONTROL_POLICY", json = "{\"a\":\"${replace(format("%5112s", ""), " ", "x")}\"}" } }
  }

  assert {
    condition     = length(aws_organizations_policy.this["x"].content) == 5120
    error_message = "5120 characters must be accepted."
  }
}

run "resource_control_size_too_large" {
  command = plan

  variables {
    policies = { x = { type = "RESOURCE_CONTROL_POLICY", json = "{\"a\":\"${replace(format("%5113s", ""), " ", "x")}\"}" } }
  }

  expect_failures = [aws_organizations_policy.this]
}

run "aiservices_opt_out_size_at_limit" {
  command = plan

  variables {
    policies = { x = { type = "AISERVICES_OPT_OUT_POLICY", json = "{\"a\":\"${replace(format("%2492s", ""), " ", "x")}\"}" } }
  }

  assert {
    condition     = length(aws_organizations_policy.this["x"].content) == 2500
    error_message = "2500 characters must be accepted."
  }
}

run "aiservices_opt_out_size_too_large" {
  command = plan

  variables {
    policies = { x = { type = "AISERVICES_OPT_OUT_POLICY", json = "{\"a\":\"${replace(format("%2493s", ""), " ", "x")}\"}" } }
  }

  expect_failures = [aws_organizations_policy.this]
}

run "backup_size_at_limit" {
  command = plan

  variables {
    policies = { x = { type = "BACKUP_POLICY", json = "{\"a\":\"${replace(format("%9992s", ""), " ", "x")}\"}" } }
  }

  assert {
    condition     = length(aws_organizations_policy.this["x"].content) == 10000
    error_message = "10000 characters must be accepted."
  }
}

run "backup_size_too_large" {
  command = plan

  variables {
    policies = { x = { type = "BACKUP_POLICY", json = "{\"a\":\"${replace(format("%9993s", ""), " ", "x")}\"}" } }
  }

  expect_failures = [aws_organizations_policy.this]
}

run "service_control_attachments_at_limit" {
  command = plan

  variables {
    policies = { for i in range(9) : "p${i}" => { type = "SERVICE_CONTROL_POLICY", json = "{}", root = true } }
  }

  assert {
    condition     = length(aws_organizations_policy_attachment.this) == 9
    error_message = "9 policies on one target must be accepted. FullAWSAccess of AWS takes the tenth place."
  }
}

run "service_control_attachments_too_many" {
  command = plan

  variables {
    policies = { for i in range(10) : "p${i}" => { type = "SERVICE_CONTROL_POLICY", json = "{}", root = true } }
  }

  expect_failures = [aws_organizations_policy_attachment.this]
}

run "resource_control_attachments_at_limit" {
  command = plan

  variables {
    policies = { for i in range(4) : "p${i}" => { type = "RESOURCE_CONTROL_POLICY", json = "{}", root = true } }
  }

  assert {
    condition     = length(aws_organizations_policy_attachment.this) == 4
    error_message = "4 policies on one target must be accepted."
  }
}

run "resource_control_attachments_too_many" {
  command = plan

  variables {
    policies = { for i in range(5) : "p${i}" => { type = "RESOURCE_CONTROL_POLICY", json = "{}", root = true } }
  }

  expect_failures = [aws_organizations_policy_attachment.this]
}

run "chatbot_attachments_at_limit" {
  command = plan

  variables {
    policies = { for i in range(5) : "p${i}" => { type = "CHATBOT_POLICY", json = "{}", root = true } }
  }

  assert {
    condition     = length(aws_organizations_policy_attachment.this) == 5
    error_message = "5 policies on one target must be accepted."
  }
}

run "chatbot_attachments_too_many" {
  command = plan

  variables {
    policies = { for i in range(6) : "p${i}" => { type = "CHATBOT_POLICY", json = "{}", root = true } }
  }

  expect_failures = [aws_organizations_policy_attachment.this]
}

run "aiservices_opt_out_attachments_at_limit" {
  command = plan

  variables {
    policies = { for i in range(5) : "p${i}" => { type = "AISERVICES_OPT_OUT_POLICY", json = "{}", root = true } }
  }

  assert {
    condition     = length(aws_organizations_policy_attachment.this) == 5
    error_message = "5 policies on one target must be accepted."
  }
}

run "aiservices_opt_out_attachments_too_many" {
  command = plan

  variables {
    policies = { for i in range(6) : "p${i}" => { type = "AISERVICES_OPT_OUT_POLICY", json = "{}", root = true } }
  }

  expect_failures = [aws_organizations_policy_attachment.this]
}

run "tag_attachments_at_limit" {
  command = plan

  variables {
    policies = { for i in range(10) : "p${i}" => { type = "TAG_POLICY", json = "{}", root = true } }
  }

  assert {
    condition     = length(aws_organizations_policy_attachment.this) == 10
    error_message = "10 policies on one target must be accepted."
  }
}

run "tag_attachments_too_many" {
  command = plan

  variables {
    policies = { for i in range(11) : "p${i}" => { type = "TAG_POLICY", json = "{}", root = true } }
  }

  expect_failures = [aws_organizations_policy_attachment.this]
}

run "attachment_limit_is_per_target" {
  command = plan

  variables {
    organizational_units = ["a"]
    policies             = merge({ for i in range(4) : "r${i}" => { type = "RESOURCE_CONTROL_POLICY", json = "{}", root = true } }, { for i in range(4) : "o${i}" => { type = "RESOURCE_CONTROL_POLICY", json = "{}", ous = ["a"] } })
  }

  assert {
    condition     = length(aws_organizations_policy_attachment.this) == 8
    error_message = "Each target must have its own limit."
  }
}

run "trusted_services" {
  state_key = "services"
  command   = apply

  variables {
    trusted_services         = ["sso.amazonaws.com"]
    additional_policy_types  = ["GUARDDUTY_POLICY", "INSPECTOR_POLICY", "SECURITYHUB_POLICY"]
    root_access_features     = ["RootCredentialsManagement", "RootSessions"]
    accounts                 = { security = { email = "security@example.com" } }
    delegated_administrators = { security = ["config.amazonaws.com", "macie.amazonaws.com"], "444455556666" = ["config.amazonaws.com"] }
  }

  assert {
    condition     = aws_organizations_organization.this[0].aws_service_access_principals == toset(["config.amazonaws.com", "guardduty.amazonaws.com", "iam.amazonaws.com", "inspector2.amazonaws.com", "macie.amazonaws.com", "securityhub.amazonaws.com", "sso.amazonaws.com"])
    error_message = "Every service that a feature needs must be trusted."
  }

  assert {
    condition     = aws_organizations_organization.this[0].enabled_policy_types == toset(["GUARDDUTY_POLICY", "INSPECTOR_POLICY", "SECURITYHUB_POLICY"])
    error_message = "Additional types must be switched on."
  }

  assert {
    condition     = aws_organizations_delegated_administrator.this["security/config.amazonaws.com"].account_id == aws_organizations_account.this["security"].id && aws_organizations_delegated_administrator.this["security/macie.amazonaws.com"].service_principal == "macie.amazonaws.com" && aws_organizations_delegated_administrator.this["444455556666/config.amazonaws.com"].account_id == "444455556666" && length(aws_organizations_delegated_administrator.this) == 3
    error_message = "Each account must manage its services."
  }

  assert {
    condition     = aws_iam_organizations_features.this[0].enabled_features == toset(["RootCredentialsManagement", "RootSessions"])
    error_message = "Central root access must be on."
  }

  assert {
    condition     = length(aws_organizations_aws_service_access.this) == 0
    error_message = "The organization itself must hold the trusted services."
  }
}

run "trusted_services_bad_name" {
  command = plan

  variables {
    trusted_services = ["sso"]
  }

  expect_failures = [var.trusted_services]
}

run "trusted_services_null_name" {
  command = plan

  variables {
    trusted_services = [null]
  }

  expect_failures = [var.trusted_services]
}

run "additional_policy_types_unknown" {
  command = plan

  variables {
    additional_policy_types = ["X"]
  }

  expect_failures = [var.additional_policy_types]
}

run "additional_policy_types_null_type" {
  command = plan

  variables {
    additional_policy_types = [null]
  }

  expect_failures = [var.additional_policy_types]
}

run "delegated_administrators_unknown_account" {
  command = plan

  variables {
    delegated_administrators = { nope = ["config.amazonaws.com"] }
  }

  expect_failures = [var.delegated_administrators]
}

run "delegated_administrators_no_services" {
  command = plan

  variables {
    delegated_administrators = { "444455556666" = [] }
  }

  expect_failures = [var.delegated_administrators]
}

run "delegated_administrators_bad_service" {
  command = plan

  variables {
    delegated_administrators = { "444455556666" = ["config"] }
  }

  expect_failures = [var.delegated_administrators]
}

run "delegated_administrators_null_services" {
  command = plan

  variables {
    delegated_administrators = { "444455556666" = null }
  }

  expect_failures = [var.delegated_administrators]
}

run "root_access_features_unknown" {
  command = plan

  variables {
    root_access_features = ["X"]
  }

  expect_failures = [var.root_access_features]
}

run "resource_policy_and_root_tags" {
  state_key = "rootpolicy"
  command   = apply

  variables {
    resource_policy_json = "{\"Version\":\"2012-10-17\",\"Statement\":[]}"
    root_tags            = { Owner = "platform" }
  }

  assert {
    condition     = aws_organizations_resource_policy.this[0].content == "{\"Version\":\"2012-10-17\",\"Statement\":[]}" && aws_organizations_resource_policy.this[0].tags == tomap({ Application = "platform", Environment = "prod", Name = "platform-prod-org", ManagedBy = "Terraform" })
    error_message = "The resource policy must have the content and tags."
  }

  assert {
    condition     = aws_organizations_tag.root["Owner"].resource_id == "r-ab12" && aws_organizations_tag.root["Owner"].key == "Owner" && aws_organizations_tag.root["Owner"].value == "platform"
    error_message = "The tag must be on the root."
  }
}

run "resource_policy_at_limit" {
  command = plan

  variables {
    resource_policy_json = "{\"a\":\"${replace(format("%39992s", ""), " ", "x")}\"}"
  }

  assert {
    condition     = length(aws_organizations_resource_policy.this[0].content) == 40000
    error_message = "40,000 characters must be accepted."
  }
}

run "resource_policy_json_too_large" {
  command = plan

  variables {
    resource_policy_json = "{\"a\":\"${replace(format("%39993s", ""), " ", "x")}\"}"
  }

  expect_failures = [var.resource_policy_json]
}

run "resource_policy_json_not_json" {
  command = plan

  variables {
    resource_policy_json = "x"
  }

  expect_failures = [var.resource_policy_json]
}

run "root_tags_too_many" {
  command = plan

  variables {
    root_tags = { for i in range(51) : "k${i}" => "v" }
  }

  expect_failures = [var.root_tags]
}

run "root_tags_aws_prefix" {
  command = plan

  variables {
    root_tags = { "aws:x" = "v" }
  }

  expect_failures = [var.root_tags]
}

run "root_tags_null_value" {
  command = plan

  variables {
    root_tags = { x = null }
  }

  expect_failures = [var.root_tags]
}

run "root_tags_long_value" {
  command = plan

  variables {
    root_tags = { x = replace(format("%257s", ""), " ", "v") }
  }

  expect_failures = [var.root_tags]
}

run "management_account_settings" {
  state_key = "settings"
  command   = apply

  variables {
    management_account_settings = { account_alias = { enabled = true }, password_policy = { minimum_length = 20 }, sts_token_version = "v2Token", outbound_federation_enabled = true }
  }

  assert {
    condition     = length(module.management_account_settings) == 1 && output.outbound_federation_issuer_url == module.management_account_settings[0].outbound_federation_issuer_url && output.outbound_federation_issuer_url != null
    error_message = "The settings must reach the submodule."
  }
}

run "existing_organization" {
  command = plan

  variables {
    create_organization  = false
    trusted_services     = ["sso.amazonaws.com"]
    organizational_units = ["workloads"]
    accounts             = { orders = { email = "orders@example.com" } }
    policies             = { p = { root = true, statements = { A = { actions = ["s3:GetObject"] } } } }
    root_tags            = { a = "b" }
  }

  assert {
    condition     = length(aws_organizations_organization.this) == 0 && keys(aws_organizations_aws_service_access.this) == ["sso.amazonaws.com"] && aws_organizations_aws_service_access.this["sso.amazonaws.com"].service_principal == "sso.amazonaws.com"
    error_message = "The organization must not be created, and each service must be trusted on its own."
  }

  assert {
    condition     = aws_organizations_organizational_unit.level_1["workloads"].parent_id == "r-ex01" && aws_organizations_account.this["orders"].parent_id == "r-ex01" && aws_organizations_policy_attachment.this["p/root"].target_id == "r-ex01"
    error_message = "Everything must go into the existing root."
  }

  assert {
    condition     = output.id == "o-existing000" && output.arn == "arn:aws:organizations::111122223333:organization/o-existing000"
    error_message = "The outputs must describe the existing organization."
  }
}

run "existing_organization_type_off" {
  command = plan

  variables {
    create_organization = false
    policies            = { p = { type = "TAG_POLICY", json = "{}" } }
  }

  expect_failures = [aws_organizations_policy.this]
}

run "existing_organization_member_account" {
  command = plan

  override_data {
    target = data.aws_organizations_organization.existing
    values = { master_account_id = "444455556666", master_account_email = "x@example.com", roots = [{ id = "r-ex01", arn = "a", name = "Root", policy_types = [] }] }
  }

  variables {
    create_organization = false
  }

  expect_failures = [data.aws_organizations_organization.existing]
}

run "all_on" {
  state_key = "toggle"
  command   = apply

  variables {
    organizational_units        = ["a", "a/b"]
    accounts                    = { x = { email = "x@example.com" } }
    policies                    = { p = { root = true, statements = { A = { actions = ["s3:GetObject"] } } } }
    delegated_administrators    = { x = ["config.amazonaws.com"] }
    root_access_features        = ["RootSessions"]
    resource_policy_json        = "{}"
    root_tags                   = { a = "b" }
    management_account_settings = {}
  }

  assert {
    condition     = length(aws_organizations_account.this) + length(aws_organizations_policy.this) + length(aws_organizations_policy_attachment.this) + length(aws_organizations_organizational_unit.level_1) + length(aws_organizations_organizational_unit.level_2) + length(aws_organizations_organizational_unit.level_3) + length(aws_organizations_organizational_unit.level_4) + length(aws_organizations_organizational_unit.level_5) + length(aws_organizations_aws_service_access.this) + length(aws_organizations_delegated_administrator.this) + length(aws_organizations_resource_policy.this) + length(aws_organizations_tag.root) + length(aws_iam_organizations_features.this) + length(module.management_account_settings) == 10
    error_message = "Every optional resource must exist."
  }

  assert {
    condition     = output.id == "o-a1b2c3d4e5" && output.arn == "arn:aws:organizations::111122223333:organization/o-a1b2c3d4e5" && output.outbound_federation_issuer_url == null
    error_message = "The outputs must describe the organization."
  }
}

run "all_off" {
  state_key = "toggle"
  command   = apply

  assert {
    condition     = length(aws_organizations_account.this) + length(aws_organizations_policy.this) + length(aws_organizations_policy_attachment.this) + length(aws_organizations_organizational_unit.level_1) + length(aws_organizations_organizational_unit.level_2) + length(aws_organizations_organizational_unit.level_3) + length(aws_organizations_organizational_unit.level_4) + length(aws_organizations_organizational_unit.level_5) + length(aws_organizations_aws_service_access.this) + length(aws_organizations_delegated_administrator.this) + length(aws_organizations_resource_policy.this) + length(aws_organizations_tag.root) + length(aws_iam_organizations_features.this) + length(module.management_account_settings) == 0 && length(aws_organizations_organization.this) == 1 && length(output.account_ids) + length(output.organizational_unit_ids) + length(output.organizational_unit_arns) == 0
    error_message = "Everything optional must go away, and the organization must stay."
  }
}

run "null_inputs" {
  command = plan

  variables {
    tags                        = null
    create_organization         = null
    trusted_services            = null
    organizational_units        = null
    accounts                    = null
    policies                    = null
    additional_policy_types     = null
    delegated_administrators    = null
    root_access_features        = null
    resource_policy_json        = null
    root_tags                   = null
    management_account_settings = null
  }

  assert {
    condition     = length(aws_organizations_account.this) + length(aws_organizations_policy.this) + length(aws_organizations_policy_attachment.this) + length(aws_organizations_organizational_unit.level_1) + length(aws_organizations_organizational_unit.level_2) + length(aws_organizations_organizational_unit.level_3) + length(aws_organizations_organizational_unit.level_4) + length(aws_organizations_organizational_unit.level_5) + length(aws_organizations_aws_service_access.this) + length(aws_organizations_delegated_administrator.this) + length(aws_organizations_resource_policy.this) + length(aws_organizations_tag.root) + length(aws_iam_organizations_features.this) + length(module.management_account_settings) == 0 && length(aws_organizations_organization.this) == 1
    error_message = "Null must mean the default."
  }
}

run "null_object_fields" {
  command = plan

  variables {
    accounts = { x = { email = "x@example.com", name = null, ou = null, role_name = null, billing_access = null, close_on_deletion = null, tags = null } }
    policies = { p = { type = null, description = null, json = null, root = null, ous = null, accounts = null, statements = { A = { effect = null, actions = ["s3:GetObject"], not_actions = null, resources = null, conditions = null } } } }
  }

  assert {
    condition     = aws_organizations_account.this["x"].name == "x" && aws_organizations_account.this["x"].role_name == "OrganizationAccountAccessRole" && aws_organizations_policy.this["p"].type == "SERVICE_CONTROL_POLICY" && aws_organizations_policy.this["p"].content == jsonencode({ Version = "2012-10-17", Statement = [{ Sid = "A", Effect = "Deny", Action = ["s3:GetObject"], Resource = ["*"] }] }) && length(aws_organizations_policy_attachment.this) == 0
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
    tags                 = { Application = "x", Environment = "x", ManagedBy = "x" }
    organizational_units = ["workloads"]
    policies             = { p = { json = "{}" } }
  }

  assert {
    condition     = aws_organizations_organizational_unit.level_1["workloads"].tags == tomap({ Application = "platform", Environment = "prod", Name = "workloads", ManagedBy = "Terraform" }) && aws_organizations_policy.this["p"].tags["ManagedBy"] == "Terraform"
    error_message = "Caller tags must not replace governance tags."
  }
}

run "existing_organization_type_pending" {
  command = plan

  override_data {
    target = data.aws_organizations_organization.existing
    values = {
      master_account_id    = "111122223333"
      master_account_email = "aws@example.com"
      roots                = [{ id = "r-ex01", arn = "a", name = "Root", policy_types = [{ status = "PENDING_ENABLE", type = "SERVICE_CONTROL_POLICY" }] }]
    }
  }

  variables {
    create_organization = false
    policies            = { p = { json = "{}" } }
  }

  expect_failures = [aws_organizations_policy.this]
}
