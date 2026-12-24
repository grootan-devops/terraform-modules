variables {
  application = "shop"
  environment = "dev"
  name        = "servers"
}

mock_provider "aws" {
  mock_data "aws_partition" {
    defaults = { partition = "aws", dns_suffix = "amazonaws.com" }
  }

  mock_resource "aws_ssm_association" {
    defaults = { association_id = "11111111-2222-4333-8444-555555555555" }
  }

  mock_resource "aws_ssm_patch_baseline" {
    defaults = { id = "pb-0123456789abcdef2", arn = "arn:aws:ssm:us-east-1:111122223333:patchbaseline/pb-0123456789abcdef2", json = "{}" }
  }

}

run "nothing" {
  command = apply

  assert {
    condition     = length(aws_ssm_association.this) == 0 && length(aws_ssm_patch_baseline.this) == 0 && length(aws_ssm_default_patch_baseline.this) == 0 && length(aws_cloudwatch_event_rule.alert) == 0
    error_message = "Without inputs there is nothing."
  }

  assert {
    condition     = length(output.association_ids) == 0 && length(output.patch_baseline_ids) == 0 && output.patch_baselines_json == "[]" && output.node_policy_json == null
    error_message = "The outputs must be empty."
  }
}

run "nulls" {
  command = apply

  variables {
    tags            = null
    patching        = null
    patch_baselines = null
    alerts          = null
  }

  assert {
    condition     = length(aws_ssm_association.this) == 0 && length(aws_ssm_patch_baseline.this) == 0 && length(aws_ssm_default_patch_baseline.this) == 0 && length(aws_cloudwatch_event_rule.alert) == 0
    error_message = "null must be the same as not set."
  }
}

run "patching" {
  command   = apply
  state_key = "patching"

  variables {
    patching = { targets = { tags = { App = ["shop"] } } }
  }

  assert {
    condition     = keys(aws_ssm_association.this) == ["scan"] && aws_ssm_association.this["scan"].association_name == "shop-dev-servers-patch-scan" && aws_ssm_association.this["scan"].name == "AWS-RunPatchBaseline" && aws_ssm_association.this["scan"].parameters == tomap({ Operation = "Scan" }) && aws_ssm_association.this["scan"].schedule_expression == "cron(0 1 ? * * *)" && !aws_ssm_association.this["scan"].apply_only_at_cron_interval && aws_ssm_association.this["scan"].max_concurrency == "100%" && aws_ssm_association.this["scan"].targets[0].key == "tag:App"
    error_message = "By default patching only looks, and changes nothing."
  }
}

run "patching_install" {
  command   = apply
  state_key = "patching"

  variables {
    patching = {
      targets          = { all_nodes = true }
      scan_schedule    = "rate(12 hours)"
      install_schedule = "cron(0 2 ? * SUN#2 *)"
      reboot           = false
      max_concurrency  = "1"
      max_errors       = "0"
      severity         = "CRITICAL"
      calendars        = ["sale", "arn:aws:ssm:us-east-1:111122223333:document/other"]
      hooks            = { before_install = "drain", at_the_end = "AWS-Noop" }
      output           = { bucket_name = "files", prefix = "patch", region = "us-east-1", kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111" }
    }
  }

  assert {
    condition     = jsondecode(output.node_policy_json) == { Version = "2012-10-17", Statement = [{ Sid = "WriteOutput", Effect = "Allow", Action = ["s3:PutObject"], Resource = ["arn:aws:s3:::files/patch*"] }, { Sid = "CheckBucket", Effect = "Allow", Action = ["s3:GetEncryptionConfiguration"], Resource = ["arn:aws:s3:::files"] }, { Sid = "KeyOfOutput", Effect = "Allow", Action = ["kms:Decrypt", "kms:GenerateDataKey"], Resource = ["arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"], Condition = { StringLike = { "kms:ViaService" = ["s3.*.amazonaws.com"] } } }] }
    error_message = "The nodes must be able to write to the bucket and use its key."
  }

  assert {
    condition     = aws_ssm_association.this["install"].name == "AWS-RunPatchBaselineWithHooks" && aws_ssm_association.this["install"].parameters == tomap({ Operation = "Install", RebootOption = "NoReboot", PreInstallHookDocName = "drain", OnExitHookDocName = "AWS-Noop" }) && aws_ssm_association.this["install"].apply_only_at_cron_interval && aws_ssm_association.this["install"].max_concurrency == "1" && aws_ssm_association.this["install"].max_errors == "0" && aws_ssm_association.this["install"].compliance_severity == "CRITICAL" && aws_ssm_association.this["install"].calendar_names == toset(["sale", "arn:aws:ssm:us-east-1:111122223333:document/other"]) && aws_ssm_association.this["install"].output_location[0].s3_key_prefix == "patch"
    error_message = "An installation must wait for its schedule, and use the hooks and limits."
  }

  assert {
    condition     = aws_ssm_association.this["scan"].name == "AWS-RunPatchBaseline" && aws_ssm_association.this["scan"].schedule_expression == "rate(12 hours)" && aws_ssm_association.this["scan"].calendar_names == null
    error_message = "The scan has no hooks and no calendar."
  }

  assert {
    condition     = toset(keys(output.association_ids)) == toset(["install", "scan"])
    error_message = "The outputs must name both."
  }
}

run "patching_off" {
  command   = apply
  state_key = "patching"

  assert {
    condition     = length(aws_ssm_association.this) == 0
    error_message = "Patching goes."
  }
}

run "patching_reboot" {
  command = apply

  variables {
    patching = { targets = { node_ids = ["i-01234567"] }, install_schedule = "cron(30 2 ? * TUE *)", baseline_override = { file = "s3://files/rules.json", kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111" } }
  }

  assert {
    condition     = aws_ssm_association.this["install"].name == "AWS-RunPatchBaseline" && aws_ssm_association.this["install"].parameters == tomap({ Operation = "Install", RebootOption = "RebootIfNeeded", BaselineOverride = "s3://files/rules.json" }) && aws_ssm_association.this["scan"].parameters == tomap({ Operation = "Scan", BaselineOverride = "s3://files/rules.json" })
    error_message = "Without hooks the normal document runs, with your rules."
  }

  assert {
    condition     = jsondecode(output.node_policy_json).Statement == [{ Sid = "ReadPatchRules", Effect = "Allow", Action = ["s3:GetObject"], Resource = ["arn:aws:s3:::files/rules.json"] }, { Sid = "KeyOfPatchRules", Effect = "Allow", Action = ["kms:Decrypt"], Resource = ["arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"], Condition = { StringLike = { "kms:ViaService" = ["s3.*.amazonaws.com"] } } }]
    error_message = "The nodes must be able to read the rules."
  }
}

run "patching_group" {
  command = plan

  variables {
    patching = { targets = { resource_group = "web" } }
  }

  assert {
    condition     = aws_ssm_association.this["scan"].targets[0].key == "resource-groups:Name"
    error_message = "A resource group is a target too."
  }
}

run "baselines" {
  command   = apply
  state_key = "baselines"

  variables {
    patch_baselines = {
      linux = {
        operating_system              = "AMAZON_LINUX_2023"
        default                       = true
        description                   = "Linux"
        rules                         = [{ filters = { CLASSIFICATION = ["Security"], SEVERITY = ["Critical"] }, approve_after_days = 0, severity = "HIGH", non_security = true }, { filters = { PRODUCT = ["*"] }, approve_until = "2026-12-31" }]
        approved_patches              = ["a*"]
        approved_patches_severity     = "LOW"
        approved_patches_non_security = true
        rejected_patches              = ["b*"]
        block_rejected_dependencies   = true
      }
      windows = { operating_system = "WINDOWS", rules = [{ filters = { MSRC_SEVERITY = ["Critical"] } }] }
      ubuntu  = { operating_system = "UBUNTU", rules = [{ filters = { PRIORITY = ["Required"] } }] }
    }
  }

  assert {
    condition     = aws_ssm_patch_baseline.this["linux"].name == "shop-dev-servers-linux" && aws_ssm_patch_baseline.this["linux"].operating_system == "AMAZON_LINUX_2023" && aws_ssm_patch_baseline.this["linux"].description == "Linux" && aws_ssm_patch_baseline.this["linux"].approved_patches == toset(["a*"]) && aws_ssm_patch_baseline.this["linux"].approved_patches_compliance_level == "LOW" && aws_ssm_patch_baseline.this["linux"].approved_patches_enable_non_security && aws_ssm_patch_baseline.this["linux"].rejected_patches == toset(["b*"]) && aws_ssm_patch_baseline.this["linux"].rejected_patches_action == "BLOCK"
    error_message = "Each field must reach the baseline."
  }

  assert {
    condition     = aws_ssm_patch_baseline.this["linux"].approval_rule[0].approve_after_days == 0 && aws_ssm_patch_baseline.this["linux"].approval_rule[0].compliance_level == "HIGH" && aws_ssm_patch_baseline.this["linux"].approval_rule[0].enable_non_security && aws_ssm_patch_baseline.this["linux"].approval_rule[1].approve_until_date == "2026-12-31" && aws_ssm_patch_baseline.this["linux"].approval_rule[1].approve_after_days == null && { for filter in aws_ssm_patch_baseline.this["linux"].approval_rule[0].patch_filter : filter.key => filter.values } == { CLASSIFICATION = tolist(["Security"]), SEVERITY = tolist(["Critical"]) }
    error_message = "The rules must reach the baseline, with days or a date."
  }

  assert {
    condition     = aws_ssm_patch_baseline.this["windows"].rejected_patches_action == "ALLOW_AS_DEPENDENCY" && aws_ssm_patch_baseline.this["windows"].approval_rule[0].approve_after_days == 7 && aws_ssm_patch_baseline.this["ubuntu"].approval_rule[0].approve_after_days == null
    error_message = "Windows and Ubuntu have their own rules."
  }

  assert {
    condition     = keys(aws_ssm_default_patch_baseline.this) == ["AMAZON_LINUX_2023"] && aws_ssm_default_patch_baseline.this["AMAZON_LINUX_2023"].baseline_id == "pb-0123456789abcdef2"
    error_message = "A baseline must change the whole account only when you ask for it."
  }

  assert {
    condition     = output.patch_baseline_ids["ubuntu"] == "pb-0123456789abcdef2" && jsondecode(output.patch_baselines_json) == [{}, {}, {}]
    error_message = "The outputs must name the baselines."
  }
}

run "baselines_off" {
  command   = apply
  state_key = "baselines"

  assert {
    condition     = length(aws_ssm_patch_baseline.this) == 0 && length(aws_ssm_default_patch_baseline.this) == 0
    error_message = "The baselines go."
  }
}

run "tags" {
  command = plan

  variables {
    patching = { targets = { all_nodes = true } }
    tags     = { Team = "x", Environment = "wrong" }
  }

  assert {
    condition     = aws_ssm_association.this["scan"].tags == tomap({ Application = "shop", Environment = "dev", Name = "shop-dev-servers-patch-scan", ManagedBy = "Terraform", Team = "x" }) && aws_ssm_association.this["scan"].targets[0].values == tolist(["*"]) && output.node_policy_json == null
    error_message = "The governance tags must win, and without a bucket the nodes need nothing more."
  }
}

run "two_baselines_of_one_system" {
  command = plan

  variables {
    patch_baselines = { a = { operating_system = "SUSE", default = true, rules = [{ filters = { NAME = ["x"] } }] }, b = { operating_system = "SUSE", rules = [{ filters = { NAME = ["y"] }, approve_after_days = 360 }] } }
  }

  assert {
    condition     = keys(aws_ssm_default_patch_baseline.this) == ["SUSE"] && length(aws_ssm_patch_baseline.this) == 2
    error_message = "Two baselines of one system must work when only one is the default."
  }
}

run "alerts" {
  command   = apply
  state_key = "alerts"

  variables {
    patching = { targets = { all_nodes = true }, install_schedule = "cron(0 2 ? * SUN *)" }
    alerts   = { team = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts" }, off = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts", enabled = false } }
  }

  assert {
    condition     = aws_cloudwatch_event_rule.alert["team"].name == "shop-dev-servers-patching-team" && aws_cloudwatch_event_rule.alert["team"].event_bus_name == "default" && aws_cloudwatch_event_rule.alert["team"].state == "ENABLED" && aws_cloudwatch_event_rule.alert["off"].state == "DISABLED" && jsondecode(aws_cloudwatch_event_rule.alert["team"].event_pattern) == { source = ["aws.ssm"], "detail-type" = ["EC2 State Manager Association State Change"], detail = { "association-id" = ["11111111-2222-4333-8444-555555555555", "11111111-2222-4333-8444-555555555555"], status = ["Failed"] } }
    error_message = "The alert must watch only the scan and the installation of this module."
  }

  assert {
    condition     = aws_cloudwatch_event_target.alert["team"].arn == "arn:aws:sns:us-east-1:111122223333:alerts"
    error_message = "The message must go to your topic."
  }
}

run "alerts_off" {
  command   = apply
  state_key = "alerts"

  variables {
    patching = { targets = { all_nodes = true } }
  }

  assert {
    condition     = length(aws_cloudwatch_event_rule.alert) == 0 && length(aws_ssm_association.this) == 1
    error_message = "The rules go, and the scan stays."
  }
}

run "china" {
  command = apply

  variables {
    patching = { targets = { all_nodes = true }, output = { bucket_name = "files" } }
  }

  override_data {
    target = data.aws_partition.current
    values = { partition = "aws-cn", dns_suffix = "amazonaws.com.cn" }
  }

  assert {
    condition     = jsondecode(output.node_policy_json).Statement[1].Resource == ["arn:aws-cn:s3:::files"]
    error_message = "ARNs must use the partition of the provider."
  }
}

run "schedule_0" {
  command = plan

  variables {
    patching = { targets = { all_nodes = true }, scan_schedule = "rate(30 minutes)" }
  }

  assert {
    condition     = aws_ssm_association.this["scan"].schedule_expression == "rate(30 minutes)"
    error_message = "A valid schedule must be accepted."
  }
}

run "schedule_1" {
  command = plan

  variables {
    patching = { targets = { all_nodes = true }, scan_schedule = "rate(1 hour)" }
  }

  assert {
    condition     = aws_ssm_association.this["scan"].schedule_expression == "rate(1 hour)"
    error_message = "A valid schedule must be accepted."
  }
}

run "schedule_2" {
  command = plan

  variables {
    patching = { targets = { all_nodes = true }, scan_schedule = "rate(30 days)" }
  }

  assert {
    condition     = aws_ssm_association.this["scan"].schedule_expression == "rate(30 days)"
    error_message = "A valid schedule must be accepted."
  }
}

run "schedule_3" {
  command = plan

  variables {
    patching = { targets = { all_nodes = true }, scan_schedule = "cron(0/30 * * * ? *)" }
  }

  assert {
    condition     = aws_ssm_association.this["scan"].schedule_expression == "cron(0/30 * * * ? *)"
    error_message = "A valid schedule must be accepted."
  }
}

run "schedule_4" {
  command = plan

  variables {
    patching = { targets = { all_nodes = true }, scan_schedule = "cron(15 13 ? * MON *)" }
  }

  assert {
    condition     = aws_ssm_association.this["scan"].schedule_expression == "cron(15 13 ? * MON *)"
    error_message = "A valid schedule must be accepted."
  }
}

run "schedule_5" {
  command = plan

  variables {
    patching = { targets = { all_nodes = true }, scan_schedule = "cron(30 23 ? * TUE#3 *)" }
  }

  assert {
    condition     = aws_ssm_association.this["scan"].schedule_expression == "cron(30 23 ? * TUE#3 *)"
    error_message = "A valid schedule must be accepted."
  }
}

run "schedule_6" {
  command = plan

  variables {
    patching = { targets = { all_nodes = true }, scan_schedule = "cron(0 0 ? * 3L *)" }
  }

  assert {
    condition     = aws_ssm_association.this["scan"].schedule_expression == "cron(0 0 ? * 3L *)"
    error_message = "A valid schedule must be accepted."
  }
}

run "limits" {
  command = plan

  variables {
    application = "aaaaaaaaaaaaaaaaaaaaaaaaa"
    name        = "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"
    tags        = { for number in range(46) : "key${number}" => "x" }
    patching    = { targets = { tags = { for number in range(5) : "t${number}" => [for value in range(50) : "v${value}"] } }, max_concurrency = "100%", max_errors = "100%" }
  }

  assert {
    condition     = length(aws_ssm_association.this["scan"].targets) == 5
    error_message = "The highest accepted values must work."
  }
}

run "wrong_application_0" {
  command = plan

  variables {
    application = "Shop"
  }

  expect_failures = [var.application]
}

run "wrong_application_1" {
  command = plan

  variables {
    application = "-shop"
  }

  expect_failures = [var.application]
}

run "wrong_application_2" {
  command = plan

  variables {
    application = ""
  }

  expect_failures = [var.application]
}

run "wrong_environment" {
  command = plan

  variables {
    environment = "test"
  }

  expect_failures = [var.environment]
}

run "wrong_name_0" {
  command = plan

  variables {
    name = "API"
  }

  expect_failures = [var.name]
}

run "wrong_name_1" {
  command = plan

  variables {
    name = "api-"
  }

  expect_failures = [var.name]
}

run "wrong_name_2" {
  command = plan

  variables {
    name = ""
  }

  expect_failures = [var.name]
}

run "wrong_name_long" {
  command = plan

  variables {
    name = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
  }

  expect_failures = [var.name]
}

run "wrong_tags_many" {
  command = plan

  variables {
    tags = { for number in range(47) : "key${number}" => "x" }
  }

  expect_failures = [var.tags]
}

run "wrong_tags_key" {
  command = plan

  variables {
    tags = { "a#b" = "x" }
  }

  expect_failures = [var.tags]
}

run "wrong_tags_aws" {
  command = plan

  variables {
    tags = { "AWS:x" = "x" }
  }

  expect_failures = [var.tags]
}

run "wrong_patching_targets" {
  command = plan

  variables {
    patching = { targets = {} }
  }

  expect_failures = [var.patching]
}

run "wrong_patching_node_id" {
  command = plan

  variables {
    patching = { targets = { node_ids = ["x"] } }
  }

  expect_failures = [var.patching]
}

run "wrong_patching_scan" {
  command = plan

  variables {
    patching = { targets = { all_nodes = true }, scan_schedule = "daily" }
  }

  expect_failures = [var.patching]
}

run "wrong_patching_install" {
  command = plan

  variables {
    patching = { targets = { all_nodes = true }, install_schedule = "rate(7 days)" }
  }

  expect_failures = [var.patching]
}

run "wrong_patching_install_months" {
  command = plan

  variables {
    patching = { targets = { all_nodes = true }, install_schedule = "cron(0 2 ? JAN SUN *)" }
  }

  expect_failures = [var.patching]
}

run "wrong_patching_reboot" {
  command = plan

  variables {
    patching = { targets = { all_nodes = true }, reboot = false }
  }

  expect_failures = [var.patching]
}

run "wrong_patching_hooks_without_install" {
  command = plan

  variables {
    patching = { targets = { all_nodes = true }, hooks = { before_install = "AWS-Noop" } }
  }

  expect_failures = [var.patching]
}

run "wrong_patching_concurrency" {
  command = plan

  variables {
    patching = { targets = { all_nodes = true }, max_concurrency = "x" }
  }

  expect_failures = [var.patching]
}

run "wrong_patching_severity" {
  command = plan

  variables {
    patching = { targets = { all_nodes = true }, severity = "high" }
  }

  expect_failures = [var.patching]
}

run "wrong_patching_override" {
  command = plan

  variables {
    patching = { targets = { all_nodes = true }, baseline_override = { file = "files/rules.json" } }
  }

  expect_failures = [var.patching]
}

run "wrong_patching_hooks_and_override" {
  command = plan

  variables {
    patching = { targets = { all_nodes = true }, install_schedule = "cron(0 2 ? * SUN *)", hooks = { before_install = "AWS-Noop" }, baseline_override = { file = "s3://files/rules.json" } }
  }

  expect_failures = [var.patching]
}

run "wrong_patching_hook" {
  command = plan

  variables {
    patching = { targets = { all_nodes = true }, install_schedule = "cron(0 2 ? * SUN *)", hooks = { before_install = "a b" } }
  }

  expect_failures = [var.patching]
}

run "wrong_patching_no_hook" {
  command = plan

  variables {
    patching = { targets = { all_nodes = true }, install_schedule = "cron(0 2 ? * SUN *)", hooks = {} }
  }

  expect_failures = [var.patching]
}

run "wrong_patching_bucket" {
  command = plan

  variables {
    patching = { targets = { all_nodes = true }, output = { bucket_name = "A" } }
  }

  expect_failures = [var.patching]
}

run "wrong_patching_calendar" {
  command = plan

  variables {
    patching = { targets = { all_nodes = true }, install_schedule = "cron(0 2 ? * SUN *)", calendars = ["a b"] }
  }

  expect_failures = [var.patching]
}

run "wrong_patching_no_calendar" {
  command = plan

  variables {
    patching = { targets = { all_nodes = true }, install_schedule = "cron(0 2 ? * SUN *)", calendars = [] }
  }

  expect_failures = [var.patching]
}

run "wrong_patching_override_key" {
  command = plan

  variables {
    patching = { targets = { all_nodes = true }, baseline_override = { file = "s3://files/rules.json", kms_key_arn = "alias/x" } }
  }

  expect_failures = [var.patching]
}

run "wrong_patching_output_key" {
  command = plan

  variables {
    patching = { targets = { all_nodes = true }, output = { bucket_name = "files", kms_key_arn = "alias/x" } }
  }

  expect_failures = [var.patching]
}

run "wrong_baseline_null" {
  command = plan

  variables {
    patch_baselines = { "a" = null }
  }

  expect_failures = [var.patch_baselines]
}

run "wrong_baseline_name" {
  command = plan

  variables {
    patch_baselines = { "a b" = { operating_system = "SUSE", rules = [{ filters = { NAME = ["x"] } }] } }
  }

  expect_failures = [var.patch_baselines]
}

run "wrong_baseline_system_amazon_linux_2" {
  command = plan

  variables {
    patch_baselines = { "a" = { operating_system = "AMAZON_LINUX_2", rules = [{ filters = { NAME = ["x"] } }] } }
  }

  expect_failures = [var.patch_baselines]
}

run "wrong_baseline_system_linux" {
  command = plan

  variables {
    patch_baselines = { "a" = { operating_system = "LINUX", rules = [{ filters = { NAME = ["x"] } }] } }
  }

  expect_failures = [var.patch_baselines]
}

run "wrong_baseline_defaults" {
  command = plan

  variables {
    patch_baselines = { a = { operating_system = "SUSE", default = true, rules = [{ filters = { NAME = ["x"] } }] }, b = { operating_system = "SUSE", default = true, rules = [{ filters = { NAME = ["x"] } }] } }
  }

  expect_failures = [var.patch_baselines]
}

run "wrong_baseline_empty" {
  command = plan

  variables {
    patch_baselines = { "a" = { operating_system = "SUSE" } }
  }

  expect_failures = [var.patch_baselines]
}

run "wrong_baseline_filter" {
  command = plan

  variables {
    patch_baselines = { "a" = { operating_system = "SUSE", rules = [{ filters = { Name = ["x"] } }] } }
  }

  expect_failures = [var.patch_baselines]
}

run "wrong_baseline_no_filter" {
  command = plan

  variables {
    patch_baselines = { "a" = { operating_system = "SUSE", rules = [{ filters = {} }] } }
  }

  expect_failures = [var.patch_baselines]
}

run "wrong_baseline_filter_values" {
  command = plan

  variables {
    patch_baselines = { "a" = { operating_system = "SUSE", rules = [{ filters = { NAME = [] } }] } }
  }

  expect_failures = [var.patch_baselines]
}

run "wrong_baseline_days" {
  command = plan

  variables {
    patch_baselines = { "a" = { operating_system = "SUSE", rules = [{ filters = { NAME = ["x"] }, approve_after_days = 361 }] } }
  }

  expect_failures = [var.patch_baselines]
}

run "wrong_baseline_until" {
  command = plan

  variables {
    patch_baselines = { "a" = { operating_system = "SUSE", rules = [{ filters = { NAME = ["x"] }, approve_until = "soon" }] } }
  }

  expect_failures = [var.patch_baselines]
}

run "wrong_baseline_until_ubuntu" {
  command = plan

  variables {
    patch_baselines = { "a" = { operating_system = "UBUNTU", rules = [{ filters = { NAME = ["x"] }, approve_until = "2026-12-31" }] } }
  }

  expect_failures = [var.patch_baselines]
}

run "wrong_baseline_rule_severity" {
  command = plan

  variables {
    patch_baselines = { "a" = { operating_system = "SUSE", rules = [{ filters = { NAME = ["x"] }, severity = "x" }] } }
  }

  expect_failures = [var.patch_baselines]
}

run "wrong_baseline_approved_severity" {
  command = plan

  variables {
    patch_baselines = { "a" = { operating_system = "SUSE", rules = [{ filters = { NAME = ["x"] } }], approved_patches_severity = "x" } }
  }

  expect_failures = [var.patch_baselines]
}

run "wrong_baseline_windows_non_security" {
  command = plan

  variables {
    patch_baselines = { "a" = { operating_system = "WINDOWS", rules = [{ filters = { NAME = ["x"] } }], approved_patches_non_security = true } }
  }

  expect_failures = [var.patch_baselines]
}

run "wrong_baseline_approved_many" {
  command = plan

  variables {
    patch_baselines = { "a" = { operating_system = "SUSE", approved_patches = [for number in range(51) : "p${number}"] } }
  }

  expect_failures = [var.patch_baselines]
}

run "wrong_baseline_rejected_many" {
  command = plan

  variables {
    patch_baselines = { "a" = { operating_system = "SUSE", rules = [{ filters = { NAME = ["x"] } }], rejected_patches = [for number in range(51) : "p${number}"] } }
  }

  expect_failures = [var.patch_baselines]
}

run "wrong_baseline_description" {
  command = plan

  variables {
    patch_baselines = { "a" = { operating_system = "SUSE", rules = [{ filters = { NAME = ["x"] } }], description = format("%01025d", 0) } }
  }

  expect_failures = [var.patch_baselines]
}

run "wrong_alert_null" {
  command = plan

  variables {
    patching = { targets = { all_nodes = true } }
    alerts   = { a = null }
  }

  expect_failures = [var.alerts]
}

run "wrong_alert_label" {
  command = plan

  variables {
    patching = { targets = { all_nodes = true } }
    alerts   = { Team = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts" } }
  }

  expect_failures = [var.alerts]
}

run "wrong_alert_fifo" {
  command = plan

  variables {
    patching = { targets = { all_nodes = true } }
    alerts   = { a = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts.fifo" } }
  }

  expect_failures = [var.alerts]
}

run "wrong_alert_nothing" {
  command = plan

  variables {
    alerts = { a = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts" } }
  }

  expect_failures = [var.alerts]
}
