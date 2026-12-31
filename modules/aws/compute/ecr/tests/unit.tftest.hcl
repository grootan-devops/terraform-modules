variables {
  application = "shop"
  environment = "dev"
  name        = "images"
}

mock_provider "aws" {
  mock_data "aws_partition" {
    defaults = { partition = "aws" }
  }

  mock_data "aws_kms_key" {
    defaults = {
      arn         = "arn:aws:kms:eu-west-1:111122223333:key/11111111-1111-4111-8111-111111111111"
      key_state   = "Enabled"
      enabled     = true
      key_manager = "CUSTOMER"
      key_spec    = "SYMMETRIC_DEFAULT"
      key_usage   = "ENCRYPT_DECRYPT"
    }
  }

  mock_resource "aws_ecr_repository" {
    defaults = {
      arn            = "arn:aws:ecr:eu-west-1:111122223333:repository/mocked"
      repository_url = "111122223333.dkr.ecr.eu-west-1.amazonaws.com/mocked"
    }
  }

  mock_resource "aws_cloudwatch_event_rule" {
    defaults = { arn = "arn:aws:events:eu-west-1:111122223333:rule/mocked" }
  }
}

run "defaults" {
  command   = apply
  state_key = "all"

  assert {
    condition     = length(aws_ecr_repository.this) + length(aws_ecr_lifecycle_policy.this) + length(aws_ecr_repository_policy.this) + length(aws_ecrpublic_repository.this) + length(aws_ecr_pull_through_cache_rule.this) + length(aws_cloudwatch_event_rule.alert) + length(output.arns) == 0
    error_message = "Nothing may be created by default."
  }
}

run "one_repository" {
  command   = apply
  state_key = "all"

  variables {
    kms_key_arn  = "arn:aws:kms:eu-west-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    repositories = { api = {} }
  }

  assert {
    condition     = aws_ecr_repository.this["api"].name == "shop-dev-images/api" && aws_ecr_repository.this["api"].image_tag_mutability == "IMMUTABLE" && !aws_ecr_repository.this["api"].force_delete && aws_ecr_repository.this["api"].encryption_configuration[0].encryption_type == "KMS" && aws_ecr_repository.this["api"].encryption_configuration[0].kms_key == "arn:aws:kms:eu-west-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    error_message = "A repository must have fixed tags, your key, and stay while it has images."
  }

  assert {
    condition     = length(aws_ecr_repository_policy.this) == 0 && jsondecode(aws_ecr_lifecycle_policy.this["api"].policy).rules[0].selection.countNumber == 14 && length(jsondecode(aws_ecr_lifecycle_policy.this["api"].policy).rules) == 1
    error_message = "Nobody else may use it, and only images without a tag are deleted, after 14 days."
  }

  assert {
    condition     = aws_ecr_repository.this["api"].tags["Name"] == "shop-dev-images/api" && aws_ecr_repository.this["api"].tags["ManagedBy"] == "Terraform" && output.repository_urls["api"] == "111122223333.dkr.ecr.eu-west-1.amazonaws.com/mocked" && output.ids["api"] == "shop-dev-images/api"
    error_message = "Tags and outputs must be set."
  }

  assert {
    condition     = jsondecode(output.pull_policy_json["api"]).Statement[1].Resource == output.arns["api"] && !contains(jsondecode(output.pull_policy_json["api"]).Statement[1].Action, "ecr:PutImage") && contains(jsondecode(output.push_policy_json["api"]).Statement[1].Action, "ecr:PutImage")
    error_message = "The policies must name one repository and only the rights that are needed."
  }
}

run "defaults_and_overrides" {
  command = apply

  variables {
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    defaults = {
      keep_last       = 30
      pull_from       = ["444455556666"]
      changeable_tags = ["latest"]
    }

    repositories = {
      api = {}
      "team/worker" = {
        immutable_tags             = false
        keep_last                  = 5
        pull_from                  = []
        pull_from_organization_ids = ["o-klmnopqrst", "o-abcdefghij"]
        archive_unused_after_days  = 60
        delete_archived_after_days = 90
        force_delete               = true
        tags                       = { Team = "jobs", Name = "ignored" }
      }
      nginx = {
        repository_name              = "docker-hub/library/nginx"
        kms_key_arn                  = "arn:aws:kms:eu-west-1:111122223333:key/22222222-2222-4222-8222-222222222222"
        changeable_tags              = []
        push_from                    = ["arn:aws:iam::111122223333:role/pipeline"]
        pull_from_lambda_in_accounts = ["444455556666"]
        lifecycle_policy_json        = jsonencode({ rules = [] })
      }
    }
  }

  assert {
    condition     = aws_ecr_repository.this["api"].image_tag_mutability == "IMMUTABLE_WITH_EXCLUSION" && aws_ecr_repository.this["team/worker"].image_tag_mutability == "MUTABLE" && aws_ecr_repository.this["nginx"].image_tag_mutability == "IMMUTABLE" && length(aws_ecr_repository.this["team/worker"].image_tag_mutability_exclusion_filter) == 0
    error_message = "Each repository takes the defaults or its own value."
  }

  assert {
    condition     = aws_ecr_repository.this["nginx"].name == "docker-hub/library/nginx" && endswith(aws_ecr_repository.this["nginx"].encryption_configuration[0].kms_key, "222222222222") && aws_ecr_repository.this["team/worker"].force_delete && aws_ecr_repository.this["team/worker"].tags["Team"] == "jobs" && aws_ecr_repository.this["team/worker"].tags["Name"] == "shop-dev-images/team/worker"
    error_message = "Own name, key and tags must work."
  }

  assert {
    condition     = [for rule in jsondecode(aws_ecr_lifecycle_policy.this["api"].policy).rules : rule.selection.countNumber] == [14, 30] && [for rule in jsondecode(aws_ecr_lifecycle_policy.this["team/worker"].policy).rules : rule.selection.countNumber] == [14, 5, 60, 90] && jsondecode(aws_ecr_lifecycle_policy.this["team/worker"].policy).rules[2].action.type == "transition" && jsondecode(aws_ecr_lifecycle_policy.this["team/worker"].policy).rules[3].selection.storageClass == "archive" && aws_ecr_lifecycle_policy.this["nginx"].policy == jsonencode({ rules = [] })
    error_message = "The rules for old images must follow the numbers, in order."
  }

  assert {
    condition     = jsondecode(aws_ecr_repository_policy.this["api"].policy).Statement[0].Principal.AWS == ["arn:aws:iam::444455556666:root"] && [for statement in jsondecode(aws_ecr_repository_policy.this["nginx"].policy).Statement : statement.Sid] == ["Pull", "Push", "PullByLambda"] && [for statement in jsondecode(aws_ecr_repository_policy.this["team/worker"].policy).Statement : statement.Sid] == ["PullFromOrganizations"]
    error_message = "Access must follow defaults and overrides, and an empty list removes a default."
  }

  assert {
    condition     = jsondecode(aws_ecr_repository_policy.this["team/worker"].policy).Statement[0].Condition.StringEquals["aws:PrincipalOrgID"] == ["o-abcdefghij", "o-klmnopqrst"] && jsondecode(aws_ecr_repository_policy.this["nginx"].policy).Statement[2].Condition.ArnLike["aws:SourceArn"] == ["arn:aws:lambda:*:444455556666:function:*"]
    error_message = "Organization and Lambda must be limited by a condition."
  }
}

run "nothing_left" {
  command   = apply
  state_key = "all"

  assert {
    condition     = length(aws_ecr_repository.this) == 0
    error_message = "A repository goes when its entry goes."
  }
}

run "aws_key_and_no_cleanup" {
  command = apply

  variables {
    encryption   = "aws_key"
    defaults     = { delete_untagged_after_days = null }
    repositories = { api = {} }
  }

  assert {
    condition     = aws_ecr_repository.this["api"].encryption_configuration[0].encryption_type == "AES256" && length(data.aws_kms_key.this) == 0 && length(aws_ecr_lifecycle_policy.this) == 1
    error_message = "aws_key needs no key. A null in defaults is the default of 14 days."
  }
}

run "public" {
  command = apply

  variables {
    public_defaults = { architectures = ["x86-64"], operating_systems = ["Linux"], description = "Tools of the shop" }
    public_repositories = {
      cli = {}
      sdk = { repository_name = "shop/sdk", description = "SDK", architectures = ["ARM 64"], push_from = ["111122223333"], about = "# SDK", usage = "docker pull", force_delete = true }
    }
  }

  assert {
    condition     = aws_ecrpublic_repository.this["cli"].region == "us-east-1" && aws_ecrpublic_repository.this["cli"].repository_name == "shop-images-cli" && aws_ecrpublic_repository.this["cli"].catalog_data[0].description == "Tools of the shop" && length(aws_ecr_repository.this) == 0
    error_message = "A public repository is in us-east-1 and takes the public defaults."
  }

  assert {
    condition     = aws_ecrpublic_repository.this["sdk"].repository_name == "shop/sdk" && aws_ecrpublic_repository.this["sdk"].catalog_data[0].architectures == toset(["ARM 64"]) && aws_ecrpublic_repository.this["sdk"].force_destroy && keys(aws_ecrpublic_repository_policy.this) == ["sdk"] && contains(jsondecode(aws_ecrpublic_repository_policy.this["sdk"].policy).Statement[0].Action, "ecr-public:PutImage")
    error_message = "Overrides and push rights must work."
  }
}

run "cache_and_alerts" {
  command = apply

  variables {
    kms_key_arn  = "arn:aws:kms:eu-west-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    repositories = { api = {} }
    pull_through_cache = {
      docker-hub = { upstream = "docker-hub", secret_arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:ecr-pullthroughcache/hub-AbCdEf" }
      kubernetes = { upstream = "kubernetes" }
      azure      = { upstream = "shop-a1b2c3.azurecr.io", secret_arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:ecr-pullthroughcache/azure-AbCdEf" }
      central    = { upstream = "444455556666.dkr.ecr.eu-west-1.amazonaws.com", role_arn = "arn:aws:iam::111122223333:role/cache", upstream_prefix = "base" }
    }
    alerts = {
      findings = { sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:alerts" }
      all      = { sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:alerts", events = ["image_pushed", "image_deleted", "scan_finished", "critical_findings"], enabled = false }
    }
  }

  assert {
    condition     = aws_ecr_pull_through_cache_rule.this["docker-hub"].upstream_registry_url == "registry-1.docker.io" && aws_ecr_pull_through_cache_rule.this["docker-hub"].credential_arn == "arn:aws:secretsmanager:eu-west-1:111122223333:secret:ecr-pullthroughcache/hub-AbCdEf" && aws_ecr_pull_through_cache_rule.this["kubernetes"].upstream_registry_url == "registry.k8s.io" && aws_ecr_pull_through_cache_rule.this["central"].upstream_repository_prefix == "base"
    error_message = "Short names and addresses must both work."
  }

  assert {
    condition     = !can(jsondecode(aws_cloudwatch_event_rule.alert["findings"].event_pattern)["$or"]) && jsondecode(aws_cloudwatch_event_rule.alert["findings"].event_pattern).detail["repository-name"] == ["shop-dev-images/api"] && aws_cloudwatch_event_rule.alert["all"].state == "DISABLED" && length(jsondecode(aws_cloudwatch_event_rule.alert["all"].event_pattern)["$or"]) == 4
    error_message = "Alerts must cover only the repositories of this call."
  }
}

run "application_fails" {
  command = plan

  variables {
    application = "A"
  }

  expect_failures = [var.application]
}

run "environment_fails" {
  command = plan

  variables {
    environment = "production"
  }

  expect_failures = [var.environment]
}

run "name_characters_fails" {
  command = plan

  variables {
    name = "A"
  }

  expect_failures = [var.name]
}

run "name_length_fails" {
  command = plan

  variables {
    name = join("", [for index in range(200) : "a"])
  }

  expect_failures = [var.name]
}

run "tags_count_fails" {
  command = plan

  variables {
    tags = { for index in range(47) : "k${index}" => "v" }
  }

  expect_failures = [var.tags]
}

run "tags_aws_fails" {
  command = plan

  variables {
    tags = { "aws:x" = "v" }
  }

  expect_failures = [var.tags]
}

run "defaults_changeable_tags_fails" {
  command = plan

  variables {
    defaults = { changeable_tags = ["a b"] }
  }

  expect_failures = [var.defaults]
}

run "defaults_days_fails" {
  command = plan

  variables {
    defaults = { keep_last = 0 }
  }

  expect_failures = [var.defaults]
}

run "defaults_archive_days_fails" {
  command = plan

  variables {
    defaults = { delete_archived_after_days = 30 }
  }

  expect_failures = [var.defaults]
}

run "defaults_lifecycle_fails" {
  command = plan

  variables {
    defaults = { lifecycle_policy_json = "x" }
  }

  expect_failures = [var.defaults]
}

run "defaults_principal_fails" {
  command = plan

  variables {
    defaults = { pull_from = ["*"] }
  }

  expect_failures = [var.defaults]
}

run "defaults_organization_fails" {
  command = plan

  variables {
    defaults = { pull_from_organization_ids = ["x"] }
  }

  expect_failures = [var.defaults]
}

run "defaults_lambda_fails" {
  command = plan

  variables {
    defaults = { pull_from_lambda_in_accounts = ["x"] }
  }

  expect_failures = [var.defaults]
}

run "repository_name_fails" {
  command = plan

  variables {
    kms_key_arn  = "arn:aws:kms:eu-west-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    repositories = { API = {} }
  }

  expect_failures = [var.repositories]
}

run "repository_twice_fails" {
  command = plan

  variables {
    kms_key_arn  = "arn:aws:kms:eu-west-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    repositories = { a = { repository_name = "x1" }, b = { repository_name = "x1" } }
  }

  expect_failures = [var.repositories]
}

run "repository_key_fails" {
  command = plan

  variables {
    kms_key_arn  = "arn:aws:kms:eu-west-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    repositories = { api = { kms_key_arn = "x" } }
  }

  expect_failures = [var.repositories]
}

run "repository_changeable_tags_fails" {
  command = plan

  variables {
    kms_key_arn  = "arn:aws:kms:eu-west-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    repositories = { api = { changeable_tags = ["1", "2", "3", "4", "5", "6"] } }
  }

  expect_failures = [var.repositories]
}

run "repository_days_fails" {
  command = plan

  variables {
    kms_key_arn  = "arn:aws:kms:eu-west-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    repositories = { api = { delete_untagged_after_days = 1.5 } }
  }

  expect_failures = [var.repositories]
}

run "repository_archive_days_fails" {
  command = plan

  variables {
    kms_key_arn  = "arn:aws:kms:eu-west-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    repositories = { api = { delete_archived_after_days = 1 } }
  }

  expect_failures = [var.repositories]
}

run "repository_lifecycle_fails" {
  command = plan

  variables {
    kms_key_arn  = "arn:aws:kms:eu-west-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    repositories = { api = { lifecycle_policy_json = "{}" } }
  }

  expect_failures = [var.repositories]
}

run "repository_principal_fails" {
  command = plan

  variables {
    kms_key_arn  = "arn:aws:kms:eu-west-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    repositories = { api = { push_from = ["x"] } }
  }

  expect_failures = [var.repositories]
}

run "repository_organization_fails" {
  command = plan

  variables {
    kms_key_arn  = "arn:aws:kms:eu-west-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    repositories = { api = { pull_from_organization_ids = ["x"] } }
  }

  expect_failures = [var.repositories]
}

run "repository_lambda_fails" {
  command = plan

  variables {
    kms_key_arn  = "arn:aws:kms:eu-west-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    repositories = { api = { pull_from_lambda_in_accounts = ["x"] } }
  }

  expect_failures = [var.repositories]
}

run "public_defaults_architecture_fails" {
  command = plan

  variables {
    public_defaults = { architectures = ["RISC"] }
  }

  expect_failures = [var.public_defaults]
}

run "public_defaults_text_fails" {
  command = plan

  variables {
    public_defaults = { description = join("", [for index in range(300) : "abcd"]) }
  }

  expect_failures = [var.public_defaults]
}

run "public_defaults_principal_fails" {
  command = plan

  variables {
    public_defaults = { push_from = ["x"] }
  }

  expect_failures = [var.public_defaults]
}

run "public_name_fails" {
  command = plan

  variables {
    public_repositories = { CLI = {} }
  }

  expect_failures = [var.public_repositories]
}

run "public_architecture_fails" {
  command = plan

  variables {
    public_repositories = { cli = { operating_systems = ["BSD"] } }
  }

  expect_failures = [var.public_repositories]
}

run "public_text_fails" {
  command = plan

  variables {
    public_repositories = { cli = { description = join("", [for index in range(300) : "abcd"]) } }
  }

  expect_failures = [var.public_repositories]
}

run "public_principal_fails" {
  command = plan

  variables {
    public_repositories = { cli = { push_from = ["x"] } }
  }

  expect_failures = [var.public_repositories]
}

run "cache_key_fails" {
  command = plan

  variables {
    pull_through_cache = { A = { upstream = "quay" } }
  }

  expect_failures = [var.pull_through_cache]
}

run "cache_upstream_fails" {
  command = plan

  variables {
    pull_through_cache = { hub = { upstream = "example.com" } }
  }

  expect_failures = [var.pull_through_cache]
}

run "cache_without_secret_fails" {
  command = plan

  variables {
    pull_through_cache = { hub = { upstream = "docker-hub" } }
  }

  expect_failures = [var.pull_through_cache]
}

run "cache_secret_name_fails" {
  command = plan

  variables {
    pull_through_cache = { hub = { upstream = "docker-hub", secret_arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:hub" } }
  }

  expect_failures = [var.pull_through_cache]
}

run "cache_role_fails" {
  command = plan

  variables {
    pull_through_cache = { hub = { upstream = "quay", role_arn = "arn:aws:iam::111122223333:role/cache" } }
  }

  expect_failures = [var.pull_through_cache]
}

run "encryption_fails" {
  command = plan

  variables {
    encryption = "off"
  }

  expect_failures = [var.encryption]
}

run "kms_key_alias_fails" {
  command = plan

  variables {
    kms_key_arn = "alias/x"
  }

  expect_failures = [var.kms_key_arn]
}

run "kms_key_missing_fails" {
  command = plan

  variables {
    repositories = { api = {} }
  }

  expect_failures = [var.kms_key_arn]
}

run "alert_key_fails" {
  command = plan

  variables {
    kms_key_arn  = "arn:aws:kms:eu-west-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    repositories = { api = {} }
    alerts       = { A = { sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:alerts" } }
  }

  expect_failures = [var.alerts]
}

run "alert_topic_fails" {
  command = plan

  variables {
    kms_key_arn  = "arn:aws:kms:eu-west-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    repositories = { api = {} }
    alerts       = { a = { sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:alerts.fifo" } }
  }

  expect_failures = [var.alerts]
}

run "alert_event_fails" {
  command = plan

  variables {
    kms_key_arn  = "arn:aws:kms:eu-west-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    repositories = { api = {} }
    alerts       = { a = { sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:alerts", events = ["x"] } }
  }

  expect_failures = [var.alerts]
}

run "alert_without_repository_fails" {
  command = plan

  variables {
    alerts = { a = { sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:alerts" } }
  }

  expect_failures = [var.alerts]
}

run "disabled_key_fails" {
  command = plan

  variables {
    kms_key_arn  = "arn:aws:kms:eu-west-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    repositories = { api = {} }
  }

  override_data {
    target = data.aws_kms_key.this[0]
    values = { arn = "arn:aws:kms:eu-west-1:111122223333:key/11111111-1111-4111-8111-111111111111", aws_account_id = "111122223333", enabled = false, key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_state = "Disabled", key_usage = "ENCRYPT_DECRYPT" }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "key_usage_fails" {
  command = plan

  variables {
    kms_key_arn  = "arn:aws:kms:eu-west-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    repositories = { api = {} }
  }

  override_data {
    target = data.aws_kms_key.this[0]
    values = { arn = "arn:aws:kms:eu-west-1:111122223333:key/11111111-1111-4111-8111-111111111111", aws_account_id = "111122223333", enabled = true, key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_state = "Enabled", key_usage = "SIGN_VERIFY" }
  }

  expect_failures = [data.aws_kms_key.this]
}
