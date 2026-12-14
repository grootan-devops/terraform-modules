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
    condition     = aws_iam_role_policies_exclusive.this.role_name == "shop-dev-worker" && length(aws_iam_role_policies_exclusive.this.policy_names) == 0
    error_message = "The inline exclusive resource must exist with an empty set."
  }

  assert {
    condition     = aws_iam_role_policy_attachments_exclusive.this.role_name == "shop-dev-worker" && length(aws_iam_role_policy_attachments_exclusive.this.policy_arns) == 0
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
    condition     = aws_iam_role_policies_exclusive.this.role_name == aws_iam_role.this.name && aws_iam_role_policy_attachments_exclusive.this.role_name == aws_iam_role.this.name
    error_message = "Exclusive resources must use the truncated role name."
  }
}

run "kms_not_applicable" {
  command = plan

  variables {
    inline_policies = {
      decrypt = "{\"Version\":\"2012-10-17\",\"Statement\":[{\"Effect\":\"Allow\",\"Action\":[\"kms:Decrypt\"],\"Resource\":\"arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e\"}]}"
    }
  }

  assert {
    condition     = aws_iam_role_policy.this["decrypt"].policy == "{\"Version\":\"2012-10-17\",\"Statement\":[{\"Effect\":\"Allow\",\"Action\":[\"kms:Decrypt\"],\"Resource\":\"arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e\"}]}"
    error_message = "A caller policy granting kms actions must pass through unchanged; the module takes no kms_key_arn."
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
    condition     = alltrue([for statement in jsondecode(aws_iam_role.this.assume_role_policy).Statement : statement.Action == "sts:AssumeRole" && statement.Effect == "Allow"])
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
        source_accounts = ["111122223333", "444455556666"]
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
          Action = "sts:AssumeRole"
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
          Action = "sts:AssumeRole"
          Condition = {
            StringEquals = {
              "aws:SourceAccount" = ["111122223333", "444455556666"]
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
      read  = "{\"Version\":\"2012-10-17\",\"Statement\":[{\"Effect\":\"Allow\",\"Action\":\"sqs:ReceiveMessage\",\"Resource\":\"arn:aws:sqs:us-east-1:111122223333:orders\"}]}"
      write = "{\"Version\":\"2012-10-17\",\"Statement\":[{\"Effect\":\"Allow\",\"Action\":\"sqs:SendMessage\",\"Resource\":\"arn:aws:sqs:us-east-1:111122223333:orders\"}]}"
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
    condition     = aws_iam_role_policies_exclusive.this.policy_names == toset(["read", "write"])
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
    condition     = aws_iam_role_policy_attachments_exclusive.this.policy_arns == toset(["arn:aws:iam::aws:policy/ReadOnlyAccess", "arn:aws:iam::111122223333:policy/app/orders-access"])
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
    condition     = length(aws_iam_role_policies_exclusive.this.policy_names) == 0 && length(aws_iam_role_policy_attachments_exclusive.this.policy_arns) == 0
    error_message = "Both exclusive resources must be planned with empty sets."
  }
}

run "wildcard_passthrough" {
  command = plan

  variables {
    inline_policies = {
      admin = <<-EOT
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
    condition     = aws_iam_role_policy_attachments_exclusive.this.policy_arns == toset(["arn:aws:iam::aws:policy/ReadOnlyAccess"])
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
    error_message = "A key rename plans one attachment under the new key for the same ARN. Destroy of the old key and its order against the create cannot be asserted by terraform test; they were confirmed with terraform test -verbose."
  }

  assert {
    condition     = aws_iam_role_policy_attachments_exclusive.this.policy_arns == toset(["arn:aws:iam::aws:policy/ReadOnlyAccess"])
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
      "bad key" = "{\"Version\":\"2012-10-17\",\"Statement\":[]}"
    }
  }

  expect_failures = [var.inline_policies]
}

run "inline_policies_key_too_long" {
  command = plan

  variables {
    inline_policies = {
      (join("", [for i in range(129) : "k"])) = "{\"Version\":\"2012-10-17\",\"Statement\":[]}"
    }
  }

  expect_failures = [var.inline_policies]
}

run "inline_policies_not_json" {
  command = plan

  variables {
    inline_policies = {
      broken = "Version: 2012-10-17"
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
      array = "[{\"Effect\":\"Allow\"}]"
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

  expect_failures = [aws_iam_role.this]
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
