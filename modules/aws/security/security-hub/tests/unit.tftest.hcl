variables {
  application = "shop"
  environment = "dev"
  name        = "hub"
}

mock_provider "aws" {
  mock_data "aws_partition" {
    defaults = { partition = "aws" }
  }

  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_region" {
    defaults = { region = "us-east-1" }
  }

  mock_data "aws_kms_key" {
    defaults = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = { arn = "arn:aws:logs:us-east-1:111122223333:log-group:mocked" }
  }

  mock_resource "aws_cloudwatch_log_delivery_source" {
    defaults = { arn = "arn:aws:logs:us-east-1:111122223333:delivery-source:mocked" }
  }

  mock_resource "aws_cloudwatch_log_delivery_destination" {
    defaults = { arn = "arn:aws:logs:us-east-1:111122223333:delivery-destination:mocked" }
  }

  mock_resource "aws_cloudwatch_event_rule" {
    defaults = { arn = "arn:aws:events:us-east-1:111122223333:rule/mocked" }
  }

  mock_resource "aws_cloudcontrolapi_resource" {
    defaults = { properties = "{\"HubV2Arn\":\"arn:aws:securityhub:us-east-1:111122223333:hubv2/1\"}" }
  }
}

run "defaults" {
  command = apply

  assert {
    condition     = tomap(jsondecode(aws_cloudcontrolapi_resource.hub[0].desired_state).Tags) == tomap({ Application = "shop", Environment = "dev", Name = "shop-dev-hub", ManagedBy = "Terraform" }) && length(aws_securityhub_feature_v2.network_scanning) + length(aws_securityhub_aggregator_v2.this) + length(aws_securityhub_automation_rule_v2.this) == 0
    error_message = "Only Security Hub must be on, with its tags."
  }

  assert {
    condition     = output.arn == "arn:aws:securityhub:us-east-1:111122223333:hubv2/1"
    error_message = "The outputs must describe the hub."
  }
}

run "environment_staging" {
  command = plan

  variables {
    environment = "staging"
  }

  assert {
    condition     = jsondecode(aws_cloudcontrolapi_resource.hub[0].desired_state).Tags["Name"] == "shop-staging-hub" && length(aws_securityhub_feature_v2.network_scanning) + length(aws_securityhub_aggregator_v2.this) + length(aws_securityhub_automation_rule_v2.this) == 0
    error_message = "The environment must only change the name."
  }
}

run "environment_prod" {
  command = plan

  variables {
    environment = "prod"
  }

  assert {
    condition     = jsondecode(aws_cloudcontrolapi_resource.hub[0].desired_state).Tags["Name"] == "shop-prod-hub" && length(aws_securityhub_feature_v2.network_scanning) + length(aws_securityhub_aggregator_v2.this) + length(aws_securityhub_automation_rule_v2.this) == 0
    error_message = "The environment must only change the name."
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
    application = "my shop"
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

run "name_at_limit" {
  command = plan

  variables {
    name = replace(format("%182s", ""), " ", "x")
  }

  assert {
    condition     = length(local.rendered_name) == 191
    error_message = "191 characters must be accepted."
  }
}

run "name_too_long" {
  command = plan

  variables {
    name = replace(format("%183s", ""), " ", "x")
  }

  expect_failures = [var.name]
}

run "tags_merge" {
  command = plan

  variables {
    tags = { Team = "sec", Name = "other" }
  }

  assert {
    condition     = tomap(jsondecode(aws_cloudcontrolapi_resource.hub[0].desired_state).Tags) == tomap({ Application = "shop", Environment = "dev", Name = "shop-dev-hub", ManagedBy = "Terraform", Team = "sec" })
    error_message = "Caller tags must be kept and governance tags must win."
  }
}

run "tags_at_limit" {
  command = plan

  variables {
    tags = { for i in range(46) : "key${i}" => replace(format("%256s", ""), " ", "v") }
  }

  assert {
    condition     = length(tomap(jsondecode(aws_cloudcontrolapi_resource.hub[0].desired_state).Tags)) == 50
    error_message = "46 caller tags must be accepted."
  }
}

run "tags_too_many" {
  command = plan

  variables {
    tags = { for i in range(47) : "key${i}" => "v" }
  }

  expect_failures = [var.tags]
}

run "tags_bad_key" {
  command = plan

  variables {
    tags = { "bad key" = "v" }
  }

  expect_failures = [var.tags]
}

run "tags_long_key" {
  command = plan

  variables {
    tags = { (replace(format("%129s", ""), " ", "k")) = "v" }
  }

  expect_failures = [var.tags]
}

run "tags_aws_prefix" {
  command = plan

  variables {
    tags = { "AWS:x" = "v" }
  }

  expect_failures = [var.tags]
}

run "tags_long_value" {
  command = plan

  variables {
    tags = { a = replace(format("%257s", ""), " ", "v") }
  }

  expect_failures = [var.tags]
}

run "tags_null_value" {
  command = plan

  variables {
    tags = { a = null }
  }

  expect_failures = [var.tags]
}

run "plan_free" {
  command = plan

  assert {
    condition     = aws_cloudcontrolapi_resource.hub[0].type_name == "AWS::SecurityHub::HubV2" && jsondecode(aws_cloudcontrolapi_resource.hub[0].desired_state).SecurityHubPlan == "SECURITYHUB"
    error_message = "The free plan must be the default, and must be named."
  }
}

run "plan_essentials" {
  command = plan

  variables {
    plan = "essentials"
  }

  assert {
    condition     = jsondecode(aws_cloudcontrolapi_resource.hub[0].desired_state).SecurityHubPlan == "SECURITYHUB_ESSENTIALS" && length(aws_securityhub_feature_v2.network_scanning) + length(aws_securityhub_aggregator_v2.this) + length(aws_securityhub_automation_rule_v2.this) == 0
    error_message = "The paid plan must be used when asked, and must turn nothing else on."
  }
}

run "plan_unknown" {
  command = plan

  variables {
    plan = "enterprise"
  }

  expect_failures = [var.plan]
}

run "plan_up" {
  state_key = "plan"
  command   = apply

  variables {
    plan             = "essentials"
    network_scanning = true
  }

  assert {
    condition     = jsondecode(aws_cloudcontrolapi_resource.hub[0].desired_state).SecurityHubPlan == "SECURITYHUB_ESSENTIALS" && length(aws_securityhub_feature_v2.network_scanning) == 1
    error_message = "The paid plan must allow network scanning."
  }
}

run "plan_down_again" {
  state_key = "plan"
  command   = apply

  assert {
    condition     = jsondecode(aws_cloudcontrolapi_resource.hub[0].desired_state).SecurityHubPlan == "SECURITYHUB" && length(aws_securityhub_feature_v2.network_scanning) == 0
    error_message = "Going back must use the free plan without its features."
  }
}

run "switched_off" {
  command = plan

  variables {
    enabled = false
  }

  assert {
    condition     = length(aws_cloudcontrolapi_resource.hub) == 0 && output.arn == null
    error_message = "Security Hub must stay off."
  }
}

run "network_scanning_true" {
  command = plan

  variables {
    plan             = "essentials"
    network_scanning = true
  }

  assert {
    condition     = aws_securityhub_feature_v2.network_scanning[0].feature_name == "NETWORK_SCANNING" && aws_securityhub_feature_v2.network_scanning[0].feature_status == "ENABLED"
    error_message = "The feature must be set."
  }
}

run "network_scanning_false" {
  command = plan

  variables {
    plan             = "essentials"
    network_scanning = false
  }

  assert {
    condition     = aws_securityhub_feature_v2.network_scanning[0].feature_name == "NETWORK_SCANNING" && aws_securityhub_feature_v2.network_scanning[0].feature_status == "DISABLED"
    error_message = "The feature must be set."
  }
}

run "network_scanning_free_true" {
  command = plan

  variables {
    network_scanning = true
  }

  expect_failures = [var.network_scanning]
}

run "network_scanning_free_false" {
  command = plan

  variables {
    network_scanning = false
  }

  expect_failures = [var.network_scanning]
}

run "aggregation_all" {
  command = plan

  variables {
    aggregation = { mode = "ALL_REGIONS" }
  }

  assert {
    condition     = aws_securityhub_aggregator_v2.this[0].region_linking_mode == "ALL_REGIONS" && aws_securityhub_aggregator_v2.this[0].linked_regions == null && aws_securityhub_aggregator_v2.this[0].tags["Name"] == "shop-dev-hub-aggregator" && length(aws_securityhub_aggregator_v2.this[0].tags) == 4
    error_message = "Every Region must be linked."
  }
}

run "aggregation_specified_regions" {
  command = plan

  variables {
    aggregation = { mode = "SPECIFIED_REGIONS", regions = ["eu-west-1", "us-gov-west-1"] }
  }

  assert {
    condition     = aws_securityhub_aggregator_v2.this[0].region_linking_mode == "SPECIFIED_REGIONS" && aws_securityhub_aggregator_v2.this[0].linked_regions == toset(["eu-west-1", "us-gov-west-1"])
    error_message = "The Regions must be linked."
  }
}

run "aggregation_all_regions_except_specified" {
  command = plan

  variables {
    aggregation = { mode = "ALL_REGIONS_EXCEPT_SPECIFIED", regions = ["eu-west-1", "us-gov-west-1"] }
  }

  assert {
    condition     = aws_securityhub_aggregator_v2.this[0].region_linking_mode == "ALL_REGIONS_EXCEPT_SPECIFIED" && aws_securityhub_aggregator_v2.this[0].linked_regions == toset(["eu-west-1", "us-gov-west-1"])
    error_message = "The Regions must be linked."
  }
}

run "aggregation_bad_mode" {
  command = plan

  variables {
    aggregation = { mode = "NO_REGIONS", regions = ["eu-west-1"] }
  }

  expect_failures = [var.aggregation]
}

run "aggregation_null_regions" {
  command = plan

  variables {
    aggregation = { mode = "SPECIFIED_REGIONS", regions = null }
  }

  expect_failures = [var.aggregation]
}

run "aggregation_all_with_regions" {
  command = plan

  variables {
    aggregation = { mode = "ALL_REGIONS", regions = ["eu-west-1"] }
  }

  expect_failures = [var.aggregation]
}

run "aggregation_specified_without_regions" {
  command = plan

  variables {
    aggregation = { mode = "SPECIFIED_REGIONS" }
  }

  expect_failures = [var.aggregation]
}

run "aggregation_bad_region" {
  command = plan

  variables {
    aggregation = { mode = "SPECIFIED_REGIONS", regions = ["Ireland"] }
  }

  expect_failures = [var.aggregation]
}

run "aggregation_null_region" {
  command = plan

  variables {
    aggregation = { mode = "SPECIFIED_REGIONS", regions = [null] }
  }

  expect_failures = [var.aggregation]
}

run "automation_rules" {
  command = plan

  variables {
    aggregation = { mode = "ALL_REGIONS" }
    automation_rules = {
      quiet = { description = "Hide", order = 1, criteria_json = "{\"a\":1}", update = { severity_id = 1, status_id = 3, comment = "ok" } }
      later = { description = "Later", order = 1000, enabled = false, criteria_json = "{}", update = { severity_id = 99 } }
    }
  }

  assert {
    condition     = aws_securityhub_automation_rule_v2.this["quiet"].rule_name == "shop-dev-hub-quiet" && aws_securityhub_automation_rule_v2.this["quiet"].description == "Hide" && aws_securityhub_automation_rule_v2.this["quiet"].rule_order == 1 && aws_securityhub_automation_rule_v2.this["quiet"].rule_status == "ENABLED" && aws_securityhub_automation_rule_v2.this["quiet"].criteria[0].ocsf_finding_criteria_json == "{\"a\":1}" && aws_securityhub_automation_rule_v2.this["quiet"].tags["Name"] == "shop-dev-hub-quiet" && length(aws_securityhub_automation_rule_v2.this["quiet"].tags) == 4
    error_message = "The rule must have its name, order, filter and tags."
  }

  assert {
    condition     = aws_securityhub_automation_rule_v2.this["quiet"].action[0].type == "FINDING_FIELDS_UPDATE" && aws_securityhub_automation_rule_v2.this["quiet"].action[0].finding_fields_update[0].severity_id == 1 && aws_securityhub_automation_rule_v2.this["quiet"].action[0].finding_fields_update[0].status_id == 3 && aws_securityhub_automation_rule_v2.this["quiet"].action[0].finding_fields_update[0].comment == "ok"
    error_message = "An update must change the finding."
  }

  assert {
    condition     = aws_securityhub_automation_rule_v2.this["later"].rule_status == "DISABLED" && aws_securityhub_automation_rule_v2.this["later"].rule_order == 1000 && aws_securityhub_automation_rule_v2.this["later"].action[0].finding_fields_update[0].severity_id == 99 && aws_securityhub_automation_rule_v2.this["later"].action[0].finding_fields_update[0].status_id == null && aws_securityhub_automation_rule_v2.this["later"].action[0].finding_fields_update[0].comment == null
    error_message = "Only the given fields must change."
  }
}

run "automation_rules_null_entry" {
  command = plan

  variables {
    aggregation      = { mode = "ALL_REGIONS" }
    automation_rules = { r = null }
  }

  expect_failures = [var.automation_rules]
}

run "automation_rules_bad_key" {
  command = plan

  variables {
    aggregation      = { mode = "ALL_REGIONS" }
    automation_rules = { R = { description = "d", order = 1, criteria_json = "{}", update = { comment = "x" } } }
  }

  expect_failures = [var.automation_rules]
}

run "automation_rules_empty_description" {
  command = plan

  variables {
    aggregation      = { mode = "ALL_REGIONS" }
    automation_rules = { r = { description = " ", order = 1, criteria_json = "{}", update = { comment = "x" } } }
  }

  expect_failures = [var.automation_rules]
}

run "automation_rules_order_zero" {
  command = plan

  variables {
    aggregation      = { mode = "ALL_REGIONS" }
    automation_rules = { r = { description = "d", order = 0, criteria_json = "{}", update = { comment = "x" } } }
  }

  expect_failures = [var.automation_rules]
}

run "automation_rules_order_too_high" {
  command = plan

  variables {
    aggregation      = { mode = "ALL_REGIONS" }
    automation_rules = { r = { description = "d", order = 1001, criteria_json = "{}", update = { comment = "x" } } }
  }

  expect_failures = [var.automation_rules]
}

run "automation_rules_null_order" {
  command = plan

  variables {
    aggregation      = { mode = "ALL_REGIONS" }
    automation_rules = { r = { description = "d", order = null, criteria_json = "{}", update = { comment = "x" } } }
  }

  expect_failures = [var.automation_rules]
}

run "automation_rules_not_json" {
  command = plan

  variables {
    aggregation      = { mode = "ALL_REGIONS" }
    automation_rules = { r = { description = "d", order = 1, criteria_json = "x", update = { comment = "x" } } }
  }

  expect_failures = [var.automation_rules]
}

run "automation_rules_json_list" {
  command = plan

  variables {
    aggregation      = { mode = "ALL_REGIONS" }
    automation_rules = { r = { description = "d", order = 1, criteria_json = "[]", update = { comment = "x" } } }
  }

  expect_failures = [var.automation_rules]
}

run "automation_rules_null_update" {
  command = plan

  variables {
    aggregation      = { mode = "ALL_REGIONS" }
    automation_rules = { r = { description = "d", order = 1, criteria_json = "{}", update = null } }
  }

  expect_failures = [var.automation_rules]
}

run "automation_rules_empty_update" {
  command = plan

  variables {
    aggregation      = { mode = "ALL_REGIONS" }
    automation_rules = { r = { description = "d", order = 1, criteria_json = "{}", update = {} } }
  }

  expect_failures = [var.automation_rules]
}

run "automation_rules_bad_severity" {
  command = plan

  variables {
    aggregation      = { mode = "ALL_REGIONS" }
    automation_rules = { r = { description = "d", order = 1, criteria_json = "{}", update = { severity_id = 7 } } }
  }

  expect_failures = [var.automation_rules]
}

run "automation_rules_bad_status" {
  command = plan

  variables {
    aggregation      = { mode = "ALL_REGIONS" }
    automation_rules = { r = { description = "d", order = 1, criteria_json = "{}", update = { status_id = 7 } } }
  }

  expect_failures = [var.automation_rules]
}

run "automation_rules_no_aggregation" {
  command = plan

  variables {
    automation_rules = { r = { description = "d", order = 1, criteria_json = "{}", update = { comment = "x" } } }
  }

  expect_failures = [var.automation_rules]
}

run "all_on" {
  state_key = "toggle"
  command   = apply

  variables {
    plan             = "essentials"
    network_scanning = true
    aggregation      = { mode = "ALL_REGIONS" }
    automation_rules = { r = { description = "d", order = 1, criteria_json = "{}", update = { comment = "x" } } }
  }

  assert {
    condition     = length(aws_securityhub_feature_v2.network_scanning) + length(aws_securityhub_aggregator_v2.this) + length(aws_securityhub_automation_rule_v2.this) == 3
    error_message = "Every resource must exist."
  }
}

run "all_off" {
  state_key = "toggle"
  command   = apply

  assert {
    condition     = length(aws_securityhub_feature_v2.network_scanning) + length(aws_securityhub_aggregator_v2.this) + length(aws_securityhub_automation_rule_v2.this) == 0 && length(aws_cloudcontrolapi_resource.hub) == 1
    error_message = "Everything optional must go away, and Security Hub must stay."
  }
}

run "null_inputs" {
  command = plan

  variables {
    tags             = null
    enabled          = null
    plan             = null
    network_scanning = null
    aggregation      = null
    automation_rules = null
  }

  assert {
    condition     = length(aws_securityhub_feature_v2.network_scanning) + length(aws_securityhub_aggregator_v2.this) + length(aws_securityhub_automation_rule_v2.this) == 0 && jsondecode(aws_cloudcontrolapi_resource.hub[0].desired_state).SecurityHubPlan == "SECURITYHUB"
    error_message = "Null must behave like not set."
  }
}

run "null_fields" {
  command = plan

  variables {
    aggregation      = { mode = "ALL_REGIONS", regions = null }
    automation_rules = { r = { description = "d", order = 1, enabled = null, criteria_json = "{}", update = { severity_id = null, status_id = null, comment = "x" } } }
  }

  assert {
    condition     = aws_securityhub_aggregator_v2.this[0].region_linking_mode == "ALL_REGIONS" && aws_securityhub_automation_rule_v2.this["r"].rule_status == "ENABLED"
    error_message = "Null fields must behave like not set."
  }
}

run "alerts_off" {
  command = plan

  variables {
    name = "hub"
  }

  assert {
    condition     = length(aws_cloudwatch_event_rule.alert) + length(aws_cloudwatch_event_target.alert) == 0 && length(output.alert_rule_arns) == 0
    error_message = "No message by default."
  }
}

run "alert_defaults" {
  command = apply

  variables {
    tags   = { Team = "sec" }
    alerts = { critical = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts" } }
  }

  assert {
    condition     = aws_cloudwatch_event_rule.alert["critical"].name == "shop-dev-hub-security-hub-critical" && aws_cloudwatch_event_rule.alert["critical"].event_bus_name == "default" && aws_cloudwatch_event_rule.alert["critical"].state == "ENABLED" && aws_cloudwatch_event_rule.alert["critical"].tags["Team"] == "sec" && aws_cloudwatch_event_rule.alert["critical"].tags["Name"] == "shop-dev-hub-security-hub-critical" && aws_cloudwatch_event_rule.alert["critical"].tags["ManagedBy"] == "Terraform"
    error_message = "The rule must be on, on the default bus, with its tags."
  }

  assert {
    condition     = jsondecode(aws_cloudwatch_event_rule.alert["critical"].event_pattern) == { source = ["aws.securityhub"], "detail-type" = ["Findings Imported V2"], detail = { findings = { severity = ["Critical"], status = ["New"] } } }
    error_message = "Only new critical findings must match."
  }

  assert {
    condition     = aws_cloudwatch_event_target.alert["critical"].arn == "arn:aws:sns:us-east-1:111122223333:alerts" && aws_cloudwatch_event_target.alert["critical"].rule == aws_cloudwatch_event_rule.alert["critical"].name && aws_cloudwatch_event_target.alert["critical"].event_bus_name == "default"
    error_message = "The rule must send to the topic."
  }

  assert {
    condition     = alltrue([for name in keys(aws_cloudwatch_event_target.alert["critical"].input_transformer[0].input_paths) : strcontains(aws_cloudwatch_event_target.alert["critical"].input_transformer[0].input_template, "<${name}>")]) && can(jsondecode(aws_cloudwatch_event_target.alert["critical"].input_transformer[0].input_template))
    error_message = "The message must use every field and be a JSON string."
  }

  assert {
    condition     = output.alert_rule_arns["critical"] == "arn:aws:events:us-east-1:111122223333:rule/mocked"
    error_message = "The ARN must be given out."
  }
}

run "alert_filters" {
  command = plan

  variables {
    alerts = { critical = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts", severities = ["High", "Critical"], account_ids = ["444455556666", "111122223333"], products = ["GuardDuty"], enabled = false } }
  }

  assert {
    condition     = jsonencode(jsondecode(aws_cloudwatch_event_rule.alert["critical"].event_pattern).detail.findings) == jsonencode({ severity = ["Critical", "High"], status = ["New"], cloud = { account = { uid = ["111122223333", "444455556666"] } }, metadata = { product = { name = ["GuardDuty"] } } })
    error_message = "Every filter must be used."
  }

  assert {
    condition     = aws_cloudwatch_event_rule.alert["critical"].state == "DISABLED"
    error_message = "The rule must be paused."
  }
}

run "alert_without_hub" {
  command = plan

  variables {
    enabled = false
    alerts  = { critical = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts" } }
  }

  assert {
    condition     = length(aws_cloudwatch_event_rule.alert) == 1
    error_message = "An alert must work where a policy turned on Security Hub."
  }
}

run "alert_bad_topic" {
  command = plan

  variables {
    alerts = { a = { sns_topic_arn = "x" } }
  }

  expect_failures = [var.alerts]
}

run "alert_fifo_topic" {
  command = plan

  variables {
    alerts = { a = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts.fifo" } }
  }

  expect_failures = [var.alerts]
}

run "alert_null_topic" {
  command = plan

  variables {
    alerts = { a = { sns_topic_arn = null } }
  }

  expect_failures = [var.alerts]
}

run "alert_bad_key" {
  command = plan

  variables {
    alerts = { A = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts" } }
  }

  expect_failures = [var.alerts]
}

run "alert_null_entry" {
  command = plan

  variables {
    alerts = { a = null }
  }

  expect_failures = [var.alerts]
}

run "alert_long_name" {
  command = plan

  variables {
    name   = join("", [for n in range(54) : "n"])
    alerts = { a = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts" } }
  }

  expect_failures = [var.alerts]
}

run "alert_name_at_limit" {
  command = plan

  variables {
    name   = join("", [for n in range(40) : "n"])
    alerts = { a = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts" } }
  }

  assert {
    condition     = length(aws_cloudwatch_event_rule.alert["a"].name) == 64
    error_message = "The longest name must work."
  }
}

run "alert_severity_case" {
  command = plan

  variables {
    alerts = { critical = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts", severities = ["CRITICAL"] } }
  }

  expect_failures = [var.alerts]
}

run "alert_no_severity" {
  command = plan

  variables {
    alerts = { critical = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts", severities = [] } }
  }

  expect_failures = [var.alerts]
}

run "alert_null_fields" {
  command = plan

  variables {
    alerts = { critical = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts", severities = null, account_ids = null, products = null, enabled = null } }
  }

  assert {
    condition     = jsonencode(jsondecode(aws_cloudwatch_event_rule.alert["critical"].event_pattern).detail.findings) == jsonencode({ severity = ["Critical"], status = ["New"] }) && aws_cloudwatch_event_rule.alert["critical"].state == "ENABLED"
    error_message = "null must behave as not set."
  }
}

run "alert_bad_account" {
  command = plan

  variables {
    alerts = { critical = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts", account_ids = ["123"] } }
  }

  expect_failures = [var.alerts]
}

run "alert_empty_product" {
  command = plan

  variables {
    alerts = { critical = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts", products = [" "] } }
  }

  expect_failures = [var.alerts]
}

run "aggregation_null_mode" {
  command = plan

  variables {
    aggregation = { mode = null, regions = [] }
  }

  expect_failures = [var.aggregation]
}

run "logs_on" {
  command = apply

  variables {
    kms_key_arn  = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
    finding_logs = { create = true, retention_in_days = 30 }
  }

  assert {
    condition     = output.log_group_name == module.log_group[0].name && module.log_group[0].kms_key_arn == "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab" && keys(module.log_export[0].log_delivery_ids) == tolist(["findings"])
    error_message = "The logs must go to a log group with your key."
  }
}

run "logs_with_aws_key" {
  command = plan

  variables {
    encryption   = "aws_key"
    finding_logs = { create = true }
  }

  assert {
    condition     = length(module.log_group) == 1 && length(module.log_export) == 1
    error_message = "The key of AWS must work without kms_key_arn."
  }

  assert {
    condition     = var.finding_logs.retention_in_days == 3
    error_message = "The log group must keep 3 days by default."
  }
}

run "logs_off" {
  command = plan

  assert {
    condition     = length(module.log_group) + length(module.log_export) == 0 && output.log_group_name == null
    error_message = "Logs must be off by default."
  }
}

run "logs_without_key" {
  command = plan

  variables {
    finding_logs = { create = true }
  }

  expect_failures = [var.kms_key_arn]
}

run "logs_key_not_used" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
  }

  expect_failures = [var.kms_key_arn]
}

run "logs_key_with_aws_key" {
  command = plan

  variables {
    encryption   = "aws_key"
    kms_key_arn  = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
    finding_logs = { create = true }
  }

  expect_failures = [var.kms_key_arn]
}

run "logs_key_alias" {
  command = plan

  variables {
    kms_key_arn  = "alias/logs"
    finding_logs = { create = true }
  }

  expect_failures = [var.kms_key_arn]
}

run "logs_encryption" {
  command = plan

  variables {
    encryption = "off"
  }

  expect_failures = [var.encryption]
}

run "logs_retention" {
  command = plan

  variables {
    encryption   = "aws_key"
    finding_logs = { create = true, retention_in_days = 8 }
  }

  expect_failures = [var.finding_logs]
}

run "logs_long_name" {
  command = plan

  variables {
    encryption   = "aws_key"
    name         = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
    finding_logs = { create = true }
  }

  expect_failures = [var.finding_logs]
}

run "logs_name_with_dot" {
  command = plan

  variables {
    encryption   = "aws_key"
    name         = "a.b"
    finding_logs = { create = true }
  }

  expect_failures = [var.finding_logs]
}

run "automation_rules_open_tickets" {
  command = plan

  variables {
    aggregation = { mode = "ALL_REGIONS" }
    automation_rules = {
      hide   = { description = "d", order = 1, criteria_json = "{}", update = { status_id = 3 } }
      ticket = { description = "d", order = 2, criteria_json = "{}", ticket_connector_arn = "arn:aws:securityhub:us-east-1:111122223333:connectorv2/a1b2c3d4" }
    }
  }

  assert {
    condition     = aws_securityhub_automation_rule_v2.this["ticket"].action[0].type == "EXTERNAL_INTEGRATION" && aws_securityhub_automation_rule_v2.this["ticket"].action[0].external_integration_configuration[0].connector_arn == "arn:aws:securityhub:us-east-1:111122223333:connectorv2/a1b2c3d4" && length(aws_securityhub_automation_rule_v2.this["ticket"].action[0].finding_fields_update) == 0
    error_message = "The rule must open a ticket and change nothing."
  }

  assert {
    condition     = aws_securityhub_automation_rule_v2.this["hide"].action[0].type == "FINDING_FIELDS_UPDATE" && aws_securityhub_automation_rule_v2.this["hide"].action[0].finding_fields_update[0].status_id == 3 && length(aws_securityhub_automation_rule_v2.this["hide"].action[0].external_integration_configuration) == 0
    error_message = "A rule with update must open no ticket."
  }
}

run "automation_rules_ticket_with_update" {
  command = plan

  variables {
    aggregation      = { mode = "ALL_REGIONS" }
    automation_rules = { r = { description = "d", order = 1, criteria_json = "{}", update = { status_id = 3 }, ticket_connector_arn = "arn:aws:securityhub:us-east-1:111122223333:connectorv2/a1b2c3d4" } }
  }

  expect_failures = [var.automation_rules]
}

run "automation_rules_bad_connector" {
  command = plan

  variables {
    aggregation      = { mode = "ALL_REGIONS" }
    automation_rules = { r = { description = "d", order = 1, criteria_json = "{}", ticket_connector_arn = "x" } }
  }

  expect_failures = [var.automation_rules]
}
