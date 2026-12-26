variables {
  application = "shop"
  environment = "dev"
  name        = "images"
}

mock_provider "aws" {
  mock_data "aws_partition" {
    defaults = { partition = "aws" }
  }

  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_region" {
    defaults = { region = "eu-west-1" }
  }

  mock_resource "aws_cloudwatch_event_rule" {
    defaults = { arn = "arn:aws:events:eu-west-1:111122223333:rule/mocked" }
  }
}

run "defaults" {
  command   = apply
  state_key = "all"

  assert {
    condition     = aws_ecr_registry_scanning_configuration.this.scan_type == "BASIC" && one(aws_ecr_registry_scanning_configuration.this.rule).scan_frequency == "SCAN_ON_PUSH" && one(one(aws_ecr_registry_scanning_configuration.this.rule).repository_filter).filter == "*"
    error_message = "Every pushed image must be scanned, for free."
  }

  assert {
    condition     = { for name, setting in aws_ecr_account_setting.this : name => setting.value } == { BASIC_SCAN_TYPE_VERSION = "AWS_NATIVE", REGISTRY_POLICY_SCOPE = "V2" }
    error_message = "Only the current versions may be used."
  }

  assert {
    condition     = length(aws_ecr_replication_configuration.this) + length(aws_ecr_registry_policy.this) + length(aws_ecr_pull_time_update_exclusion.this) + length(aws_cloudwatch_event_rule.alert) == 0
    error_message = "Everything else is off."
  }
}

run "every_feature" {
  command   = apply
  state_key = "all"

  variables {
    scanning      = { type = "ENHANCED", scan_on_push = ["*"], continuous_scan = ["shop-prod-*"] }
    blob_mounting = true
    replication = {
      spare   = { regions = ["us-east-1"], prefixes = ["shop-prod-"] }
      partner = { accounts = { "444455556666" = ["eu-west-1", "us-east-1"] } }
    }
    replicate_from      = { "555566667777" = { prefixes = ["base/"] }, "666677778888" = {} }
    registry_statements = { Cache = { principal_arns = ["arn:aws:iam::111122223333:role/nodes"], actions = ["ecr:BatchImportUpstreamImage", "ecr:CreateRepository"], prefixes = ["docker-hub/"] } }
    ignore_pulls_by     = { scanner = "arn:aws:iam::111122223333:role/scanner" }
    alerts              = { cache = { sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:alerts" }, all = { sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:alerts", events = ["image_replicated", "cache_updated", "cache_failed"], enabled = false } }
  }

  assert {
    condition     = aws_ecr_registry_scanning_configuration.this.scan_type == "ENHANCED" && length(aws_ecr_registry_scanning_configuration.this.rule) == 2 && aws_ecr_account_setting.this["BLOB_MOUNTING"].value == "ENABLED"
    error_message = "Scanning and layers must follow the input."
  }

  assert {
    condition     = length(aws_ecr_replication_configuration.this[0].replication_configuration[0].rule) == 2 && toset(flatten([for rule in aws_ecr_replication_configuration.this[0].replication_configuration[0].rule : [for destination in rule.destination : "${destination.registry_id} ${destination.region}"]])) == toset(["111122223333 us-east-1", "444455556666 eu-west-1", "444455556666 us-east-1"])
    error_message = "Copies must go to each Region and account."
  }

  assert {
    condition     = [for statement in jsondecode(aws_ecr_registry_policy.this[0].policy).Statement : statement.Sid] == ["ReplicateFrom555566667777", "ReplicateFrom666677778888", "Cache"] && jsondecode(aws_ecr_registry_policy.this[0].policy).Statement[0].Resource == ["arn:aws:ecr:eu-west-1:111122223333:repository/base/*"] && jsondecode(aws_ecr_registry_policy.this[0].policy).Statement[1].Resource == ["arn:aws:ecr:eu-west-1:111122223333:repository/*"]
    error_message = "Only the named accounts may write, below their prefixes."
  }

  assert {
    condition     = length(aws_ecr_pull_time_update_exclusion.this) == 1 && !can(jsondecode(aws_cloudwatch_event_rule.alert["cache"].event_pattern)["$or"]) && jsondecode(aws_cloudwatch_event_rule.alert["cache"].event_pattern)["detail-type"][0] == "ECR Pull Through Cache Action" && length(jsondecode(aws_cloudwatch_event_rule.alert["all"].event_pattern)["$or"]) == 3 && aws_cloudwatch_event_rule.alert["all"].state == "DISABLED"
    error_message = "Exclusions and alerts must exist."
  }
}

run "back_to_free" {
  command   = apply
  state_key = "all"

  variables {
    scanning      = { scan_on_push = [] }
    blob_mounting = false
  }

  assert {
    condition     = aws_ecr_registry_scanning_configuration.this.scan_type == "BASIC" && length(aws_ecr_registry_scanning_configuration.this.rule) == 0 && length(aws_ecr_replication_configuration.this) == 0 && aws_ecr_account_setting.this["BLOB_MOUNTING"].value == "DISABLED"
    error_message = "Everything must go back to the free setting."
  }
}

run "application_fails" {
  command = plan

  variables {
    application = "a b"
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
    name = "a b"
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

run "scanning_type_fails" {
  command = plan

  variables {
    scanning = { type = "FULL" }
  }

  expect_failures = [var.scanning]
}

run "scanning_continuous_is_paid_fails" {
  command = plan

  variables {
    scanning = { continuous_scan = ["*"] }
  }

  expect_failures = [var.scanning]
}

run "scanning_filter_fails" {
  command = plan

  variables {
    scanning = { scan_on_push = ["A"] }
  }

  expect_failures = [var.scanning]
}

run "scanning_filter_count_fails" {
  command = plan

  variables {
    scanning = { scan_on_push = [for index in range(101) : "a${index}"] }
  }

  expect_failures = [var.scanning]
}

run "replication_count_fails" {
  command = plan

  variables {
    replication = { for index in range(11) : "a${index}" => { regions = ["us-east-1"] } }
  }

  expect_failures = [var.replication]
}

run "replication_empty_fails" {
  command = plan

  variables {
    replication = { a = {} }
  }

  expect_failures = [var.replication]
}

run "replication_region_fails" {
  command = plan

  variables {
    replication = { a = { regions = ["virginia"] } }
  }

  expect_failures = [var.replication]
}

run "replication_prefix_fails" {
  command = plan

  variables {
    replication = { a = { regions = ["us-east-1"], prefixes = ["A"] } }
  }

  expect_failures = [var.replication]
}

run "replicate_from_fails" {
  command = plan

  variables {
    replicate_from = { partner = {} }
  }

  expect_failures = [var.replicate_from]
}

run "statement_principal_fails" {
  command = plan

  variables {
    registry_statements = { A = { principal_arns = ["*"], actions = ["ecr:CreateRepository"] } }
  }

  expect_failures = [var.registry_statements]
}

run "statement_action_fails" {
  command = plan

  variables {
    registry_statements = { A = { principal_arns = ["arn:aws:iam::111122223333:root"], actions = ["ecr:*"] } }
  }

  expect_failures = [var.registry_statements]
}

run "ignore_pulls_by_fails" {
  command = plan

  variables {
    ignore_pulls_by = { a = "x" }
  }

  expect_failures = [var.ignore_pulls_by]
}

run "alert_key_fails" {
  command = plan

  variables {
    alerts = { A = { sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:alerts" } }
  }

  expect_failures = [var.alerts]
}

run "alert_topic_fails" {
  command = plan

  variables {
    alerts = { a = { sns_topic_arn = "x" } }
  }

  expect_failures = [var.alerts]
}

run "alert_event_fails" {
  command = plan

  variables {
    alerts = { a = { sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:alerts", events = ["x"] } }
  }

  expect_failures = [var.alerts]
}
