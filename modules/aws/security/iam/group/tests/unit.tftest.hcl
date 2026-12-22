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

  mock_resource "aws_iam_group" {
    defaults = {
      id  = "shop-dev-worker"
      arn = "arn:aws:iam::111122223333:group/shop-dev-worker"
    }
  }
}

run "defaults" {
  command = plan

  assert {
    condition     = aws_iam_group.this.name == "shop-dev-worker" && aws_iam_group.this.path == "/"
    error_message = "The group must be <application>-<environment>-<name> in /."
  }

  assert {
    condition     = length(aws_iam_group_policy.this) + length(aws_iam_group_policy_attachment.this) == 0
    error_message = "A group must have no permissions by default."
  }

  assert {
    condition     = length(aws_iam_group_policies_exclusive.this[0].policy_names) == 0 && length(aws_iam_group_policy_attachments_exclusive.this[0].policy_arns) == 0
    error_message = "Both guards must be on."
  }
}

run "environment_staging" {
  command = plan

  variables {
    environment = "staging"
  }

  assert {
    condition     = aws_iam_group.this.name == "shop-staging-worker" && aws_iam_group.this.path == "/"
    error_message = "The environment must only change the name."
  }
}

run "environment_prod" {
  command = plan

  variables {
    environment = "prod"
  }

  assert {
    condition     = aws_iam_group.this.name == "shop-prod-worker" && aws_iam_group.this.path == "/"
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
    name = replace(format("%119s", ""), " ", "x")
  }

  assert {
    condition     = length(aws_iam_group.this.name) == 128 && aws_iam_group.this.name == "shop-dev-${replace(format("%119s", ""), " ", "x")}"
    error_message = "128 characters must not be shortened."
  }
}

run "name_shortened" {
  command = plan

  variables {
    name = replace(format("%120s", ""), " ", "x")
  }

  assert {
    condition     = length(aws_iam_group.this.name) == 128 && aws_iam_group.this.name == "${substr("shop-dev-${replace(format("%120s", ""), " ", "x")}", 0, 122)}-${substr(md5("shop-dev-${replace(format("%120s", ""), " ", "x")}"), 0, 5)}"
    error_message = "A longer name must be cut to 122 characters plus a hash."
  }
}

run "rendered_name_at_limit" {
  command = plan

  variables {
    name = replace(format("%247s", ""), " ", "x")
  }

  assert {
    condition     = length(aws_iam_group.this.name) == 128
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

run "path_at_limit" {
  command = plan

  variables {
    path = "/${replace(format("%510s", ""), " ", "p")}/"
  }

  assert {
    condition     = length(aws_iam_group.this.path) == 512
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
    condition = aws_iam_group_policy.this["orders"].policy == jsonencode({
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
    condition     = aws_iam_group_policy.this["orders"].name == "orders" && aws_iam_group_policy.this["orders"].group == "shop-dev-worker"
    error_message = "The policy must be on the group, named after its key."
  }
}

run "inline_policy_json" {
  command = plan

  variables {
    inline_policies = { raw = { json = "{\"Version\":\"2012-10-17\",\"Statement\":[]}" } }
  }

  assert {
    condition     = aws_iam_group_policy.this["raw"].policy == "{\"Version\":\"2012-10-17\",\"Statement\":[]}"
    error_message = "json must pass unchanged."
  }
}

run "inline_size_at_limit" {
  command = plan

  variables {
    inline_policies = {
      a = { statements = { Read = { actions = ["s3:GetObject"], resources = ["arn:aws:s3:::${replace(format("%2435s", ""), " ", "b")}"] } } }
      b = { statements = { Read = { actions = ["s3:GetObject"], resources = ["arn:aws:s3:::${replace(format("%2435s", ""), " ", "b")}"] } } }
    }
  }

  assert {
    condition     = sum([for policy in aws_iam_group_policy.this : length(policy.policy)]) == 5120
    error_message = "5120 characters together must be accepted."
  }
}

run "inline_size_too_large" {
  command = plan

  variables {
    inline_policies = {
      a = { statements = { Read = { actions = ["s3:GetObject"], resources = ["arn:aws:s3:::${replace(format("%2435s", ""), " ", "b")}"] } } }
      b = { statements = { Read = { actions = ["s3:GetObject"], resources = ["arn:aws:s3:::${replace(format("%2436s", ""), " ", "b")}"] } } }
    }
  }

  expect_failures = [aws_iam_group_policy.this]
}

run "white_space_not_counted" {
  command = plan

  variables {
    inline_policies = { a = { json = "{\"Version\":\"2012-10-17\",${format("%14000s", "")}\"Statement\":[]}" } }
  }

  assert {
    condition     = length(aws_iam_group_policy.this) == 1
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
    condition     = aws_iam_group_policy_attachment.this["read_only"].policy_arn == "arn:aws:iam::aws:policy/ReadOnlyAccess" && aws_iam_group_policy_attachment.this["read_only"].group == "shop-dev-worker" && length(aws_iam_group_policy_attachment.this) == 1
    error_message = "Only the listed policy must be attached."
  }

  assert {
    condition     = aws_iam_group_policies_exclusive.this[0].policy_names == toset(["read", "scanner"]) && aws_iam_group_policies_exclusive.this[0].group_name == "shop-dev-worker"
    error_message = "The inline guard must list own and kept names."
  }

  assert {
    condition     = aws_iam_group_policy_attachments_exclusive.this[0].policy_arns == toset(["arn:aws:iam::aws:policy/ReadOnlyAccess", "arn:aws:iam::111122223333:policy/scanner"]) && aws_iam_group_policy_attachments_exclusive.this[0].group_name == "shop-dev-worker"
    error_message = "The attachment guard must list own and kept ARNs."
  }
}

run "inline_guard_off" {
  command = plan

  variables {
    remove_unlisted_inline_policies = false
  }

  assert {
    condition     = length(aws_iam_group_policies_exclusive.this) == 0 && length(aws_iam_group_policy_attachments_exclusive.this) == 1
    error_message = "Only the inline guard must be off."
  }
}

run "attachment_guard_off" {
  command = plan

  variables {
    remove_unlisted_policy_attachments = false
  }

  assert {
    condition     = length(aws_iam_group_policies_exclusive.this) == 1 && length(aws_iam_group_policy_attachments_exclusive.this) == 0
    error_message = "Only the attachment guard must be off."
  }
}

run "attachments_at_limit" {
  command = plan

  variables {
    managed_policy_arns = { for i in range(9) : "p${i}" => "arn:aws:iam::111122223333:policy/p${i}" }
    keep_policy_arns    = ["arn:aws:iam::aws:policy/ReadOnlyAccess", "arn:aws:iam::111122223333:policy/p0"]
  }

  assert {
    condition     = length(aws_iam_group_policy_attachments_exclusive.this[0].policy_arns) == 10
    error_message = "10 different policies must be accepted."
  }
}

run "attachments_too_many" {
  command = plan

  variables {
    managed_policy_arns = { for i in range(10) : "p${i}" => "arn:aws:iam::111122223333:policy/p${i}" }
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

  expect_failures = [aws_iam_group_policy_attachment.this]
}

run "keep_policy_other_partition" {
  command = plan

  variables {
    keep_policy_arns = ["arn:aws-cn:iam::aws:policy/ReadOnlyAccess"]
  }

  expect_failures = [aws_iam_group_policy_attachments_exclusive.this]
}

run "all_on" {
  state_key = "toggle"
  command   = apply

  variables {
    inline_policies     = { read = { statements = { Read = { actions = ["s3:GetObject"], resources = ["*"] } } } }
    managed_policy_arns = { read_only = "arn:aws:iam::aws:policy/ReadOnlyAccess" }
  }

  assert {
    condition     = output.id == "shop-dev-worker" && output.arn == "arn:aws:iam::111122223333:group/shop-dev-worker"
    error_message = "The outputs must describe the group."
  }

  assert {
    condition     = length(aws_iam_group_policy.this) + length(aws_iam_group_policy_attachment.this) + length(aws_iam_group_policies_exclusive.this) + length(aws_iam_group_policy_attachments_exclusive.this) == 4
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
    condition     = length(aws_iam_group_policy.this) + length(aws_iam_group_policy_attachment.this) + length(aws_iam_group_policies_exclusive.this) + length(aws_iam_group_policy_attachments_exclusive.this) == 0
    error_message = "Every optional resource must go away on the same state."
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
  }

  assert {
    condition     = length(aws_iam_group_policy.this) + length(aws_iam_group_policy_attachment.this) + length(aws_iam_group_policies_exclusive.this) + length(aws_iam_group_policy_attachments_exclusive.this) == 2 && aws_iam_group.this.path == "/"
    error_message = "Null must mean the default."
  }
}

run "china_partition" {
  command = plan

  override_data {
    target = data.aws_partition.current
    values = { partition = "aws-cn" }
  }

  variables {
    managed_policy_arns = { read_only = "arn:aws-cn:iam::aws:policy/ReadOnlyAccess" }
    keep_policy_arns    = ["arn:aws-cn:iam::aws:policy/SecurityAudit"]
  }

  assert {
    condition     = length(aws_iam_group_policy_attachments_exclusive.this[0].policy_arns) == 2
    error_message = "aws-cn ARNs must be accepted in aws-cn."
  }
}
