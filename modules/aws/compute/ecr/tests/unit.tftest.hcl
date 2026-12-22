mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = {
      account_id = "111122223333"
      arn        = "arn:aws:iam::111122223333:role/terraform"
      user_id    = "AROAEXAMPLEID:terraform"
    }
  }

  mock_data "aws_region" {
    defaults = {
      region      = "us-east-1"
      name        = "us-east-1"
      description = "US East (N. Virginia)"
      endpoint    = "ec2.us-east-1.amazonaws.com"
    }
  }

  mock_data "aws_kms_key" {
    defaults = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  mock_resource "aws_ecr_repository" {
    defaults = {
      arn            = "arn:aws:ecr:us-east-1:111122223333:repository/orders-dev-api"
      repository_url = "111122223333.dkr.ecr.us-east-1.amazonaws.com/orders-dev-api"
      registry_id    = "111122223333"
    }
  }
}

variables {
  application = "orders"
  environment = "dev"
  name        = "api"
  kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
}

# ---------------------------------------------------------------------------------------------
# Positive runs
# ---------------------------------------------------------------------------------------------

run "defaults" {
  command = plan

  assert {
    condition     = aws_ecr_repository.this.name == "orders-dev-api"
    error_message = "The repository is named <application>-<environment>-<name>."
  }

  assert {
    condition     = aws_ecr_repository.this.encryption_configuration[0].encryption_type == "KMS" && aws_ecr_repository.this.encryption_configuration[0].kms_key == data.aws_kms_key.this.arn
    error_message = "The repository is encrypted with KMS and the key ARN resolved by the inline key check."
  }

  assert {
    condition     = aws_ecr_repository.this.image_tag_mutability == "IMMUTABLE" && length(aws_ecr_repository.this.image_tag_mutability_exclusion_filter) == 0
    error_message = "Tags are immutable by default, with no exclusion filter."
  }

  assert {
    condition     = aws_ecr_repository.this.image_scanning_configuration[0].scan_on_push == true
    error_message = "Scan on push is on."
  }

  assert {
    condition     = aws_ecr_repository.this.force_delete == false
    error_message = "force_delete defaults to false."
  }

  assert {
    condition     = length(aws_ecr_repository_policy.this) == 0
    error_message = "No principals, no repository policy."
  }

  assert {
    condition     = keys(aws_ecr_lifecycle_policy.this) == ["policy"] && aws_ecr_lifecycle_policy.this["policy"].repository == "orders-dev-api"
    error_message = "The lifecycle policy is created by default on the repository."
  }

  assert {
    condition = aws_ecr_lifecycle_policy.this["policy"].policy == jsonencode({
      rules = [{
        rulePriority = 1
        description  = "Expire untagged images 14 days after push."
        selection = {
          tagStatus   = "untagged"
          countType   = "sinceImagePushed"
          countUnit   = "days"
          countNumber = 14
        }
        action = { type = "expire" }
      }]
    })
    error_message = "The default lifecycle policy is the single expire_untagged rule (untagged, 14 days after push)."
  }
}

run "tags" {
  command = plan

  variables {
    tags = {
      Name        = "caller-name"
      Application = "caller-app"
      Environment = "caller-env"
      ManagedBy   = "caller"
      Team        = "platform"
    }
  }

  assert {
    condition = aws_ecr_repository.this.tags == tomap({
      Application = "orders"
      Environment = "dev"
      Name        = "orders-dev-api"
      ManagedBy   = "Terraform"
      Team        = "platform"
    })
    error_message = "Governance tags win over caller tags; other caller tags are kept."
  }
}

run "exclusions" {
  command = plan

  variables {
    repository = {
      image_tag_mutability            = "IMMUTABLE_WITH_EXCLUSION"
      image_tag_mutability_exclusions = ["latest", "dev-*"]
    }
  }

  assert {
    condition     = aws_ecr_repository.this.image_tag_mutability == "IMMUTABLE_WITH_EXCLUSION"
    error_message = "The exclusion mode is passed through."
  }

  assert {
    condition     = [for filter in aws_ecr_repository.this.image_tag_mutability_exclusion_filter : filter.filter] == ["latest", "dev-*"]
    error_message = "One exclusion filter block per entry, in input order."
  }

  assert {
    condition     = alltrue([for filter in aws_ecr_repository.this.image_tag_mutability_exclusion_filter : filter.filter_type == "WILDCARD"])
    error_message = "Every exclusion filter has filter_type WILDCARD."
  }
}

run "policy_pull_push" {
  command = apply

  variables {
    pull_principal_arns = [
      "arn:aws:iam::111122223333:role/orders-dev-worker",
      "arn:aws:iam::111122223333:root",
      "arn:aws:iam::111122223333:role/orders-dev-api-task",
    ]
    push_principal_arns = ["arn:aws:iam::111122223333:role/ci/orders-image-builder"]
  }

  assert {
    condition     = keys(aws_ecr_repository_policy.this) == ["policy"] && aws_ecr_repository_policy.this["policy"].repository == "orders-dev-api"
    error_message = "One repository policy on the repository."
  }

  assert {
    condition     = jsondecode(aws_ecr_repository_policy.this["policy"].policy).Version == "2012-10-17"
    error_message = "The policy sets Version 2012-10-17."
  }

  assert {
    condition     = [for statement in jsondecode(aws_ecr_repository_policy.this["policy"].policy).Statement : statement.Sid] == ["PullPrincipals", "PushPrincipals"]
    error_message = "The policy has the PullPrincipals and PushPrincipals statements, in that order."
  }

  assert {
    condition     = jsondecode(aws_ecr_repository_policy.this["policy"].policy).Statement[0].Action == ["ecr:BatchGetImage", "ecr:GetDownloadUrlForLayer"]
    error_message = "PullPrincipals grants exactly ecr:BatchGetImage and ecr:GetDownloadUrlForLayer."
  }

  assert {
    condition     = jsondecode(aws_ecr_repository_policy.this["policy"].policy).Statement[1].Action == ["ecr:BatchCheckLayerAvailability", "ecr:CompleteLayerUpload", "ecr:InitiateLayerUpload", "ecr:PutImage", "ecr:UploadLayerPart"]
    error_message = "PushPrincipals grants exactly the five push actions."
  }

  assert {
    condition     = jsondecode(aws_ecr_repository_policy.this["policy"].policy).Statement[0].Principal.AWS == ["arn:aws:iam::111122223333:role/orders-dev-api-task", "arn:aws:iam::111122223333:role/orders-dev-worker", "arn:aws:iam::111122223333:root"]
    error_message = "Pull principals are sorted."
  }

  assert {
    condition     = jsondecode(aws_ecr_repository_policy.this["policy"].policy).Statement[1].Principal.AWS == ["arn:aws:iam::111122223333:role/ci/orders-image-builder"]
    error_message = "Push principals are the push list."
  }

  assert {
    condition     = alltrue([for statement in jsondecode(aws_ecr_repository_policy.this["policy"].policy).Statement : statement.Effect == "Allow" && !contains(keys(statement), "Resource") && !contains(keys(statement), "Condition") && keys(statement.Principal) == ["AWS"]])
    error_message = "Every statement is an Allow with only AWS principals, no Resource and no Condition."
  }

  assert {
    condition     = length(setsubtract(flatten([for statement in jsondecode(aws_ecr_repository_policy.this["policy"].policy).Statement : statement.Principal.AWS]), concat(var.pull_principal_arns, var.push_principal_arns))) == 0 && !contains(flatten([for statement in jsondecode(aws_ecr_repository_policy.this["policy"].policy).Statement : statement.Principal.AWS]), "*")
    error_message = "Every principal comes from the inputs and none is *."
  }
}

run "policy_pull_only" {
  command = apply

  variables {
    pull_principal_arns = ["arn:aws:iam::111122223333:role/orders-dev-worker"]
  }

  assert {
    condition     = [for statement in jsondecode(aws_ecr_repository_policy.this["policy"].policy).Statement : statement.Sid] == ["PullPrincipals"]
    error_message = "Only a pull list gives the single PullPrincipals statement."
  }
}

run "policy_role_in_both" {
  command = apply

  variables {
    pull_principal_arns = ["arn:aws:iam::111122223333:role/orders-dev-builder"]
    push_principal_arns = ["arn:aws:iam::111122223333:role/orders-dev-builder"]
  }

  assert {
    condition     = [for statement in jsondecode(aws_ecr_repository_policy.this["policy"].policy).Statement : statement.Principal.AWS] == [["arn:aws:iam::111122223333:role/orders-dev-builder"], ["arn:aws:iam::111122223333:role/orders-dev-builder"]]
    error_message = "A role in both lists appears in both statements."
  }
}

run "policy_absent" {
  command = plan

  variables {
    pull_principal_arns = []
    push_principal_arns = []
  }

  assert {
    condition     = length(aws_ecr_repository_policy.this) == 0
    error_message = "Both lists empty create no repository policy."
  }
}

run "lifecycle_order" {
  command = plan

  # Keys in alphabetical order run against priority, so the map order is the reverse of the
  # priority order.
  variables {
    lifecycle_policy = {
      rules = {
        a_delete_archived = {
          priority     = 4
          description  = "Delete images archived for more than 365 days."
          tag_status   = "any"
          count_type   = "sinceImageTransitioned"
          count_number = 365
        }
        c_archive_stale = {
          priority     = 3
          tag_status   = "any"
          count_type   = "sinceImagePulled"
          count_number = 180
          action       = "archive"
        }
        m_keep_releases = {
          priority     = 2
          tag_status   = "tagged"
          tag_prefixes = ["release"]
          count_type   = "imageCountMoreThan"
          count_number = 30
        }
        z_untagged = {
          priority     = 1
          description  = "Expire untagged images after 7 days."
          tag_status   = "untagged"
          count_type   = "sinceImagePushed"
          count_number = 7
        }
      }
    }
  }

  assert {
    condition     = [for rule in jsondecode(aws_ecr_lifecycle_policy.this["policy"].policy).rules : rule.rulePriority] == [1, 2, 3, 4]
    error_message = "Rules are emitted in ascending priority order."
  }

  assert {
    condition = aws_ecr_lifecycle_policy.this["policy"].policy == jsonencode({
      rules = [
        {
          rulePriority = 1
          description  = "Expire untagged images after 7 days."
          selection    = { tagStatus = "untagged", countType = "sinceImagePushed", countUnit = "days", countNumber = 7 }
          action       = { type = "expire" }
        },
        {
          rulePriority = 2
          selection    = { tagStatus = "tagged", tagPrefixList = ["release"], countType = "imageCountMoreThan", countNumber = 30 }
          action       = { type = "expire" }
        },
        {
          rulePriority = 3
          selection    = { tagStatus = "any", countType = "sinceImagePulled", countUnit = "days", countNumber = 180 }
          action       = { type = "transition", targetStorageClass = "archive" }
        },
        {
          rulePriority = 4
          description  = "Delete images archived for more than 365 days."
          selection    = { tagStatus = "any", storageClass = "archive", countType = "sinceImageTransitioned", countUnit = "days", countNumber = 365 }
          action       = { type = "expire" }
        },
      ]
    })
    error_message = "countUnit only on since* rules, storageClass archive only on sinceImageTransitioned, transition action for archive, description omitted when null."
  }

  assert {
    condition     = !strcontains(aws_ecr_lifecycle_policy.this["policy"].policy, "null")
    error_message = "The lifecycle policy JSON holds no null."
  }
}

run "lifecycle_off" {
  command = plan

  variables {
    lifecycle_policy = { create = false }
  }

  assert {
    condition     = length(aws_ecr_lifecycle_policy.this) == 0
    error_message = "create = false creates no lifecycle policy."
  }
}

run "outputs" {
  command = apply

  assert {
    condition     = output.kms_key_arn != null && output.kms_key_arn == "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
    error_message = "kms_key_arn is the key read back by the inline key check, never null."
  }

  assert {
    condition     = output.id == "orders-dev-api" && output.name == "orders-dev-api"
    error_message = "id and name are the repository name."
  }

  assert {
    condition     = output.arn == "arn:aws:ecr:us-east-1:111122223333:repository/orders-dev-api" && output.repository_url == "111122223333.dkr.ecr.us-east-1.amazonaws.com/orders-dev-api"
    error_message = "arn and repository_url come from the repository."
  }

  assert {
    condition = jsondecode(output.pull_policy_json) == {
      Version = "2012-10-17"
      Statement = [
        { Sid = "GetAuthorizationToken", Effect = "Allow", Action = "ecr:GetAuthorizationToken", Resource = "*" },
        { Sid = "PullImages", Effect = "Allow", Action = ["ecr:BatchGetImage", "ecr:GetDownloadUrlForLayer"], Resource = "arn:aws:ecr:us-east-1:111122223333:repository/orders-dev-api" },
      ]
    }
    error_message = "pull_policy_json has GetAuthorizationToken on * and the two pull actions on the repository ARN."
  }

  assert {
    condition = jsondecode(output.push_policy_json) == {
      Version = "2012-10-17"
      Statement = [
        { Sid = "GetAuthorizationToken", Effect = "Allow", Action = "ecr:GetAuthorizationToken", Resource = "*" },
        { Sid = "PushImages", Effect = "Allow", Action = ["ecr:BatchCheckLayerAvailability", "ecr:CompleteLayerUpload", "ecr:InitiateLayerUpload", "ecr:PutImage", "ecr:UploadLayerPart"], Resource = "arn:aws:ecr:us-east-1:111122223333:repository/orders-dev-api" },
      ]
    }
    error_message = "push_policy_json has GetAuthorizationToken on * and the five push actions on the repository ARN."
  }
}

# ---------------------------------------------------------------------------------------------
# Boundary passes
# ---------------------------------------------------------------------------------------------

run "boundary_tags_46" {
  command = plan

  variables {
    tags = { for index in range(42) : "key${index}" => "value" }
  }

  assert {
    condition     = length(aws_ecr_repository.this.tags) == 46
    error_message = "42 caller tags pass and, with the 4 governance tags, fill the 46-tag cap."
  }
}

run "boundary_tags_governance_keys_counted_once" {
  command = plan

  variables {
    tags = merge({ for index in range(42) : "key${index}" => "value" }, { Name = "x", Application = "x", Environment = "x", ManagedBy = "x" })
  }

  assert {
    condition     = length(aws_ecr_repository.this.tags) == 46
    error_message = "Caller keys that repeat a governance key are counted once."
  }
}

run "boundary_tag_key_value_length" {
  command = plan

  variables {
    tags = { (join("", [for index in range(128) : "k"])) = join("", [for index in range(256) : "v"]) }
  }

  assert {
    condition     = length(aws_ecr_repository.this.tags) == 5
    error_message = "A 128-character key with a 256-character value passes."
  }
}

run "boundary_name_256" {
  command = plan

  # "orders-dev-" is 11 characters, so a 245-character name renders 256 characters.
  variables {
    name = join("", [for index in range(245) : "a"])
  }

  assert {
    condition     = length(aws_ecr_repository.this.name) == 256
    error_message = "A 256-character repository name passes."
  }
}

run "boundary_rules_50" {
  command = plan

  variables {
    lifecycle_policy = {
      rules = { for index in range(50) : "rule_${index}" => {
        priority     = index + 1
        tag_status   = "tagged"
        tag_prefixes = ["p${index}"]
        count_type   = "imageCountMoreThan"
        count_number = 10
      } }
    }
  }

  assert {
    condition     = [for rule in jsondecode(aws_ecr_lifecycle_policy.this["policy"].policy).rules : rule.rulePriority] == [for index in range(50) : index + 1]
    error_message = "50 rules pass and are emitted in priority order (not in key order)."
  }
}

run "boundary_transitioned_90" {
  command = plan

  variables {
    lifecycle_policy = {
      rules = {
        delete_archived = {
          priority     = 1
          tag_status   = "any"
          count_type   = "sinceImageTransitioned"
          count_number = 90
        }
      }
    }
  }

  assert {
    condition     = jsondecode(aws_ecr_lifecycle_policy.this["policy"].policy).rules[0].selection.countNumber == 90
    error_message = "A sinceImageTransitioned rule with 90 days passes."
  }
}

run "boundary_any_last" {
  command = plan

  variables {
    lifecycle_policy = {
      rules = {
        untagged = {
          priority     = 1
          tag_status   = "untagged"
          count_type   = "sinceImagePushed"
          count_number = 7
        }
        keep_last = {
          priority     = 2
          tag_status   = "any"
          count_type   = "imageCountMoreThan"
          count_number = 100
        }
      }
    }
  }

  assert {
    condition     = [for rule in jsondecode(aws_ecr_lifecycle_policy.this["policy"].policy).rules : rule.selection.tagStatus] == ["untagged", "any"]
    error_message = "An any rule with the highest priority number passes."
  }
}

# ---------------------------------------------------------------------------------------------
# Negative runs: identity and tags (V1 to V4, V16)
# ---------------------------------------------------------------------------------------------

run "env_qa" {
  command = plan

  variables {
    environment = "qa"
  }

  expect_failures = [var.environment]
}

run "name_upper" {
  command = plan

  variables {
    name = "API"
  }

  expect_failures = [var.name]
}

run "application_slash" {
  command = plan

  variables {
    application = "a/b"
  }

  expect_failures = [var.application]
}

run "name_too_long" {
  command = plan

  variables {
    name = join("", [for index in range(246) : "a"])
  }

  expect_failures = [var.name]
}

run "name_double_separator" {
  command = plan

  variables {
    name = "a___b"
  }

  expect_failures = [var.name]
}

# 43 distinct caller keys plus the 4 governance tags are 47 keys. Every key and value is valid,
# so only the cap fails.
run "tags_47" {
  command = plan

  variables {
    tags = { for index in range(43) : "key${index}" => "value" }
  }

  expect_failures = [var.tags]
}

run "tags_aws_prefix" {
  command = plan

  variables {
    tags = { "aws:reserved" = "x" }
  }

  expect_failures = [var.tags]
}

run "tags_key_too_long" {
  command = plan

  variables {
    tags = { (join("", [for index in range(129) : "k"])) = "x" }
  }

  expect_failures = [var.tags]
}

run "tags_value_too_long" {
  command = plan

  variables {
    tags = { team = join("", [for index in range(257) : "v"]) }
  }

  expect_failures = [var.tags]
}

# ---------------------------------------------------------------------------------------------
# Negative runs: KMS key (V5, V15)
# ---------------------------------------------------------------------------------------------

# kms_key_arn = null is rejected by nullable = false before any validation runs ("required
# variable may not be set to null"). Terraform reports that as a hard error, not a checkable
# failure, so expect_failures cannot catch it and a null run would abort this file. The empty
# string is the checkable form of a missing key.
run "key_empty" {
  command = plan

  variables {
    kms_key_arn = ""
  }

  expect_failures = [var.kms_key_arn]
}

run "key_alias" {
  command = plan

  variables {
    kms_key_arn = "alias/ecr"
  }

  expect_failures = [var.kms_key_arn]
}

run "key_disabled" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      key_state      = "Disabled"
      enabled        = false
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "key_aws_managed" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "AWS"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "key_rsa" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "RSA_2048"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "key_sign_verify" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "SIGN_VERIFY"
      aws_account_id = "111122223333"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

# The caller is moved to another account rather than the key, so no second account ID appears.
run "key_other_account" {
  command = plan

  override_data {
    target = data.aws_caller_identity.current
    values = {
      account_id = "other-account"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "key_other_region" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

# ---------------------------------------------------------------------------------------------
# Negative runs: repository (V6 to V8)
# ---------------------------------------------------------------------------------------------

run "mutability_mutable" {
  command = plan

  variables {
    repository = { image_tag_mutability = "MUTABLE" }
  }

  expect_failures = [var.repository]
}

run "mutability_mutable_with_exclusion" {
  command = plan

  variables {
    repository = {
      image_tag_mutability            = "MUTABLE_WITH_EXCLUSION"
      image_tag_mutability_exclusions = ["release-*"]
    }
  }

  expect_failures = [var.repository]
}

run "exclusion_missing" {
  command = plan

  variables {
    repository = { image_tag_mutability = "IMMUTABLE_WITH_EXCLUSION" }
  }

  expect_failures = [var.repository]
}

run "exclusion_with_immutable" {
  command = plan

  variables {
    repository = {
      image_tag_mutability            = "IMMUTABLE"
      image_tag_mutability_exclusions = ["latest"]
    }
  }

  expect_failures = [var.repository]
}

run "exclusion_six" {
  command = plan

  variables {
    repository = {
      image_tag_mutability            = "IMMUTABLE_WITH_EXCLUSION"
      image_tag_mutability_exclusions = ["a", "b", "c", "d", "e", "f"]
    }
  }

  expect_failures = [var.repository]
}

run "exclusion_three_wildcards" {
  command = plan

  variables {
    repository = {
      image_tag_mutability            = "IMMUTABLE_WITH_EXCLUSION"
      image_tag_mutability_exclusions = ["*dev*test*"]
    }
  }

  expect_failures = [var.repository]
}

run "exclusion_bad_chars" {
  command = plan

  variables {
    repository = {
      image_tag_mutability            = "IMMUTABLE_WITH_EXCLUSION"
      image_tag_mutability_exclusions = ["dev/latest"]
    }
  }

  expect_failures = [var.repository]
}

run "exclusion_duplicate" {
  command = plan

  variables {
    repository = {
      image_tag_mutability            = "IMMUTABLE_WITH_EXCLUSION"
      image_tag_mutability_exclusions = ["latest", "latest"]
    }
  }

  expect_failures = [var.repository]
}

# ---------------------------------------------------------------------------------------------
# Negative runs: principals (V9, V10). Each bad value is set in both lists; both must fail.
# ---------------------------------------------------------------------------------------------

run "principal_star" {
  command = plan

  variables {
    pull_principal_arns = ["*"]
    push_principal_arns = ["*"]
  }

  expect_failures = [var.pull_principal_arns, var.push_principal_arns]
}

run "principal_user" {
  command = plan

  variables {
    pull_principal_arns = ["arn:aws:iam::111122223333:user/alice"]
    push_principal_arns = ["arn:aws:iam::111122223333:user/alice"]
  }

  expect_failures = [var.pull_principal_arns, var.push_principal_arns]
}

run "principal_service" {
  command = plan

  variables {
    pull_principal_arns = ["ecs-tasks.amazonaws.com"]
    push_principal_arns = ["codebuild.amazonaws.com"]
  }

  expect_failures = [var.pull_principal_arns, var.push_principal_arns]
}

run "principal_session" {
  command = plan

  variables {
    pull_principal_arns = ["arn:aws:sts::111122223333:assumed-role/orders-dev-worker/session"]
    push_principal_arns = ["arn:aws:sts::111122223333:assumed-role/ci/build-42"]
  }

  expect_failures = [var.pull_principal_arns, var.push_principal_arns]
}

run "principal_duplicate" {
  command = plan

  variables {
    pull_principal_arns = ["arn:aws:iam::111122223333:role/orders-dev-worker", "arn:aws:iam::111122223333:role/orders-dev-worker"]
    push_principal_arns = ["arn:aws:iam::111122223333:root", "arn:aws:iam::111122223333:root"]
  }

  expect_failures = [var.pull_principal_arns, var.push_principal_arns]
}

run "policy_too_large" {
  command = plan

  variables {
    pull_principal_arns = [for index in range(200) : format("arn:aws:iam::111122223333:role/orders-image-puller-%03d", index)]
  }

  expect_failures = [aws_ecr_repository_policy.this]
}

# ---------------------------------------------------------------------------------------------
# Negative runs: lifecycle rules (V11 to V14)
# ---------------------------------------------------------------------------------------------

run "rule_bad_key" {
  command = plan

  variables {
    lifecycle_policy = {
      rules = {
        "Expire-Untagged" = { priority = 1, tag_status = "untagged", count_type = "sinceImagePushed", count_number = 14 }
      }
    }
  }

  expect_failures = [var.lifecycle_policy]
}

run "rule_51" {
  command = plan

  variables {
    lifecycle_policy = {
      rules = { for index in range(51) : "rule_${index}" => {
        priority     = index + 1
        tag_status   = "tagged"
        tag_prefixes = ["p${index}"]
        count_type   = "imageCountMoreThan"
        count_number = 10
      } }
    }
  }

  expect_failures = [var.lifecycle_policy]
}

run "rule_duplicate_priority" {
  command = plan

  variables {
    lifecycle_policy = {
      rules = {
        untagged = { priority = 1, tag_status = "untagged", count_type = "sinceImagePushed", count_number = 14 }
        releases = { priority = 1, tag_status = "tagged", tag_prefixes = ["release"], count_type = "imageCountMoreThan", count_number = 30 }
      }
    }
  }

  expect_failures = [var.lifecycle_policy]
}

run "rule_priority_zero" {
  command = plan

  variables {
    lifecycle_policy = {
      rules = {
        untagged = { priority = 0, tag_status = "untagged", count_type = "sinceImagePushed", count_number = 14 }
      }
    }
  }

  expect_failures = [var.lifecycle_policy]
}

run "rule_bad_tag_status" {
  command = plan

  variables {
    lifecycle_policy = {
      rules = {
        everything = { priority = 1, tag_status = "all", count_type = "sinceImagePushed", count_number = 14 }
      }
    }
  }

  expect_failures = [var.lifecycle_policy]
}

run "rule_tagged_no_list" {
  command = plan

  variables {
    lifecycle_policy = {
      rules = {
        releases = { priority = 1, tag_status = "tagged", count_type = "imageCountMoreThan", count_number = 30 }
      }
    }
  }

  expect_failures = [var.lifecycle_policy]
}

run "rule_tagged_both_lists" {
  command = plan

  variables {
    lifecycle_policy = {
      rules = {
        releases = { priority = 1, tag_status = "tagged", tag_prefixes = ["release"], tag_patterns = ["v*"], count_type = "imageCountMoreThan", count_number = 30 }
      }
    }
  }

  expect_failures = [var.lifecycle_policy]
}

run "rule_untagged_with_list" {
  command = plan

  variables {
    lifecycle_policy = {
      rules = {
        untagged = { priority = 1, tag_status = "untagged", tag_prefixes = ["release"], count_type = "sinceImagePushed", count_number = 14 }
      }
    }
  }

  expect_failures = [var.lifecycle_policy]
}

run "rule_five_wildcards" {
  command = plan

  variables {
    lifecycle_policy = {
      rules = {
        releases = { priority = 1, tag_status = "tagged", tag_patterns = ["*a*b*c*d*"], count_type = "imageCountMoreThan", count_number = 30 }
      }
    }
  }

  expect_failures = [var.lifecycle_policy]
}

run "rule_bad_count_type" {
  command = plan

  variables {
    lifecycle_policy = {
      rules = {
        untagged = { priority = 1, tag_status = "untagged", count_type = "sinceImageCreated", count_number = 14 }
      }
    }
  }

  expect_failures = [var.lifecycle_policy]
}

run "rule_count_zero" {
  command = plan

  variables {
    lifecycle_policy = {
      rules = {
        untagged = { priority = 1, tag_status = "untagged", count_type = "sinceImagePushed", count_number = 0 }
      }
    }
  }

  expect_failures = [var.lifecycle_policy]
}

run "rule_bad_action" {
  command = plan

  variables {
    lifecycle_policy = {
      rules = {
        untagged = { priority = 1, tag_status = "untagged", count_type = "sinceImagePushed", count_number = 14, action = "delete" }
      }
    }
  }

  expect_failures = [var.lifecycle_policy]
}

run "rule_transitioned_archive_action" {
  command = plan

  variables {
    lifecycle_policy = {
      rules = {
        archived = { priority = 1, tag_status = "any", count_type = "sinceImageTransitioned", count_number = 365, action = "archive" }
      }
    }
  }

  expect_failures = [var.lifecycle_policy]
}

run "rule_transitioned_89" {
  command = plan

  variables {
    lifecycle_policy = {
      rules = {
        archived = { priority = 1, tag_status = "any", count_type = "sinceImageTransitioned", count_number = 89 }
      }
    }
  }

  expect_failures = [var.lifecycle_policy]
}

run "rule_two_untagged" {
  command = plan

  variables {
    lifecycle_policy = {
      rules = {
        untagged_new = { priority = 1, tag_status = "untagged", count_type = "sinceImagePushed", count_number = 7 }
        untagged_old = { priority = 2, tag_status = "untagged", count_type = "imageCountMoreThan", count_number = 50 }
      }
    }
  }

  expect_failures = [var.lifecycle_policy]
}

run "rule_any_not_last" {
  command = plan

  variables {
    lifecycle_policy = {
      rules = {
        everything = { priority = 1, tag_status = "any", count_type = "imageCountMoreThan", count_number = 100 }
        untagged   = { priority = 2, tag_status = "untagged", count_type = "sinceImagePushed", count_number = 7 }
      }
    }
  }

  expect_failures = [var.lifecycle_policy]
}

run "rule_repeated_prefix" {
  command = plan

  variables {
    lifecycle_policy = {
      rules = {
        releases_recent = { priority = 1, tag_status = "tagged", tag_prefixes = ["release"], count_type = "sinceImagePushed", count_number = 30 }
        releases_count  = { priority = 2, tag_status = "tagged", tag_prefixes = ["release"], count_type = "imageCountMoreThan", count_number = 50 }
      }
    }
  }

  expect_failures = [var.lifecycle_policy]
}

run "lifecycle_create_false_with_rules" {
  command = plan

  variables {
    lifecycle_policy = {
      create = false
      rules = {
        untagged = { priority = 1, tag_status = "untagged", count_type = "sinceImagePushed", count_number = 14 }
      }
    }
  }

  expect_failures = [var.lifecycle_policy]
}

run "lifecycle_empty_rules" {
  command = plan

  variables {
    lifecycle_policy = { rules = {} }
  }

  expect_failures = [var.lifecycle_policy]
}

run "lifecycle_too_large" {
  command = plan

  # Ten valid rules with 3,200-character descriptions render more than 30,720 characters.
  variables {
    lifecycle_policy = {
      rules = { for index in range(10) : "rule_${index}" => {
        priority     = index + 1
        description  = join("", [for chunk in range(320) : "0123456789"])
        tag_status   = "tagged"
        tag_prefixes = ["p${index}"]
        count_type   = "imageCountMoreThan"
        count_number = 10
      } }
    }
  }

  expect_failures = [aws_ecr_lifecycle_policy.this]
}
