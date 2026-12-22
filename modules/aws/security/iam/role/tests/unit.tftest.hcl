variables {
  application      = "shop"
  environment      = "dev"
  name             = "worker"
  trusted_services = ["lambda.amazonaws.com"]
}

mock_provider "aws" {
  override_data {
    target = data.aws_partition.current
    values = {
      partition = "aws"
    }
  }

  mock_resource "aws_iam_role" {
    defaults = {
      id        = "shop-dev-worker"
      arn       = "arn:aws:iam::111122223333:role/shop-dev-worker"
      unique_id = "AROAEXAMPLEUNIQUEID01"
    }
  }

  mock_resource "aws_iam_policy" {
    defaults = {
      arn = "arn:aws:iam::111122223333:policy/shop-dev-worker-orders"
    }
  }
}

run "defaults" {
  command = plan

  assert {
    condition     = aws_iam_role.this.name == "shop-dev-worker"
    error_message = "Role name must be <application>-<environment>-<name>."
  }

  assert {
    condition     = aws_iam_role.this.path == "/"
    error_message = "Default path must be /."
  }

  assert {
    condition     = aws_iam_role.this.max_session_duration == 3600
    error_message = "Default max_session_duration must be 3600."
  }

  assert {
    condition     = aws_iam_role.this.force_detach_policies == false
    error_message = "force_detach_policies must be false."
  }

  assert {
    condition     = aws_iam_role.this.permissions_boundary == null
    error_message = "No permissions boundary by default."
  }

  assert {
    condition     = aws_iam_role.this.description == null
    error_message = "No description by default."
  }

  assert {
    condition = aws_iam_role.this.tags == tomap({
      Application = "shop"
      Environment = "dev"
      Name        = "shop-dev-worker"
      ManagedBy   = "Terraform"
    })
    error_message = "The role must carry exactly the four governance tags."
  }

  assert {
    condition = aws_iam_role.this.assume_role_policy == jsonencode({
      Version = "2012-10-17"
      Statement = [
        {
          Effect = "Allow"
          Principal = {
            Service = ["lambda.amazonaws.com"]
          }
          Action = "sts:AssumeRole"
        },
      ]
    })
    error_message = "Trust policy must be one sts:AssumeRole statement for lambda.amazonaws.com with no Condition."
  }

  assert {
    condition     = length(aws_iam_role_policy.this) == 0 && length(aws_iam_role_policy_attachment.this) == 0
    error_message = "No inline policy and no attachment by default."
  }

  assert {
    condition     = aws_iam_role_policies_exclusive.this[0].role_name == "shop-dev-worker" && length(aws_iam_role_policies_exclusive.this[0].policy_names) == 0
    error_message = "The inline exclusive resource must exist with an empty set."
  }

  assert {
    condition     = aws_iam_role_policy_attachments_exclusive.this[0].role_name == "shop-dev-worker" && length(aws_iam_role_policy_attachments_exclusive.this[0].policy_arns) == 0
    error_message = "The attachments exclusive resource must exist with an empty set."
  }
}

run "caller_tags" {
  command = plan

  variables {
    tags = {
      Team       = "payments"
      CostCentre = "cc-42"
    }
  }

  assert {
    condition     = aws_iam_role.this.tags["Team"] == "payments" && aws_iam_role.this.tags["CostCentre"] == "cc-42"
    error_message = "Caller tags must be kept."
  }

  assert {
    condition     = length(aws_iam_role.this.tags) == 6
    error_message = "Caller tags plus the four governance tags."
  }
}

run "tag_precedence" {
  command = plan

  variables {
    tags = {
      Name        = "override"
      ManagedBy   = "manual"
      Application = "other"
      Environment = "prod"
    }
  }

  assert {
    condition = aws_iam_role.this.tags == tomap({
      Application = "shop"
      Environment = "dev"
      Name        = "shop-dev-worker"
      ManagedBy   = "Terraform"
    })
    error_message = "Governance tags must win over caller tags."
  }
}

run "environment_dev" {
  command = plan

  assert {
    condition     = aws_iam_role.this.name == "shop-dev-worker" && aws_iam_role.this.tags["Environment"] == "dev"
    error_message = "dev label must appear in the name and the Environment tag."
  }

  assert {
    condition     = aws_iam_role.this.path == "/" && aws_iam_role.this.max_session_duration == 3600 && aws_iam_role.this.force_detach_policies == false && aws_iam_role.this.permissions_boundary == null
    error_message = "Settings must not depend on the environment."
  }

  assert {
    condition     = aws_iam_role.this.assume_role_policy == "{\"Statement\":[{\"Action\":\"sts:AssumeRole\",\"Effect\":\"Allow\",\"Principal\":{\"Service\":[\"lambda.amazonaws.com\"]}}],\"Version\":\"2012-10-17\"}"
    error_message = "Trust policy must not depend on the environment."
  }
}

run "environment_staging" {
  command = plan

  variables {
    environment = "staging"
  }

  assert {
    condition     = aws_iam_role.this.name == "shop-staging-worker" && aws_iam_role.this.tags["Environment"] == "staging"
    error_message = "staging label must appear in the name and the Environment tag."
  }

  assert {
    condition     = aws_iam_role.this.path == "/" && aws_iam_role.this.max_session_duration == 3600 && aws_iam_role.this.force_detach_policies == false && aws_iam_role.this.permissions_boundary == null
    error_message = "Settings must not depend on the environment."
  }

  assert {
    condition     = aws_iam_role.this.assume_role_policy == "{\"Statement\":[{\"Action\":\"sts:AssumeRole\",\"Effect\":\"Allow\",\"Principal\":{\"Service\":[\"lambda.amazonaws.com\"]}}],\"Version\":\"2012-10-17\"}"
    error_message = "Trust policy must not depend on the environment."
  }
}

run "environment_prod" {
  command = plan

  variables {
    environment = "prod"
  }

  assert {
    condition     = aws_iam_role.this.name == "shop-prod-worker" && aws_iam_role.this.tags["Environment"] == "prod"
    error_message = "prod label must appear in the name and the Environment tag."
  }

  assert {
    condition     = aws_iam_role.this.path == "/" && aws_iam_role.this.max_session_duration == 3600 && aws_iam_role.this.force_detach_policies == false && aws_iam_role.this.permissions_boundary == null
    error_message = "Settings must not depend on the environment."
  }

  assert {
    condition     = aws_iam_role.this.assume_role_policy == "{\"Statement\":[{\"Action\":\"sts:AssumeRole\",\"Effect\":\"Allow\",\"Principal\":{\"Service\":[\"lambda.amazonaws.com\"]}}],\"Version\":\"2012-10-17\"}"
    error_message = "Trust policy must not depend on the environment."
  }
}

run "environment_qa" {
  command = plan

  variables {
    environment = "qa"
  }

  expect_failures = [var.environment]
}

run "long_name_at_limit" {
  command = plan

  variables {
    name = "workerxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx"
  }

  assert {
    condition     = aws_iam_role.this.name == "shop-dev-workerxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx" && length(aws_iam_role.this.name) == 64
    error_message = "A 64-character rendered name must not be truncated."
  }
}

run "long_name_hash" {
  command = plan

  variables {
    name = "workerxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx"
  }

  assert {
    condition     = aws_iam_role.this.name == "shop-dev-workerxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx-a012f"
    error_message = "A 65-character rendered name must become 58 characters, -, and the first 5 hex characters of its MD5."
  }

  assert {
    condition     = length(aws_iam_role.this.name) == 64
    error_message = "The truncated name must be exactly 64 characters."
  }

  assert {
    condition     = aws_iam_role.this.name == "${substr("shop-dev-workerxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx", 0, 58)}-${substr(md5("shop-dev-workerxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx"), 0, 5)}"
    error_message = "The hash must equal substr(md5(rendered_name), 0, 5)."
  }

  assert {
    condition     = aws_iam_role.this.tags["Name"] == "shop-dev-workerxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx"
    error_message = "The Name tag must keep the full untruncated rendered name."
  }

  assert {
    condition     = aws_iam_role_policies_exclusive.this[0].role_name == aws_iam_role.this.name && aws_iam_role_policy_attachments_exclusive.this[0].role_name == aws_iam_role.this.name
    error_message = "Exclusive resources must use the truncated role name."
  }
}

run "inline_policy_json_unchanged" {
  command = plan

  variables {
    inline_policies = {
      decrypt = { json = "{\"Version\":\"2012-10-17\",\"Statement\":[{\"Effect\":\"Allow\",\"Action\":[\"kms:Decrypt\"],\"Resource\":\"arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e\"}]}" }
    }
  }

  assert {
    condition     = aws_iam_role_policy.this["decrypt"].policy == "{\"Version\":\"2012-10-17\",\"Statement\":[{\"Effect\":\"Allow\",\"Action\":[\"kms:Decrypt\"],\"Resource\":\"arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e\"}]}"
    error_message = "A caller policy granting kms actions must pass through unchanged."
  }
}

run "integration_contracts" {
  command = plan

  variables {
    trusted_services = ["lambda.amazonaws.com", "events.amazonaws.com"]
    trust_conditions = {
      "events.amazonaws.com" = {
        source_accounts = ["111122223333"]
      }
    }
  }

  assert {
    condition     = alltrue([for statement in jsondecode(aws_iam_role.this.assume_role_policy).Statement : flatten([statement.Action]) == ["sts:AssumeRole"] && statement.Effect == "Allow"])
    error_message = "Every trust statement must allow only sts:AssumeRole."
  }

  assert {
    condition     = !contains(flatten([for statement in jsondecode(aws_iam_role.this.assume_role_policy).Statement : statement.Principal.Service]), "*")
    error_message = "The trust policy must not contain a * principal."
  }

  assert {
    condition     = alltrue([for statement in jsondecode(aws_iam_role.this.assume_role_policy).Statement : keys(statement.Principal) == ["Service"]])
    error_message = "Only Service principals are allowed."
  }
}

run "managed_policy_arns_sns" {
  command = plan

  variables {
    managed_policy_arns = {
      topic = "arn:aws:sns:us-east-1:111122223333:orders"
    }
  }

  expect_failures = [var.managed_policy_arns]
}

run "boundary_attached_or_absent" {
  command = plan

  variables {
    permissions_boundary_arn = "arn:aws:iam::111122223333:policy/boundary/workload-boundary"
  }

  assert {
    condition     = aws_iam_role.this.permissions_boundary == "arn:aws:iam::111122223333:policy/boundary/workload-boundary"
    error_message = "permissions_boundary_arn must reach the role."
  }
}

run "boundary_absent" {
  command = plan

  variables {
    permissions_boundary_arn = null
  }

  assert {
    condition     = aws_iam_role.this.permissions_boundary == null
    error_message = "A null permissions_boundary_arn must leave the boundary unset."
  }
}

run "trust_exact" {
  command = plan

  variables {
    trusted_services = ["lambda.amazonaws.com", "ecs-tasks.amazonaws.com", "events.amazonaws.com", "scheduler.amazonaws.com"]
    trust_conditions = {
      "events.amazonaws.com" = {
        source_arns = ["arn:aws:events:us-east-1:111122223333:rule/*"]
      }
    }
  }

  assert {
    condition     = sort(flatten([for statement in jsondecode(aws_iam_role.this.assume_role_policy).Statement : statement.Principal.Service])) == tolist(["ecs-tasks.amazonaws.com", "events.amazonaws.com", "lambda.amazonaws.com", "scheduler.amazonaws.com"])
    error_message = "The union of trust principals must equal trusted_services."
  }

  assert {
    condition     = length(flatten([for statement in jsondecode(aws_iam_role.this.assume_role_policy).Statement : statement.Principal.Service])) == 4
    error_message = "Each trusted service must appear exactly once."
  }
}

run "trust_conditions" {
  command = plan

  variables {
    trusted_services = ["lambda.amazonaws.com", "ecs-tasks.amazonaws.com", "events.amazonaws.com", "scheduler.amazonaws.com"]
    trust_conditions = {
      "events.amazonaws.com" = {
        source_accounts = ["111122223333"]
        source_arns     = ["arn:aws:events:us-east-1:111122223333:rule/*"]
      }
      "scheduler.amazonaws.com" = {
        source_accounts = ["111122223333", "000000000000"]
      }
    }
  }

  assert {
    condition = aws_iam_role.this.assume_role_policy == jsonencode({
      Version = "2012-10-17"
      Statement = [
        {
          Effect = "Allow"
          Principal = {
            Service = ["ecs-tasks.amazonaws.com", "lambda.amazonaws.com"]
          }
          Action = "sts:AssumeRole"
        },
        {
          Effect = "Allow"
          Principal = {
            Service = ["events.amazonaws.com"]
          }
          Action = ["sts:AssumeRole"]
          Condition = {
            StringEquals = {
              "aws:SourceAccount" = ["111122223333"]
            }
            ArnLike = {
              "aws:SourceArn" = ["arn:aws:events:us-east-1:111122223333:rule/*"]
            }
          }
        },
        {
          Effect = "Allow"
          Principal = {
            Service = ["scheduler.amazonaws.com"]
          }
          Action = ["sts:AssumeRole"]
          Condition = {
            StringEquals = {
              "aws:SourceAccount" = ["111122223333", "000000000000"]
            }
          }
        },
      ]
    })
    error_message = "Unconditioned principals must share one statement; each conditioned principal gets its own with StringEquals and ArnLike."
  }
}

run "trust_conditions_only" {
  command = plan

  variables {
    trusted_services = ["events.amazonaws.com"]
    trust_conditions = {
      "events.amazonaws.com" = {
        source_arns = ["arn:aws:events:us-east-1:111122223333:rule/orders"]
      }
    }
  }

  assert {
    condition     = length(jsondecode(aws_iam_role.this.assume_role_policy).Statement) == 1
    error_message = "With every principal conditioned there is no shared statement."
  }

  assert {
    condition     = keys(jsondecode(aws_iam_role.this.assume_role_policy).Statement[0].Condition) == ["ArnLike"]
    error_message = "Only ArnLike when source_accounts is empty."
  }
}

run "inline_policies" {
  command = plan

  variables {
    inline_policies = {
      read  = { json = "{\"Version\":\"2012-10-17\",\"Statement\":[{\"Effect\":\"Allow\",\"Action\":\"sqs:ReceiveMessage\",\"Resource\":\"arn:aws:sqs:us-east-1:111122223333:orders\"}]}" }
      write = { json = "{\"Version\":\"2012-10-17\",\"Statement\":[{\"Effect\":\"Allow\",\"Action\":\"sqs:SendMessage\",\"Resource\":\"arn:aws:sqs:us-east-1:111122223333:orders\"}]}" }
    }
  }

  assert {
    condition     = length(aws_iam_role_policy.this) == 2
    error_message = "Two inline_policies keys must give two aws_iam_role_policy resources."
  }

  assert {
    condition     = aws_iam_role_policy.this["read"].name == "read" && aws_iam_role_policy.this["write"].name == "write"
    error_message = "Inline policies must be named after their keys."
  }

  assert {
    condition     = aws_iam_role_policy.this["read"].role == "shop-dev-worker" && aws_iam_role_policy.this["write"].role == "shop-dev-worker"
    error_message = "Inline policies must target the role."
  }

  assert {
    condition     = aws_iam_role_policies_exclusive.this[0].policy_names == toset(["read", "write"])
    error_message = "policy_names must equal the inline_policies keys."
  }
}

run "managed_policies" {
  command = plan

  variables {
    managed_policy_arns = {
      read_only = "arn:aws:iam::aws:policy/ReadOnlyAccess"
      orders    = "arn:aws:iam::111122223333:policy/app/orders-access"
    }
  }

  assert {
    condition     = length(aws_iam_role_policy_attachment.this) == 2
    error_message = "Two ARNs must give two attachments."
  }

  assert {
    condition     = aws_iam_role_policy_attachment.this["read_only"].policy_arn == "arn:aws:iam::aws:policy/ReadOnlyAccess" && aws_iam_role_policy_attachment.this["orders"].role == "shop-dev-worker"
    error_message = "Attachments must carry the ARN and the role."
  }

  assert {
    condition     = aws_iam_role_policy_attachments_exclusive.this[0].policy_arns == toset(["arn:aws:iam::aws:policy/ReadOnlyAccess", "arn:aws:iam::111122223333:policy/app/orders-access"])
    error_message = "policy_arns must equal the managed_policy_arns values."
  }
}

run "exclusive_empty" {
  command = plan

  variables {
    inline_policies     = {}
    managed_policy_arns = {}
  }

  assert {
    condition     = length(aws_iam_role_policies_exclusive.this[0].policy_names) == 0 && length(aws_iam_role_policy_attachments_exclusive.this[0].policy_arns) == 0
    error_message = "Both exclusive resources must be planned with empty sets."
  }
}

run "wildcard_passthrough" {
  command = plan

  variables {
    inline_policies = {
      admin = {
        json = <<-EOT
        {
          "Version": "2012-10-17",
          "Statement": [
            {
              "Effect": "Allow",
              "Action": "*",
              "Resource": "*"
            }
          ]
        }
      EOT
      }
    }
  }

  assert {
    condition     = aws_iam_role_policy.this["admin"].policy == "{\n  \"Version\": \"2012-10-17\",\n  \"Statement\": [\n    {\n      \"Effect\": \"Allow\",\n      \"Action\": \"*\",\n      \"Resource\": \"*\"\n    }\n  ]\n}\n"
    error_message = "An inline policy with Action * must be accepted and reach aws_iam_role_policy unchanged."
  }

  assert {
    condition     = jsondecode(aws_iam_role_policy.this["admin"].policy).Statement[0].Action == "*"
    error_message = "The wildcard action must be kept."
  }
}

run "settings" {
  command = plan

  variables {
    path                 = "/service-role/"
    max_session_duration = 43200
    description          = "Worker role for the orders queue."
  }

  assert {
    condition     = aws_iam_role.this.path == "/service-role/" && aws_iam_role.this.max_session_duration == 43200 && aws_iam_role.this.description == "Worker role for the orders queue."
    error_message = "path, max_session_duration and description must reach the role."
  }
}

run "apply_mock" {
  command = apply

  assert {
    condition     = output.arn == "arn:aws:iam::111122223333:role/shop-dev-worker"
    error_message = "arn output must be set."
  }

  assert {
    condition     = output.name == "shop-dev-worker"
    error_message = "name output must be set."
  }

  assert {
    condition     = output.id == "shop-dev-worker"
    error_message = "id output must be set."
  }

  assert {
    condition     = output.unique_id == "AROAEXAMPLEUNIQUEID01"
    error_message = "unique_id output must be set."
  }
}

run "managed_policy_key_rename_applied" {
  command = apply

  variables {
    managed_policy_arns = {
      read_only = "arn:aws:iam::aws:policy/ReadOnlyAccess"
    }
  }

  assert {
    condition     = keys(aws_iam_role_policy_attachment.this) == ["read_only"]
    error_message = "The attachment must be applied under the original key."
  }

  assert {
    condition     = aws_iam_role_policy_attachments_exclusive.this[0].policy_arns == toset(["arn:aws:iam::aws:policy/ReadOnlyAccess"])
    error_message = "The exclusive policy_arns set must hold the attached ARN."
  }
}

run "managed_policy_key_rename" {
  command = plan

  variables {
    managed_policy_arns = {
      readonly_access = "arn:aws:iam::aws:policy/ReadOnlyAccess"
    }
  }

  assert {
    condition     = keys(aws_iam_role_policy_attachment.this) == ["readonly_access"] && aws_iam_role_policy_attachment.this["readonly_access"].policy_arn == "arn:aws:iam::aws:policy/ReadOnlyAccess"
    error_message = "A key rename plans one attachment under the new key for the same ARN."
  }

  assert {
    condition     = aws_iam_role_policy_attachments_exclusive.this[0].policy_arns == toset(["arn:aws:iam::aws:policy/ReadOnlyAccess"])
    error_message = "The exclusive policy_arns set is unchanged by a key rename, so it does not re-attach a policy the old key's destroy detaches."
  }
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

run "application_disallowed_character" {
  command = plan

  variables {
    application = "shop!"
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
    name = "my worker"
  }

  expect_failures = [var.name]
}

run "application_comma" {
  command = plan

  variables {
    application = "shop,eu"
  }

  expect_failures = [var.application]
}

run "name_comma" {
  command = plan

  variables {
    name = "worker,eu"
  }

  expect_failures = [var.name]
}

run "name_disallowed_character" {
  command = plan

  variables {
    name = "work/er"
  }

  expect_failures = [var.name]
}

run "name_rendered_too_long" {
  command = plan

  variables {
    application = join("", [for i in range(120) : "a"])
    name        = join("", [for i in range(132) : "n"])
  }

  expect_failures = [var.name]
}

run "name_rendered_at_tag_limit" {
  command = plan

  variables {
    application = join("", [for i in range(120) : "a"])
    name        = join("", [for i in range(131) : "n"])
  }

  assert {
    condition     = length(aws_iam_role.this.tags["Name"]) == 256 && length(aws_iam_role.this.name) == 64
    error_message = "A 256-character rendered name is accepted: full Name tag, 64-character role name."
  }
}

run "tags_too_many" {
  command = plan

  variables {
    tags = {
      for i in range(47) : "key${i}" => "value"
    }
  }

  expect_failures = [var.tags]
}

run "tags_bad_key" {
  command = plan

  variables {
    tags = {
      "bad*key" = "value"
    }
  }

  expect_failures = [var.tags]
}

run "tags_aws_prefix" {
  command = plan

  variables {
    tags = {
      "AWS:owner" = "value"
    }
  }

  expect_failures = [var.tags]
}

run "tags_value_too_long" {
  command = plan

  variables {
    tags = {
      Team = join("", [for i in range(257) : "v"])
    }
  }

  expect_failures = [var.tags]
}

run "tags_case_duplicate" {
  command = plan

  variables {
    tags = {
      team = "a"
      Team = "b"
    }
  }

  expect_failures = [var.tags]
}

run "tags_name_and_lowercase_name" {
  command = plan

  variables {
    tags = {
      name = "a"
      Name = "b"
    }
  }

  expect_failures = [var.tags]
}

run "tags_governance_case_variant" {
  command = plan

  variables {
    tags = {
      managedby = "manual"
    }
  }

  expect_failures = [var.tags]
}

run "trusted_services_empty" {
  command = plan

  variables {
    trusted_services = []
  }

  expect_failures = [var.trusted_services]
}

run "trusted_services_federated" {
  command = plan

  variables {
    trusted_services = ["accounts.google.com"]
  }

  expect_failures = [var.trusted_services]
}

run "trusted_services_account_arn" {
  command = plan

  variables {
    trusted_services = ["arn:aws:iam::111122223333:root"]
  }

  expect_failures = [var.trusted_services]
}

run "trusted_services_wildcard" {
  command = plan

  variables {
    trusted_services = ["*"]
  }

  expect_failures = [var.trusted_services]
}

run "trusted_services_cognito" {
  command = plan

  variables {
    trusted_services = ["cognito-identity.amazonaws.com"]
  }

  expect_failures = [var.trusted_services]
}

run "trusted_services_null" {
  command = plan

  variables {
    trusted_services = [null]
  }

  expect_failures = [var.trusted_services]
}

run "trusted_services_bad_suffix" {
  command = plan

  variables {
    trusted_services = ["lambda.amazonaws.org"]
  }

  expect_failures = [var.trusted_services]
}

run "trust_conditions_unknown_service" {
  command = plan

  variables {
    trust_conditions = {
      "events.amazonaws.com" = {
        source_accounts = ["111122223333"]
      }
    }
  }

  expect_failures = [var.trust_conditions]
}

run "trust_conditions_empty_entry" {
  command = plan

  variables {
    trust_conditions = {
      "lambda.amazonaws.com" = {}
    }
  }

  expect_failures = [var.trust_conditions]
}

run "trust_conditions_bad_account" {
  command = plan

  variables {
    trust_conditions = {
      "lambda.amazonaws.com" = {
        source_accounts = ["1234"]
      }
    }
  }

  expect_failures = [var.trust_conditions]
}

run "trust_conditions_null_account" {
  command = plan

  variables {
    trust_conditions = {
      "lambda.amazonaws.com" = {
        source_accounts = [null]
      }
    }
  }

  expect_failures = [var.trust_conditions]
}

run "trust_conditions_null_entry" {
  command = plan

  variables {
    trust_conditions = {
      "lambda.amazonaws.com" = null
    }
  }

  expect_failures = [var.trust_conditions]
}

run "trust_conditions_bad_arn" {
  command = plan

  variables {
    trust_conditions = {
      "lambda.amazonaws.com" = {
        source_arns = ["not-an-arn"]
      }
    }
  }

  expect_failures = [var.trust_conditions]
}

run "inline_policies_key_space" {
  command = plan

  variables {
    inline_policies = {
      "bad key" = { json = "{\"Version\":\"2012-10-17\",\"Statement\":[]}" }
    }
  }

  expect_failures = [var.inline_policies]
}

run "inline_policies_key_too_long" {
  command = plan

  variables {
    inline_policies = {
      (join("", [for i in range(129) : "k"])) = { json = "{\"Version\":\"2012-10-17\",\"Statement\":[]}" }
    }
  }

  expect_failures = [var.inline_policies]
}

run "inline_policies_not_json" {
  command = plan

  variables {
    inline_policies = {
      broken = { json = "Version: 2012-10-17" }
    }
  }

  expect_failures = [var.inline_policies]
}

run "inline_policies_null" {
  command = plan

  variables {
    inline_policies = {
      empty = null
    }
  }

  expect_failures = [var.inline_policies]
}

run "inline_policies_json_array" {
  command = plan

  variables {
    inline_policies = {
      array = { json = "[{\"Effect\":\"Allow\"}]" }
    }
  }

  expect_failures = [var.inline_policies]
}

run "managed_policy_arns_bad_key" {
  command = plan

  variables {
    managed_policy_arns = {
      ReadOnly = "arn:aws:iam::aws:policy/ReadOnlyAccess"
    }
  }

  expect_failures = [var.managed_policy_arns]
}

run "managed_policy_arns_null" {
  command = plan

  variables {
    managed_policy_arns = {
      read_only = null
    }
  }

  expect_failures = [var.managed_policy_arns]
}

run "managed_policy_arns_duplicate" {
  command = plan

  variables {
    managed_policy_arns = {
      read_only = "arn:aws:iam::aws:policy/ReadOnlyAccess"
      readonly  = "arn:aws:iam::aws:policy/ReadOnlyAccess"
    }
  }

  expect_failures = [var.managed_policy_arns]
}

run "permissions_boundary_not_policy" {
  command = plan

  variables {
    permissions_boundary_arn = "arn:aws:iam::111122223333:role/boundary"
  }

  expect_failures = [var.permissions_boundary_arn]
}

run "permissions_boundary_malformed" {
  command = plan

  variables {
    permissions_boundary_arn = "arn:aws:iam::"
  }

  expect_failures = [var.permissions_boundary_arn]
}

run "max_session_duration_below" {
  command = plan

  variables {
    max_session_duration = 3599
  }

  expect_failures = [var.max_session_duration]
}

run "max_session_duration_above" {
  command = plan

  variables {
    max_session_duration = 43201
  }

  expect_failures = [var.max_session_duration]
}

run "max_session_duration_fraction" {
  command = plan

  variables {
    max_session_duration = 3600.5
  }

  expect_failures = [var.max_session_duration]
}

run "path_no_slashes" {
  command = plan

  variables {
    path = "foo"
  }

  expect_failures = [var.path]
}

run "path_no_trailing_slash" {
  command = plan

  variables {
    path = "/foo"
  }

  expect_failures = [var.path]
}

run "path_too_long" {
  command = plan

  variables {
    path = "/${join("", [for i in range(511) : "p"])}/"
  }

  expect_failures = [var.path]
}

run "path_at_limit" {
  command = plan

  variables {
    path = "/${join("", [for i in range(510) : "p"])}/"
  }

  assert {
    condition     = length(aws_iam_role.this.path) == 512
    error_message = "A 512-character path must be accepted."
  }
}

run "description_too_long" {
  command = plan

  variables {
    description = join("", [for i in range(1001) : "d"])
  }

  expect_failures = [var.description]
}

run "description_bad_character" {
  command = plan

  variables {
    description = "Costs 5 €"
  }

  expect_failures = [var.description]
}

run "managed_policy_other_partition" {
  command = plan

  variables {
    managed_policy_arns = {
      read_only = "arn:aws-cn:iam::aws:policy/ReadOnlyAccess"
    }
  }

  expect_failures = [aws_iam_role_policy_attachment.this]
}

run "permissions_boundary_other_partition" {
  command = plan

  variables {
    permissions_boundary_arn = "arn:aws-cn:iam::111122223333:policy/boundary"
  }

  expect_failures = [aws_iam_role.this]
}

run "trusted_services_other_partition" {
  command = plan

  variables {
    trusted_services = ["ec2.amazonaws.com.cn"]
  }

  expect_failures = [aws_iam_role.this]
}

run "trust_conditions_other_partition" {
  command = plan

  variables {
    trust_conditions = {
      "lambda.amazonaws.com" = {
        source_arns = ["arn:aws-cn:lambda:cn-north-1:111122223333:function:orders"]
      }
    }
  }

  expect_failures = [aws_iam_role.this]
}

run "china_partition_accepted" {
  command = plan

  override_data {
    target = data.aws_partition.current
    values = {
      partition = "aws-cn"
    }
  }

  variables {
    trusted_services = ["ec2.amazonaws.com.cn", "lambda.amazonaws.com"]
    trust_conditions = {
      "lambda.amazonaws.com" = {
        source_arns = ["arn:aws-cn:lambda:cn-north-1:111122223333:function:orders"]
      }
    }
    managed_policy_arns = {
      read_only = "arn:aws-cn:iam::aws:policy/ReadOnlyAccess"
    }
    permissions_boundary_arn = "arn:aws-cn:iam::111122223333:policy/boundary"
  }

  assert {
    condition     = aws_iam_role.this.permissions_boundary == "arn:aws-cn:iam::111122223333:policy/boundary"
    error_message = "Inputs in the aws-cn partition must be accepted when the provider is in aws-cn."
  }
}

run "trusted_principals_json" {
  command = plan

  variables {
    trusted_services = []
    trusted_principals = {
      accounts     = { account_ids = ["444455556666", "111122223333"], arns = ["arn:aws:iam::111122223333:role/deployer"], organization_id = "o-a1b2c3d4e5" }
      organization = { organization_id = "o-a1b2c3d4e5", require_mfa = true }
      partner      = { account_ids = ["777788889999"], external_id = "partner-42", third_party = true }
      plain        = { arns = ["arn:aws:iam::111122223333:user/ops/jane"] }
    }
  }

  assert {
    condition = aws_iam_role.this.assume_role_policy == jsonencode({
      Version = "2012-10-17"
      Statement = [
        {
          Effect    = "Allow"
          Principal = { AWS = ["arn:aws:iam::111122223333:root", "arn:aws:iam::444455556666:root", "arn:aws:iam::111122223333:role/deployer"] }
          Action    = "sts:AssumeRole"
          Condition = { StringEquals = { "aws:PrincipalOrgID" = "o-a1b2c3d4e5" } }
        },
        {
          Effect    = "Allow"
          Principal = { AWS = ["*"] }
          Action    = "sts:AssumeRole"
          Condition = { StringEquals = { "aws:PrincipalOrgID" = "o-a1b2c3d4e5" }, Bool = { "aws:MultiFactorAuthPresent" = "true" } }
        },
        {
          Effect    = "Allow"
          Principal = { AWS = ["arn:aws:iam::777788889999:root"] }
          Action    = "sts:AssumeRole"
          Condition = { StringEquals = { "sts:ExternalId" = "partner-42" } }
        },
        {
          Effect    = "Allow"
          Principal = { AWS = ["arn:aws:iam::111122223333:user/ops/jane"] }
          Action    = "sts:AssumeRole"
        },
      ]
    })
    error_message = "Each trusted_principals entry must be one statement with its own principals and conditions."
  }
}

run "trusted_oidc_json" {
  command = plan

  variables {
    trusted_services = []
    trusted_oidc = {
      github = { provider_arn = "arn:aws:iam::111122223333:oidc-provider/token.actions.githubusercontent.com", subjects = ["repo:my-org/app:ref:refs/heads/main", "repo:my-org/app:environment:*"] }
    }
  }

  assert {
    condition = aws_iam_role.this.assume_role_policy == jsonencode({
      Version = "2012-10-17"
      Statement = [{
        Effect    = "Allow"
        Principal = { Federated = "arn:aws:iam::111122223333:oidc-provider/token.actions.githubusercontent.com" }
        Action    = "sts:AssumeRoleWithWebIdentity"
        Condition = {
          StringEquals = { "token.actions.githubusercontent.com:aud" = ["sts.amazonaws.com"] }
          StringLike   = { "token.actions.githubusercontent.com:sub" = ["repo:my-org/app:environment:*", "repo:my-org/app:ref:refs/heads/main"] }
        }
      }]
    })
    error_message = "An OIDC entry must limit both the audience and the subject."
  }
}

run "trusted_oidc_eks" {
  command = plan

  variables {
    trusted_services = []
    trusted_oidc = {
      pod = {
        provider_arn = "arn:aws:iam::111122223333:oidc-provider/oidc.eks.us-east-1.amazonaws.com/id/EXAMPLED539D4633E53DE1B71EXAMPLE"
        audiences    = ["custom-audience"]
        subjects     = ["system:serviceaccount:orders:api"]
      }
    }
  }

  assert {
    condition     = jsondecode(aws_iam_role.this.assume_role_policy).Statement[0].Condition.StringEquals["oidc.eks.us-east-1.amazonaws.com/id/EXAMPLED539D4633E53DE1B71EXAMPLE:aud"] == ["custom-audience"]
    error_message = "The issuer path must be kept in the condition key and audiences must be used."
  }
}

run "trusted_saml_aws" {
  command = plan

  variables {
    trusted_services = []
    trusted_saml     = { okta = { provider_arn = "arn:aws:iam::111122223333:saml-provider/okta" } }
  }

  assert {
    condition = aws_iam_role.this.assume_role_policy == jsonencode({
      Version = "2012-10-17"
      Statement = [{
        Effect    = "Allow"
        Principal = { Federated = "arn:aws:iam::111122223333:saml-provider/okta" }
        Action    = "sts:AssumeRoleWithSAML"
        Condition = { StringEquals = { "SAML:aud" = ["https://signin.aws.amazon.com/saml"] } }
      }]
    })
    error_message = "A SAML entry must default to the sign-in endpoint of its partition."
  }
}

run "trusted_saml_aws_us_gov" {
  command = plan

  override_data {
    target = data.aws_partition.current
    values = {
      partition = "aws-us-gov"
    }
  }

  variables {
    trusted_services = []
    trusted_saml     = { okta = { provider_arn = "arn:aws-us-gov:iam::111122223333:saml-provider/okta" } }
  }

  assert {
    condition = aws_iam_role.this.assume_role_policy == jsonencode({
      Version = "2012-10-17"
      Statement = [{
        Effect    = "Allow"
        Principal = { Federated = "arn:aws-us-gov:iam::111122223333:saml-provider/okta" }
        Action    = "sts:AssumeRoleWithSAML"
        Condition = { StringEquals = { "SAML:aud" = ["https://signin.amazonaws-us-gov.com/saml"] } }
      }]
    })
    error_message = "A SAML entry must default to the sign-in endpoint of its partition."
  }
}

run "trusted_saml_china_audience" {
  command = plan

  override_data {
    target = data.aws_partition.current
    values = {
      partition = "aws-cn"
    }
  }

  variables {
    trusted_services = []
    trusted_saml     = { okta = { provider_arn = "arn:aws-cn:iam::111122223333:saml-provider/okta", audiences = ["https://signin.amazonaws.cn/saml"] } }
  }

  assert {
    condition     = jsondecode(aws_iam_role.this.assume_role_policy).Statement[0].Condition.StringEquals["SAML:aud"] == ["https://signin.amazonaws.cn/saml"]
    error_message = "Given audiences must be used."
  }
}

run "trusted_saml_china_no_audience" {
  command = plan

  override_data {
    target = data.aws_partition.current
    values = {
      partition = "aws-cn"
    }
  }

  variables {
    trusted_services = []
    trusted_saml     = { okta = { provider_arn = "arn:aws-cn:iam::111122223333:saml-provider/okta" } }
  }

  expect_failures = [aws_iam_role.this]
}

run "china_account_principal" {
  command = plan

  override_data {
    target = data.aws_partition.current
    values = {
      partition = "aws-cn"
    }
  }

  variables {
    trusted_services   = []
    trusted_principals = { ops = { account_ids = ["111122223333"] } }
  }

  assert {
    condition     = jsondecode(aws_iam_role.this.assume_role_policy).Statement[0].Principal.AWS == ["arn:aws-cn:iam::111122223333:root"]
    error_message = "Account principals must use the current partition."
  }
}

run "all_trust_types" {
  command = plan

  variables {
    trusted_principals = { ops = { account_ids = ["111122223333"] } }
    trusted_oidc       = { github = { provider_arn = "arn:aws:iam::111122223333:oidc-provider/token.actions.githubusercontent.com", subjects = ["repo:my-org/app:*"] } }
    trusted_saml       = { okta = { provider_arn = "arn:aws:iam::111122223333:saml-provider/okta" } }
  }

  assert {
    condition     = [for statement in jsondecode(aws_iam_role.this.assume_role_policy).Statement : flatten([statement.Action])[0]] == ["sts:AssumeRole", "sts:AssumeRole", "sts:AssumeRoleWithWebIdentity", "sts:AssumeRoleWithSAML"]
    error_message = "All four trust types must work together, one statement each."
  }
}

run "pod_identity" {
  command = plan

  variables {
    trusted_services = ["pods.eks.amazonaws.com", "lambda.amazonaws.com"]
  }

  assert {
    condition     = length(jsondecode(aws_iam_role.this.assume_role_policy).Statement) == 2 && jsondecode(aws_iam_role.this.assume_role_policy).Statement[0].Action == "sts:AssumeRole" && jsondecode(aws_iam_role.this.assume_role_policy).Statement[0].Principal.Service == ["lambda.amazonaws.com"]
    error_message = "Other services must not get sts:TagSession."
  }

  assert {
    condition     = jsondecode(aws_iam_role.this.assume_role_policy).Statement[1].Principal.Service == ["pods.eks.amazonaws.com"] && jsondecode(aws_iam_role.this.assume_role_policy).Statement[1].Action == ["sts:AssumeRole", "sts:TagSession"]
    error_message = "EKS Pod Identity needs sts:TagSession."
  }
}

run "pod_identity_conditioned" {
  command = plan

  variables {
    trusted_services = ["pods.eks.amazonaws.com"]
    trust_conditions = { "pods.eks.amazonaws.com" = { source_accounts = ["111122223333"] } }
  }

  assert {
    condition     = length(jsondecode(aws_iam_role.this.assume_role_policy).Statement) == 1 && jsondecode(aws_iam_role.this.assume_role_policy).Statement[0].Action == ["sts:AssumeRole", "sts:TagSession"] && jsondecode(aws_iam_role.this.assume_role_policy).Statement[0].Condition.StringEquals["aws:SourceAccount"] == ["111122223333"]
    error_message = "A conditioned EKS Pod Identity entry must keep sts:TagSession and appear once."
  }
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
    condition = aws_iam_role_policy.this["orders"].policy == jsonencode({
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
}

run "managed_policy_statements" {
  command = plan

  variables {
    description = "role"
    path        = "/app/"
    tags        = { Team = "payments" }
    managed_policies = {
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
    condition = aws_iam_policy.this["orders"].policy == jsonencode({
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
    condition     = aws_iam_policy.this["orders"].name == "shop-dev-worker-orders" && aws_iam_policy.this["orders"].path == "/app/" && aws_iam_policy.this["orders"].description == null
    error_message = "The policy must be named after the role and its key and use the role path."
  }

  assert {
    condition     = aws_iam_policy.this["orders"].tags == tomap({ Application = "shop", Environment = "dev", Name = "shop-dev-worker-orders", ManagedBy = "Terraform", Team = "payments" })
    error_message = "The policy must carry the tags with its own Name."
  }

  assert {
    condition     = aws_iam_role_policy_attachment.created["orders"].role == "shop-dev-worker"
    error_message = "The created policy must be attached to the role."
  }
}

run "managed_policy_json_path_description" {
  command = plan

  variables {
    managed_policies = {
      orders = { path = "/shared/", description = "Read orders.", json = "{\"Version\":\"2012-10-17\",\"Statement\":[]}" }
    }
  }

  assert {
    condition     = aws_iam_policy.this["orders"].policy == "{\"Version\":\"2012-10-17\",\"Statement\":[]}" && aws_iam_policy.this["orders"].path == "/shared/" && aws_iam_policy.this["orders"].description == "Read orders."
    error_message = "json must pass unchanged, and path and description must win over the role path."
  }
}

run "managed_policy_name_at_limit" {
  command = plan

  variables {
    name             = "workers"
    managed_policies = { (join("", [for i in range(111) : "k"])) = { statements = { Read = { actions = ["s3:GetObject"], resources = ["*"] } } } }
  }

  assert {
    condition     = one(values(aws_iam_policy.this)).name == "shop-dev-workers-${join("", [for i in range(111) : "k"])}" && length(one(values(aws_iam_policy.this)).name) == 128
    error_message = "A policy name must be at most 128 characters, with a hash only when shortened."
  }
}

run "managed_policy_name_shortened" {
  command = plan

  variables {
    name             = "workers"
    managed_policies = { (join("", [for i in range(112) : "k"])) = { statements = { Read = { actions = ["s3:GetObject"], resources = ["*"] } } } }
  }

  assert {
    condition     = one(values(aws_iam_policy.this)).name == "shop-dev-workers-${join("", [for i in range(105) : "k"])}-${substr(md5("shop-dev-workers-${join("", [for i in range(112) : "k"])}"), 0, 5)}" && length(one(values(aws_iam_policy.this)).name) == 128
    error_message = "A policy name must be at most 128 characters, with a hash only when shortened."
  }
}

run "inline_size_at_limit" {
  command = plan

  variables {
    inline_policies = {
      a = { statements = { Read = { actions = ["s3:GetObject"], resources = ["arn:aws:s3:::${replace(format("%4995s", ""), " ", "b")}"] } } }
      b = { statements = { Read = { actions = ["s3:GetObject"], resources = ["arn:aws:s3:::${replace(format("%4995s", ""), " ", "b")}"] } } }
    }
  }

  assert {
    condition     = sum([for policy in aws_iam_role_policy.this : length(policy.policy)]) == 10240
    error_message = "10,240 characters together must be accepted."
  }
}

run "inline_size_too_large" {
  command = plan

  variables {
    inline_policies = {
      a = { statements = { Read = { actions = ["s3:GetObject"], resources = ["arn:aws:s3:::${replace(format("%4995s", ""), " ", "b")}"] } } }
      b = { statements = { Read = { actions = ["s3:GetObject"], resources = ["arn:aws:s3:::${replace(format("%4996s", ""), " ", "b")}"] } } }
    }
  }

  expect_failures = [aws_iam_role_policy.this]
}

run "managed_size_at_limit" {
  command = plan

  variables {
    managed_policies = { a = { statements = { Read = { actions = ["s3:GetObject"], resources = ["arn:aws:s3:::${replace(format("%6019s", ""), " ", "b")}"] } } } }
  }

  assert {
    condition     = length(aws_iam_policy.this["a"].policy) == 6144
    error_message = "6,144 characters must be accepted."
  }
}

run "managed_size_too_large" {
  command = plan

  variables {
    managed_policies = { a = { statements = { Read = { actions = ["s3:GetObject"], resources = ["arn:aws:s3:::${replace(format("%6020s", ""), " ", "b")}"] } } } }
  }

  expect_failures = [aws_iam_policy.this]
}

run "white_space_not_counted" {
  command = plan

  variables {
    managed_policies = {
      a = { json = "{\"Version\":\"2012-10-17\",${format("%14000s", "")}\"Statement\":[]}" }
    }
    inline_policies = {
      a = { json = "{\"Version\":\"2012-10-17\",${format("%14000s", "")}\"Statement\":[]}" }
    }
  }

  assert {
    condition     = length(aws_iam_policy.this) == 1 && length(aws_iam_role_policy.this) == 1
    error_message = "IAM does not count white space, so the checks must not either."
  }
}

run "keep_lists" {
  command = plan

  variables {
    inline_policies          = { read = { statements = { Read = { actions = ["s3:GetObject"], resources = ["*"] } } } }
    managed_policy_arns      = { read_only = "arn:aws:iam::aws:policy/ReadOnlyAccess" }
    keep_inline_policy_names = ["scanner"]
    keep_policy_arns         = ["arn:aws:iam::111122223333:policy/security/scanner"]
  }

  assert {
    condition     = aws_iam_role_policies_exclusive.this[0].policy_names == toset(["read", "scanner"]) && keys(aws_iam_role_policy.this) == ["read"]
    error_message = "Kept names must be allowed but not created."
  }

  assert {
    condition     = aws_iam_role_policy_attachments_exclusive.this[0].policy_arns == toset(["arn:aws:iam::aws:policy/ReadOnlyAccess", "arn:aws:iam::111122223333:policy/security/scanner"]) && keys(aws_iam_role_policy_attachment.this) == ["read_only"]
    error_message = "Kept ARNs must be allowed but not given their own attachment."
  }
}

run "inline_guard_off" {
  command = plan

  variables {
    remove_unlisted_inline_policies = false
  }

  assert {
    condition     = length(aws_iam_role_policies_exclusive.this) == 0 && length(aws_iam_role_policy_attachments_exclusive.this) == 1
    error_message = "Only the inline guard must be off."
  }
}

run "attachment_guard_off" {
  command = plan

  variables {
    remove_unlisted_policy_attachments = false
  }

  assert {
    condition     = length(aws_iam_role_policies_exclusive.this) == 1 && length(aws_iam_role_policy_attachments_exclusive.this) == 0
    error_message = "Only the attachment guard must be off."
  }
}

run "force_detach_on" {
  command = plan

  variables {
    force_detach_policies = true
  }

  assert {
    condition     = aws_iam_role.this.force_detach_policies
    error_message = "force_detach_policies must reach the role."
  }
}

run "instance_profile" {
  command = plan

  variables {
    trusted_services        = ["ec2.amazonaws.com"]
    create_instance_profile = true
    path                    = "/app/"
    tags                    = { Team = "payments" }
  }

  assert {
    condition     = aws_iam_instance_profile.this[0].name == "shop-dev-worker" && aws_iam_instance_profile.this[0].role == "shop-dev-worker" && aws_iam_instance_profile.this[0].path == "/app/" && aws_iam_instance_profile.this[0].tags == aws_iam_role.this.tags
    error_message = "The instance profile must share the name, path and tags of the role."
  }
}

run "instance_profile_china" {
  command = plan

  override_data {
    target = data.aws_partition.current
    values = {
      partition = "aws-cn"
    }
  }

  variables {
    trusted_services        = ["ec2.amazonaws.com.cn"]
    create_instance_profile = true
  }

  assert {
    condition     = length(aws_iam_instance_profile.this) == 1
    error_message = "The China EC2 principal must be accepted."
  }
}

run "everything_on" {
  state_key = "toggle"
  command   = apply

  variables {
    trusted_services        = ["ec2.amazonaws.com"]
    create_instance_profile = true
    inline_policies         = { read = { statements = { Read = { actions = ["s3:GetObject"], resources = ["*"] } } } }
    managed_policies        = { orders = { statements = { Read = { actions = ["s3:GetObject"], resources = ["arn:aws:s3:::orders/*"] } } } }
    managed_policy_arns     = { read_only = "arn:aws:iam::aws:policy/ReadOnlyAccess" }
  }

  assert {
    condition     = output.id == "shop-dev-worker" && output.instance_profile_name == "shop-dev-worker"
    error_message = "The outputs must describe the role and its instance profile."
  }

  assert {
    condition     = output.policy_arns == tomap({ orders = "arn:aws:iam::111122223333:policy/shop-dev-worker-orders" })
    error_message = "policy_arns must hold each created policy by key."
  }

  assert {
    condition     = aws_iam_role_policy_attachment.created["orders"].policy_arn == aws_iam_policy.this["orders"].arn
    error_message = "The created policy must be the one attached."
  }

  assert {
    condition     = aws_iam_role_policy_attachments_exclusive.this[0].policy_arns == toset(["arn:aws:iam::aws:policy/ReadOnlyAccess", "arn:aws:iam::111122223333:policy/shop-dev-worker-orders"])
    error_message = "The attachment guard must list created and existing policies, or it would detach them."
  }
}

run "everything_off" {
  state_key = "toggle"
  command   = apply

  variables {
    trusted_services                   = ["ec2.amazonaws.com"]
    remove_unlisted_inline_policies    = false
    remove_unlisted_policy_attachments = false
  }

  assert {
    condition     = length(aws_iam_role_policy.this) + length(aws_iam_policy.this) + length(aws_iam_role_policy_attachment.this) + length(aws_iam_role_policy_attachment.created) + length(aws_iam_instance_profile.this) + length(aws_iam_role_policies_exclusive.this) + length(aws_iam_role_policy_attachments_exclusive.this) == 0
    error_message = "Every optional resource must go away on the same state."
  }

  assert {
    condition     = output.instance_profile_name == null && length(output.policy_arns) == 0
    error_message = "The outputs of switched off features must be empty."
  }
}

run "null_inputs" {
  command = plan

  variables {
    tags                               = null
    path                               = null
    max_session_duration               = null
    force_detach_policies              = null
    trust_conditions                   = null
    trusted_principals                 = null
    trusted_oidc                       = null
    trusted_saml                       = null
    inline_policies                    = null
    managed_policies                   = null
    managed_policy_arns                = null
    remove_unlisted_inline_policies    = null
    keep_inline_policy_names           = null
    remove_unlisted_policy_attachments = null
    keep_policy_arns                   = null
    create_instance_profile            = null
    description                        = null
    permissions_boundary_arn           = null
  }

  assert {
    condition     = aws_iam_role.this.path == "/" && aws_iam_role.this.max_session_duration == 3600 && !aws_iam_role.this.force_detach_policies && length(aws_iam_role_policies_exclusive.this) == 1 && length(aws_iam_role_policy_attachments_exclusive.this) == 1 && length(aws_iam_instance_profile.this) == 0
    error_message = "Null must mean the default for every optional input."
  }
}

run "description_at_limit" {
  command = plan

  variables {
    description = join("", [for i in range(1000) : "d"])
  }

  assert {
    condition     = length(aws_iam_role.this.description) == 1000
    error_message = "1,000 characters must be accepted."
  }
}

run "tags_at_limit" {
  command = plan

  variables {
    tags = { for i in range(46) : "key${i}" => "value" }
  }

  assert {
    condition     = length(aws_iam_role.this.tags) == 50
    error_message = "46 tags plus the 4 governance tags must be accepted."
  }
}

run "trusted_principals_null_entry" {
  command = plan

  variables {
    trusted_principals = { x = null }
  }

  expect_failures = [var.trusted_principals]
}

run "trusted_principals_nobody" {
  command = plan

  variables {
    trusted_principals = { x = { external_id = "abc" } }
  }

  expect_failures = [var.trusted_principals]
}

run "trusted_principals_bad_account" {
  command = plan

  variables {
    trusted_principals = { x = { account_ids = ["123"] } }
  }

  expect_failures = [var.trusted_principals]
}

run "trusted_principals_null_account" {
  command = plan

  variables {
    trusted_principals = { x = { account_ids = [null] } }
  }

  expect_failures = [var.trusted_principals]
}

run "trusted_principals_wildcard_arn" {
  command = plan

  variables {
    trusted_principals = { x = { arns = ["arn:aws:iam::111122223333:role/*"] } }
  }

  expect_failures = [var.trusted_principals]
}

run "trusted_principals_root_arn" {
  command = plan

  variables {
    trusted_principals = { x = { arns = ["arn:aws:iam::111122223333:root"] } }
  }

  expect_failures = [var.trusted_principals]
}

run "trusted_principals_question_mark_arn" {
  command = plan

  variables {
    trusted_principals = { x = { arns = ["arn:aws:iam::111122223333:role/app?"] } }
  }

  expect_failures = [var.trusted_principals]
}

run "trusted_principals_bad_organization" {
  command = plan

  variables {
    trusted_principals = { x = { organization_id = "ou-abcd-12345678" } }
  }

  expect_failures = [var.trusted_principals]
}

run "trusted_principals_short_external_id" {
  command = plan

  variables {
    trusted_principals = { x = { account_ids = ["111122223333"], external_id = "a" } }
  }

  expect_failures = [var.trusted_principals]
}

run "trusted_principals_long_external_id" {
  command = plan

  variables {
    trusted_principals = { x = { account_ids = ["111122223333"], external_id = replace(format("%1225s", ""), " ", "a") } }
  }

  expect_failures = [var.trusted_principals]
}

run "trusted_principals_external_id_space" {
  command = plan

  variables {
    trusted_principals = { x = { account_ids = ["111122223333"], external_id = "a b" } }
  }

  expect_failures = [var.trusted_principals]
}

run "trusted_principals_third_party_no_external_id" {
  command = plan

  variables {
    trusted_principals = { x = { account_ids = ["111122223333"], third_party = true } }
  }

  expect_failures = [var.trusted_principals]
}

run "trusted_oidc_null_entry" {
  command = plan

  variables {
    trusted_oidc = { x = null }
  }

  expect_failures = [var.trusted_oidc]
}

run "trusted_oidc_bad_provider" {
  command = plan

  variables {
    trusted_oidc = { x = { provider_arn = "arn:aws:iam::111122223333:saml-provider/okta", subjects = ["repo:my-org/app:*"] } }
  }

  expect_failures = [var.trusted_oidc]
}

run "trusted_oidc_null_provider" {
  command = plan

  variables {
    trusted_oidc = { x = { provider_arn = null, subjects = ["repo:my-org/app:*"] } }
  }

  expect_failures = [var.trusted_oidc]
}

run "trusted_oidc_no_audience" {
  command = plan

  variables {
    trusted_oidc = { x = { provider_arn = "arn:aws:iam::111122223333:oidc-provider/token.actions.githubusercontent.com", audiences = [], subjects = ["repo:my-org/app:*"] } }
  }

  expect_failures = [var.trusted_oidc]
}

run "trusted_oidc_wildcard_audience" {
  command = plan

  variables {
    trusted_oidc = { x = { provider_arn = "arn:aws:iam::111122223333:oidc-provider/token.actions.githubusercontent.com", audiences = ["*"], subjects = ["repo:my-org/app:*"] } }
  }

  expect_failures = [var.trusted_oidc]
}

run "trusted_oidc_no_subject" {
  command = plan

  variables {
    trusted_oidc = { x = { provider_arn = "arn:aws:iam::111122223333:oidc-provider/token.actions.githubusercontent.com", subjects = [] } }
  }

  expect_failures = [var.trusted_oidc]
}

run "trusted_oidc_null_subjects" {
  command = plan

  variables {
    trusted_oidc = { x = { provider_arn = "arn:aws:iam::111122223333:oidc-provider/token.actions.githubusercontent.com", subjects = null } }
  }

  expect_failures = [var.trusted_oidc]
}

run "trusted_oidc_empty_subject" {
  command = plan

  variables {
    trusted_oidc = { x = { provider_arn = "arn:aws:iam::111122223333:oidc-provider/token.actions.githubusercontent.com", subjects = [""] } }
  }

  expect_failures = [var.trusted_oidc]
}

run "trusted_oidc_any_subject" {
  command = plan

  variables {
    trusted_oidc = { x = { provider_arn = "arn:aws:iam::111122223333:oidc-provider/token.actions.githubusercontent.com", subjects = ["*"] } }
  }

  expect_failures = [var.trusted_oidc]
}

run "trusted_oidc_any_repo" {
  command = plan

  variables {
    trusted_oidc = { x = { provider_arn = "arn:aws:iam::111122223333:oidc-provider/token.actions.githubusercontent.com", subjects = ["repo:*"] } }
  }

  expect_failures = [var.trusted_oidc]
}

run "trusted_oidc_partial_prefix" {
  command = plan

  variables {
    trusted_oidc = { x = { provider_arn = "arn:aws:iam::111122223333:oidc-provider/token.actions.githubusercontent.com", subjects = ["rep*"] } }
  }

  expect_failures = [var.trusted_oidc]
}

run "trusted_oidc_any_owner" {
  command = plan

  variables {
    trusted_oidc = { x = { provider_arn = "arn:aws:iam::111122223333:oidc-provider/token.actions.githubusercontent.com", subjects = ["repo:my-org*/app:*"] } }
  }

  expect_failures = [var.trusted_oidc]
}

run "trusted_oidc_any_gitlab_group" {
  command = plan

  variables {
    trusted_oidc = { x = { provider_arn = "arn:aws:iam::111122223333:oidc-provider/token.actions.githubusercontent.com", subjects = ["project_path:my-group*"] } }
  }

  expect_failures = [var.trusted_oidc]
}

run "trusted_saml_null_entry" {
  command = plan

  variables {
    trusted_saml = { x = null }
  }

  expect_failures = [var.trusted_saml]
}

run "trusted_saml_bad_provider" {
  command = plan

  variables {
    trusted_saml = { x = { provider_arn = "arn:aws:iam::111122223333:oidc-provider/token.actions.githubusercontent.com" } }
  }

  expect_failures = [var.trusted_saml]
}

run "trusted_saml_http_audience" {
  command = plan

  variables {
    trusted_saml = { x = { provider_arn = "arn:aws:iam::111122223333:saml-provider/okta", audiences = ["http://signin.aws.amazon.com/saml"] } }
  }

  expect_failures = [var.trusted_saml]
}

run "trusted_saml_wildcard_audience" {
  command = plan

  variables {
    trusted_saml = { x = { provider_arn = "arn:aws:iam::111122223333:saml-provider/okta", audiences = ["https://*"] } }
  }

  expect_failures = [var.trusted_saml]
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
    inline_policies = { x = { statements = { Read = { actions = ["s3:Get*"], resources = ["*"] } } } }
  }

  expect_failures = [var.inline_policies]
}

run "inline_policies_allow_star" {
  command = plan

  variables {
    inline_policies = { x = { statements = { Read = { actions = ["*"], resources = ["*"] } } } }
  }

  expect_failures = [var.inline_policies]
}

run "inline_policies_deny_malformed" {
  command = plan

  variables {
    inline_policies = { x = { statements = { Read = { effect = "Deny", actions = ["s3"], resources = ["*"] } } } }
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

run "managed_policies_neither" {
  command = plan

  variables {
    managed_policies = { x = {} }
  }

  expect_failures = [var.managed_policies]
}

run "managed_policies_both" {
  command = plan

  variables {
    managed_policies = { x = { json = "{}", statements = { Read = { actions = ["s3:GetObject"], resources = ["*"] } } } }
  }

  expect_failures = [var.managed_policies]
}

run "managed_policies_bad_sid" {
  command = plan

  variables {
    managed_policies = { x = { statements = { "read-orders" = { actions = ["s3:GetObject"], resources = ["*"] } } } }
  }

  expect_failures = [var.managed_policies]
}

run "managed_policies_bad_effect" {
  command = plan

  variables {
    managed_policies = { x = { statements = { Read = { effect = "allow", actions = ["s3:GetObject"], resources = ["*"] } } } }
  }

  expect_failures = [var.managed_policies]
}

run "managed_policies_no_actions" {
  command = plan

  variables {
    managed_policies = { x = { statements = { Read = { actions = [], resources = ["*"] } } } }
  }

  expect_failures = [var.managed_policies]
}

run "managed_policies_allow_wildcard" {
  command = plan

  variables {
    managed_policies = { x = { statements = { Read = { actions = ["s3:Get*"], resources = ["*"] } } } }
  }

  expect_failures = [var.managed_policies]
}

run "managed_policies_allow_star" {
  command = plan

  variables {
    managed_policies = { x = { statements = { Read = { actions = ["*"], resources = ["*"] } } } }
  }

  expect_failures = [var.managed_policies]
}

run "managed_policies_deny_malformed" {
  command = plan

  variables {
    managed_policies = { x = { statements = { Read = { effect = "Deny", actions = ["s3"], resources = ["*"] } } } }
  }

  expect_failures = [var.managed_policies]
}

run "managed_policies_no_resources" {
  command = plan

  variables {
    managed_policies = { x = { statements = { Read = { actions = ["s3:GetObject"], resources = [] } } } }
  }

  expect_failures = [var.managed_policies]
}

run "managed_policies_bad_resource" {
  command = plan

  variables {
    managed_policies = { x = { statements = { Read = { actions = ["s3:GetObject"], resources = ["orders"] } } } }
  }

  expect_failures = [var.managed_policies]
}

run "managed_policies_condition_no_values" {
  command = plan

  variables {
    managed_policies = { x = { statements = { Read = { actions = ["s3:GetObject"], resources = ["*"], conditions = [{ test = "Bool", variable = "aws:SecureTransport", values = [] }] } } } }
  }

  expect_failures = [var.managed_policies]
}

run "managed_policies_condition_twice" {
  command = plan

  variables {
    managed_policies = { x = { statements = { Read = { actions = ["s3:GetObject"], resources = ["*"], conditions = [{ test = "StringEquals", variable = "aws:SourceVpce", values = ["a"] }, { test = "StringEquals", variable = "AWS:sourcevpce", values = ["a"] }] } } } }
  }

  expect_failures = [var.managed_policies]
}

run "managed_policies_null_entry" {
  command = plan

  variables {
    managed_policies = { x = null }
  }

  expect_failures = [var.managed_policies]
}

run "managed_policies_bad_key" {
  command = plan

  variables {
    managed_policies = { "bad key" = { json = "{}" } }
  }

  expect_failures = [var.managed_policies]
}

run "managed_policies_long_key" {
  command = plan

  variables {
    managed_policies = { (join("", [for i in range(129) : "k"])) = { json = "{}" } }
  }

  expect_failures = [var.managed_policies]
}

run "managed_policies_not_json" {
  command = plan

  variables {
    managed_policies = { x = { json = "Version: 2012-10-17" } }
  }

  expect_failures = [var.managed_policies]
}

run "managed_policies_json_array" {
  command = plan

  variables {
    managed_policies = { x = { json = "[]" } }
  }

  expect_failures = [var.managed_policies]
}

run "managed_policies_long_description" {
  command = plan

  variables {
    managed_policies = { x = { json = "{}", description = join("", [for i in range(1001) : "d"]) } }
  }

  expect_failures = [var.managed_policies]
}

run "managed_policies_bad_path" {
  command = plan

  variables {
    managed_policies = { x = { json = "{}", path = "app" } }
  }

  expect_failures = [var.managed_policies]
}

run "managed_policies_long_path" {
  command = plan

  variables {
    managed_policies = { x = { json = "{}", path = "/${join("", [for i in range(511) : "p"])}/" } }
  }

  expect_failures = [var.managed_policies]
}

run "deny_star_accepted" {
  command = plan

  variables {
    inline_policies = { x = { statements = { Read = { effect = "Deny", actions = ["*"], resources = ["*"] } } } }
  }

  assert {
    condition     = jsondecode(aws_iam_role_policy.this["x"].policy).Statement[0].Action == ["*"]
    error_message = "A Deny may use *."
  }
}

run "keep_inline_policy_names_bad_name" {
  command = plan

  variables {
    keep_inline_policy_names = ["bad name"]
  }

  expect_failures = [var.keep_inline_policy_names]
}

run "keep_inline_policy_names_null_name" {
  command = plan

  variables {
    keep_inline_policy_names = [null]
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

run "keep_policy_arns_null_arn" {
  command = plan

  variables {
    keep_policy_arns = [null]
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

run "keep_policy_arns_other_partition" {
  command = plan

  variables {
    keep_policy_arns = ["arn:aws-cn:iam::aws:policy/ReadOnlyAccess"]
  }

  expect_failures = [aws_iam_role_policy_attachments_exclusive.this]
}

run "create_instance_profile_without_ec2" {
  command = plan

  variables {
    create_instance_profile = true
  }

  expect_failures = [var.create_instance_profile]
}

run "trusted_principals_other_partition" {
  command = plan

  variables {
    trusted_principals = { x = { arns = ["arn:aws-us-gov:iam::111122223333:role/app"] } }
  }

  expect_failures = [aws_iam_role.this]
}

run "trusted_oidc_other_partition" {
  command = plan

  variables {
    trusted_oidc = { x = { provider_arn = "arn:aws-us-gov:iam::111122223333:oidc-provider/token.actions.githubusercontent.com", subjects = ["repo:my-org/app:*"] } }
  }

  expect_failures = [aws_iam_role.this]
}

run "trusted_saml_other_partition" {
  command = plan

  variables {
    trusted_saml = { x = { provider_arn = "arn:aws-us-gov:iam::111122223333:saml-provider/okta" } }
  }

  expect_failures = [aws_iam_role.this]
}

run "null_object_fields" {
  command = plan

  variables {
    trust_conditions = {
      "lambda.amazonaws.com" = { source_accounts = ["111122223333"], source_arns = null }
    }
    trusted_principals = {
      ops = { account_ids = ["111122223333"], arns = null, organization_id = null, external_id = null, third_party = null, require_mfa = null }
    }
    trusted_oidc = {
      github = { provider_arn = "arn:aws:iam::111122223333:oidc-provider/token.actions.githubusercontent.com", audiences = null, subjects = ["repo:my-org/app:*"] }
    }
    trusted_saml = {
      okta = { provider_arn = "arn:aws:iam::111122223333:saml-provider/okta", audiences = null }
    }
    inline_policies = {
      a = { json = "{}", statements = null }
      b = { json = null, statements = { Read = { effect = null, actions = ["s3:GetObject"], resources = ["*"], conditions = null } } }
    }
    managed_policies = {
      a = { description = null, path = null, json = "{}", statements = null }
      b = { json = null, statements = { Read = { effect = null, actions = ["s3:GetObject"], resources = ["*"], conditions = null } } }
    }
  }

  assert {
    condition     = length(jsondecode(aws_iam_role.this.assume_role_policy).Statement) == 4 && jsondecode(aws_iam_role.this.assume_role_policy).Statement[2].Condition.StringEquals["token.actions.githubusercontent.com:aud"] == ["sts.amazonaws.com"]
    error_message = "A null field must take its default."
  }

  assert {
    condition     = aws_iam_role_policy.this["b"].policy == aws_iam_policy.this["b"].policy && jsondecode(aws_iam_policy.this["b"].policy).Statement[0].Effect == "Allow" && !can(jsondecode(aws_iam_policy.this["b"].policy).Statement[0].Condition)
    error_message = "A statement with null fields must be an Allow without conditions."
  }
}
