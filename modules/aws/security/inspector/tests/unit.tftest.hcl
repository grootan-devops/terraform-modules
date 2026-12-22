# Unit tests with a mocked AWS provider. No AWS call is made.
#
# Baseline items with nothing to assert in this module (spec section 10):
#   B6 kms_key: the module has no kms_key_arn input (no Inspector resource takes a key).
#   B8 alarms: the module creates no alarm.
#   B9 role: the module creates no role (Inspector uses service-linked roles).
# Terraform test cannot assert that a variable or resource type is absent, so these are stated
# in the README and checked by review, not here.

mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = {
      account_id = "111122223333"
    }
  }

  mock_resource "aws_inspector2_filter" {
    defaults = {
      arn = "arn:aws:inspector2:eu-west-1:111122223333:owner/111122223333/filter/abcdef0123456789"
    }
  }

  mock_resource "aws_inspector2_member_association" {
    defaults = {
      relationship_status = "ENABLED"
    }
  }

  mock_resource "aws_inspector2_organization_configuration" {
    defaults = {
      max_account_limit_reached = false
    }
  }
}

variables {
  application = "orders"
  environment = "dev"
  name        = "scan"
}

# B1: nothing is created by default.
run "defaults" {
  command = plan

  assert {
    condition     = length(aws_inspector2_enabler.this) == 0
    error_message = "The enabler must be off by default."
  }

  assert {
    condition     = length(aws_inspector2_delegated_admin_account.this) == 0 && length(aws_inspector2_organization_configuration.this) == 0 && length(aws_inspector2_member_association.this) == 0
    error_message = "No organization resource may be planned by default."
  }

  assert {
    condition     = length(aws_inspector2_filter.this) == 0
    error_message = "No filter may be planned by default."
  }

  assert {
    condition     = output.id == null && output.name == "orders-dev-scan"
    error_message = "id must be null and name the rendered name by default."
  }

  assert {
    condition     = output.enabled_resource_types == {} && output.filter_arns == {} && output.member_relationship_status == {}
    error_message = "Map outputs must be empty by default."
  }
}

# B1: a filter carries the four mandatory tags and the rendered filter name.
run "defaults_filter_tags" {
  command = plan

  variables {
    filters = {
      ignore-test = {
        criteria = { resource_id = [{ comparison = "PREFIX", value = "i-0test" }] }
      }
    }
  }

  assert {
    condition     = aws_inspector2_filter.this["ignore-test"].name == "orders-dev-scan-ignore-test"
    error_message = "The filter name must be <rendered_name>-<key>."
  }

  assert {
    condition     = aws_inspector2_filter.this["ignore-test"].action == "NONE"
    error_message = "action must default to NONE."
  }

  assert {
    condition = aws_inspector2_filter.this["ignore-test"].tags == tomap({
      Application = "orders"
      Environment = "dev"
      Name        = "orders-dev-scan-ignore-test"
      ManagedBy   = "Terraform"
    })
    error_message = "The filter must carry exactly the four mandatory tags."
  }
}

# B2: caller tags are kept.
run "caller_tags" {
  command = plan

  variables {
    tags = { CostCentre = "cc-100" }
    filters = {
      ignore-test = {
        criteria = { resource_id = [{ comparison = "PREFIX", value = "i-0test" }] }
        tags     = { Team = "security" }
      }
    }
  }

  assert {
    condition     = aws_inspector2_filter.this["ignore-test"].tags["CostCentre"] == "cc-100" && aws_inspector2_filter.this["ignore-test"].tags["Team"] == "security"
    error_message = "Module-wide and per-filter caller tags must be kept."
  }
}

# B3: caller tags cannot overwrite mandatory tags.
run "tag_precedence" {
  command = plan

  variables {
    tags = { Name = "caller-name", ManagedBy = "caller" }
    filters = {
      ignore-test = {
        criteria = { resource_id = [{ comparison = "PREFIX", value = "i-0test" }] }
        tags     = { Name = "filter-name", Environment = "caller-env" }
      }
    }
  }

  assert {
    condition     = aws_inspector2_filter.this["ignore-test"].tags["Name"] == "orders-dev-scan-ignore-test"
    error_message = "Name must be the rendered filter name."
  }

  assert {
    condition     = aws_inspector2_filter.this["ignore-test"].tags["ManagedBy"] == "Terraform" && aws_inspector2_filter.this["ignore-test"].tags["Environment"] == "dev"
    error_message = "ManagedBy and Environment must not be overwritable."
  }
}

# B4: environment is a label from a fixed list.
run "environment_label_invalid" {
  command = plan

  variables {
    environment = "qa"
  }

  expect_failures = [var.environment]
}

# B4: prod plans the same resources as dev; only labels change.
run "environment_label_prod" {
  command = plan

  variables {
    environment = "prod"
    filters = {
      ignore-test = {
        criteria = { resource_id = [{ comparison = "PREFIX", value = "i-0test" }] }
      }
    }
  }

  assert {
    condition     = length(aws_inspector2_enabler.this) == 0 && length(aws_inspector2_filter.this) == 1
    error_message = "prod must plan the same resources as dev."
  }

  assert {
    condition     = aws_inspector2_filter.this["ignore-test"].action == "NONE" && aws_inspector2_filter.this["ignore-test"].tags["Environment"] == "prod"
    error_message = "prod must differ from dev only in labels."
  }

  assert {
    condition     = aws_inspector2_filter.this["ignore-test"].name == "orders-prod-scan-ignore-test"
    error_message = "The filter name must carry the prod label."
  }
}

# B5 and V11: a filter name over 64 characters fails at plan.
run "long_name" {
  command = plan

  variables {
    filters = {
      a-very-long-filter-key-that-pushes-the-rendered-name-past-limit = {
        criteria = { resource_id = [{ comparison = "PREFIX", value = "i-0test" }] }
      }
    }
  }

  expect_failures = [var.filters]
}

run "enabler_ec2_ecr" {
  variables {
    enabler = {
      create         = true
      account_ids    = ["444455556666", "777788889999"]
      resource_types = ["EC2", "ECR"]
    }
  }

  assert {
    condition     = length(aws_inspector2_enabler.this) == 1
    error_message = "The enabler must be created when enabler.create = true."
  }

  assert {
    condition     = aws_inspector2_enabler.this[0].account_ids == toset(["444455556666", "777788889999"]) && aws_inspector2_enabler.this[0].resource_types == toset(["EC2", "ECR"])
    error_message = "The enabler must pass account_ids and resource_types through."
  }

  assert {
    condition = tomap(output.enabled_resource_types) == tomap({
      "444455556666" = toset(["EC2", "ECR"])
      "777788889999" = toset(["EC2", "ECR"])
    })
    error_message = "enabled_resource_types must map each account to the enabled types."
  }

  assert {
    condition     = output.id != null
    error_message = "id must be set when the enabler is created."
  }
}

run "enabler_lambda_code" {
  command = plan

  variables {
    enabler = {
      create         = true
      account_ids    = ["111122223333"]
      resource_types = ["LAMBDA", "LAMBDA_CODE"]
    }
  }

  assert {
    condition     = aws_inspector2_enabler.this[0].resource_types == toset(["LAMBDA", "LAMBDA_CODE"])
    error_message = "LAMBDA with LAMBDA_CODE must be accepted."
  }
}

run "delegated_admin" {
  command = plan

  variables {
    organization = { delegated_admin_account_id = "999988887777" }
  }

  assert {
    condition     = aws_inspector2_delegated_admin_account.this[0].account_id == "999988887777"
    error_message = "The delegated administrator must be the given account."
  }

  assert {
    condition     = length(aws_inspector2_member_association.this) == 0 && length(aws_inspector2_organization_configuration.this) == 0
    error_message = "Setting only the delegated administrator must plan no member or organization configuration."
  }
}

run "admin_auto_enable" {
  variables {
    organization = {
      auto_enable        = { ec2 = true, ecr = true }
      member_account_ids = ["444455556666", "777788889999"]
    }
  }

  assert {
    condition     = aws_inspector2_organization_configuration.this[0].auto_enable[0].ec2 && aws_inspector2_organization_configuration.this[0].auto_enable[0].ecr
    error_message = "auto_enable must pass ec2 and ecr through."
  }

  assert {
    condition     = !aws_inspector2_organization_configuration.this[0].auto_enable[0].lambda && !aws_inspector2_organization_configuration.this[0].auto_enable[0].lambda_code && !aws_inspector2_organization_configuration.this[0].auto_enable[0].code_repository
    error_message = "Optional auto_enable fields must default to false."
  }

  assert {
    condition     = keys(aws_inspector2_member_association.this) == ["444455556666", "777788889999"]
    error_message = "Member associations must be keyed by account ID."
  }

  assert {
    condition     = output.member_relationship_status == { "444455556666" = "ENABLED", "777788889999" = "ENABLED" }
    error_message = "member_relationship_status must map each member to its status."
  }

  assert {
    condition     = output.organization_max_account_limit_reached == false && length(aws_inspector2_delegated_admin_account.this) == 0
    error_message = "organization_max_account_limit_reached must be read from the configuration."
  }
}

run "suppress_filter" {
  variables {
    filters = {
      accepted-cve = {
        action      = "SUPPRESS"
        description = "Accepted risk for one CVE."
        reason      = "Risk accepted by the security owner."
        criteria    = { vulnerability_id = [{ comparison = "EQUALS", value = "CVE-2024-0001" }] }
      }
    }
  }

  assert {
    condition     = aws_inspector2_filter.this["accepted-cve"].action == "SUPPRESS" && aws_inspector2_filter.this["accepted-cve"].reason == "Risk accepted by the security owner."
    error_message = "A SUPPRESS filter must keep its action and reason."
  }

  assert {
    condition     = one(aws_inspector2_filter.this["accepted-cve"].filter_criteria[0].vulnerability_id).value == "CVE-2024-0001" && one(aws_inspector2_filter.this["accepted-cve"].filter_criteria[0].vulnerability_id).comparison == "EQUALS"
    error_message = "The vulnerability_id criterion must be passed through."
  }

  assert {
    condition     = length(aws_inspector2_filter.this["accepted-cve"].filter_criteria[0].resource_id) == 0
    error_message = "Unset criteria must not be sent."
  }

  assert {
    condition     = keys(output.filter_arns) == ["accepted-cve"] && startswith(output.filter_arns["accepted-cve"], "arn:aws:inspector2:")
    error_message = "filter_arns must map the filter key to its ARN."
  }
}

# Provider docs: the calling account is enabled alone or not at all, never mixed with members.
run "enabler_mixes_caller_and_members" {
  command = plan

  variables {
    enabler = { create = true, account_ids = ["111122223333", "444455556666"], resource_types = ["EC2"] }
  }

  expect_failures = [aws_inspector2_enabler.this]
}

# The delegated administrator cannot associate itself as a member.
run "member_is_caller" {
  command = plan

  variables {
    organization = { member_account_ids = ["111122223333"] }
  }

  expect_failures = [aws_inspector2_member_association.this]
}

# V1
run "v1_account_id_11_digits" {
  command = plan

  variables {
    enabler = { create = true, account_ids = ["11112222333"], resource_types = ["EC2"] }
  }

  expect_failures = [var.enabler]
}

# V1
run "v1_account_ids_empty_when_create" {
  command = plan

  variables {
    enabler = { create = true, resource_types = ["EC2"] }
  }

  expect_failures = [var.enabler]
}

# V2
run "v2_unknown_resource_type" {
  command = plan

  variables {
    enabler = { create = true, account_ids = ["111122223333"], resource_types = ["EC2", "S3"] }
  }

  expect_failures = [var.enabler]
}

# V2
run "v2_resource_types_empty_when_create" {
  command = plan

  variables {
    enabler = { create = true, account_ids = ["111122223333"] }
  }

  expect_failures = [var.enabler]
}

# V3
run "v3_lambda_code_without_lambda" {
  command = plan

  variables {
    enabler = { create = true, account_ids = ["111122223333"], resource_types = ["LAMBDA_CODE"] }
  }

  expect_failures = [var.enabler]
}

# V4
run "v4_delegated_admin_bad_id" {
  command = plan

  variables {
    organization = { delegated_admin_account_id = "99998888777a" }
  }

  expect_failures = [var.organization]
}

# V5
run "v5_member_bad_id" {
  command = plan

  variables {
    organization = { member_account_ids = ["1111222233334"] }
  }

  expect_failures = [var.organization]
}

# V6
run "v6_lambda_code_without_lambda" {
  command = plan

  variables {
    organization = {
      auto_enable = { ec2 = true, ecr = true, lambda = false, lambda_code = true }
    }
  }

  expect_failures = [var.organization]
}

# V7
run "v7_key_with_space" {
  command = plan

  variables {
    filters = {
      "bad key" = {
        criteria = { resource_id = [{ comparison = "EQUALS", value = "i-0test" }] }
      }
    }
  }

  expect_failures = [var.filters]
}

# V7: a dot is valid in a filter name (V11) but not in a key, so only V7 fails.
run "v7_key_with_dot" {
  command = plan

  variables {
    filters = {
      "bad.key" = {
        criteria = { resource_id = [{ comparison = "EQUALS", value = "i-0test" }] }
      }
    }
  }

  expect_failures = [var.filters]
}

# V8
run "v8_action_allow" {
  command = plan

  variables {
    filters = {
      allow = {
        action   = "ALLOW"
        criteria = { resource_id = [{ comparison = "EQUALS", value = "i-0test" }] }
      }
    }
  }

  expect_failures = [var.filters]
}

# V9: at least one criterion.
run "v9_empty_criteria" {
  command = plan

  variables {
    filters = {
      empty = { criteria = {} }
    }
  }

  expect_failures = [var.filters]
}

# V9: comparison from the allowed list.
run "v9_unknown_comparison" {
  command = plan

  variables {
    filters = {
      contains = {
        criteria = { title = [{ comparison = "CONTAINS", value = "openssl" }] }
      }
    }
  }

  expect_failures = [var.filters]
}

# V9: at most 10 entries per criteria field.
run "v9_too_many_entries" {
  command = plan

  variables {
    filters = {
      many = {
        criteria = { severity = [for i in range(11) : { comparison = "EQUALS", value = "LOW${i}" }] }
      }
    }
  }

  expect_failures = [var.filters]
}

# V10
run "v10_suppress_without_reason" {
  command = plan

  variables {
    filters = {
      hide = {
        action   = "SUPPRESS"
        criteria = { severity = [{ comparison = "EQUALS", value = "LOW" }] }
      }
    }
  }

  expect_failures = [var.filters]
}

# CreateFilter: description and reason are 1 to 512 characters.
run "filter_description_too_long" {
  command = plan

  variables {
    filters = {
      long-text = {
        description = join("", [for i in range(513) : "x"])
        criteria    = { severity = [{ comparison = "EQUALS", value = "LOW" }] }
      }
    }
  }

  expect_failures = [var.filters]
}

# Standard 12: at most 46 module tags.
run "tags_over_limit" {
  command = plan

  variables {
    tags = { for i in range(43) : "Key${i}" => "value" }
  }

  expect_failures = [var.tags]
}

# Standard 12: the per-filter limit counts module-wide, per-filter and mandatory tags together.
run "filter_tags_over_limit" {
  command = plan

  variables {
    tags = { for i in range(30) : "Key${i}" => "value" }
    filters = {
      tagged = {
        criteria = { severity = [{ comparison = "EQUALS", value = "LOW" }] }
        tags     = { for i in range(13) : "Filter${i}" => "value" }
      }
    }
  }

  expect_failures = [var.filters]
}
