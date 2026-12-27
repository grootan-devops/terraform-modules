variables {
  application = "shop"
  environment = "dev"
  name        = "main"
  bucket_name = "history"
  kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
}

mock_provider "aws" {
  mock_data "aws_partition" {
    defaults = { partition = "aws", dns_suffix = "amazonaws.com" }
  }

  mock_data "aws_region" {
    defaults = { region = "eu-west-1" }
  }

  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/mocked" }
  }

  mock_resource "aws_cloudwatch_event_rule" {
    defaults = { arn = "arn:aws:events:eu-west-1:111122223333:rule/mocked" }
  }

  mock_resource "aws_config_config_rule" {
    defaults = { arn = "arn:aws:config:eu-west-1:111122223333:config-rule/mocked" }
  }

  mock_resource "aws_config_conformance_pack" {
    defaults = { arn = "arn:aws:config:eu-west-1:111122223333:conformance-pack/mocked" }
  }

  mock_resource "aws_config_organization_managed_rule" {
    defaults = { arn = "arn:aws:config:eu-west-1:111122223333:organization-config-rule/m" }
  }

  mock_resource "aws_config_organization_custom_policy_rule" {
    defaults = { arn = "arn:aws:config:eu-west-1:111122223333:organization-config-rule/p" }
  }

  mock_resource "aws_config_organization_custom_rule" {
    defaults = { arn = "arn:aws:config:eu-west-1:111122223333:organization-config-rule/l" }
  }

  mock_resource "aws_config_configuration_aggregator" {
    defaults = { arn = "arn:aws:config:eu-west-1:111122223333:config-aggregator/mocked" }
  }

  mock_resource "aws_config_connector" {
    defaults = { arn = "arn:aws:config:eu-west-1:111122223333:connector/mocked" }
  }
}

run "defaults" {
  command   = apply
  state_key = "all"

  assert {
    condition     = aws_config_configuration_recorder.this[0].recording_group[0].all_supported && aws_config_configuration_recorder.this[0].recording_group[0].include_global_resource_types && aws_config_configuration_recorder.this[0].recording_mode[0].recording_frequency == "CONTINUOUS" && aws_config_configuration_recorder_status.this[0].is_enabled
    error_message = "Every change of every resource must be recorded."
  }

  assert {
    condition     = aws_config_delivery_channel.this[0].s3_bucket_name == "history" && aws_config_delivery_channel.this[0].s3_kms_key_arn == "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e" && aws_config_delivery_channel.this[0].snapshot_delivery_properties[0].delivery_frequency == "TwentyFour_Hours"
    error_message = "The history must be encrypted with your key."
  }

  assert {
    condition     = length(aws_config_config_rule.catalog) + length(aws_config_config_rule.own) + length(aws_config_conformance_pack.this) + length(aws_config_remediation_configuration.this) + length(aws_config_configuration_aggregator.this) + length(aws_config_aggregate_authorization.this) + length(aws_config_connector.azure) + length(aws_config_retention_configuration.this) + length(aws_cloudwatch_event_rule.alert) == 0 && output.aggregator_arn == null
    error_message = "No service is checked, and nothing else is on, by default."
  }
}

run "a_service_turns_on_all_its_rules" {
  command   = apply
  state_key = "all"

  variables {
    resources = { s3 = {} }
  }

  assert {
    condition     = length(aws_config_config_rule.catalog) + length(output.waiting_rules) + length(output.missing_rules) == 30 && length(aws_config_config_rule.catalog) >= 23
    error_message = "Every rule of S3 must be on, waiting or not in this Region."
  }

  assert {
    condition     = aws_config_config_rule.catalog["s3-bucket-versioning-enabled"].source[0].source_identifier == "S3_BUCKET_VERSIONING_ENABLED" && aws_config_config_rule.catalog["s3-bucket-versioning-enabled"].name == "shop-dev-main-s3-bucket-versioning-enabled"
    error_message = "The rule must have its identifier and name."
  }

  assert {
    condition     = jsonencode(sort(keys(output.waiting_rules))) == jsonencode(["s3-bucket-blacklisted-actions-prohibited", "s3-bucket-policy-not-more-permissive", "s3-meets-restore-time-target"])
    error_message = "A rule without its value must wait."
  }
}

run "disabled_rules_and_values" {
  command   = apply
  state_key = "all"

  variables {
    resources = {
      s3  = { disabled_rules = ["s3-bucket-mfa-delete-enabled"], parameters = { "s3-meets-restore-time-target" = { maxRestoreTime = "60" } } }
      iam = {}
    }
  }

  assert {
    condition     = !contains(keys(aws_config_config_rule.catalog), "s3-bucket-mfa-delete-enabled") && jsondecode(aws_config_config_rule.catalog["s3-meets-restore-time-target"].input_parameters).maxRestoreTime == "60"
    error_message = "A disabled rule goes, and a rule with its value comes."
  }

  assert {
    condition     = jsondecode(aws_config_config_rule.catalog["access-keys-rotated"].input_parameters).maxAccessKeyAge == "90"
    error_message = "AWS needs this value, so the module gives the default of AWS."
  }
}

run "services_off" {
  command   = apply
  state_key = "all"

  variables {
    resources = {}
  }

  assert {
    condition     = length(aws_config_config_rule.catalog) == 0 && length(aws_config_configuration_recorder.this) == 1
    error_message = "The rules go and the recorder stays."
  }
}

run "every_service" {
  command = plan

  variables {
    resources = { for service in keys(jsondecode(file("./rules.json")).groups) : service => {} }
  }

  assert {
    condition     = length(aws_config_config_rule.catalog) > 400 && length(aws_config_config_rule.catalog) <= 1000
    error_message = "All services together must fit into the limit of AWS."
  }
}

run "new_region" {
  command = plan

  variables {
    resources = { s3 = {} }
  }

  override_data {
    target = data.aws_region.current
    values = { region = "sa-west-1" }
  }

  assert {
    condition     = length(output.missing_rules) > 0 && length(setintersection(output.missing_rules, keys(aws_config_config_rule.catalog))) == 0
    error_message = "Rules that AWS does not have in this Region must stay off."
  }
}

run "every_feature" {
  command   = apply
  state_key = "all"

  variables {
    bucket_prefix     = "config"
    changes_topic_arn = "arn:aws:sns:eu-west-1:111122223333:alerts"
    retention_days    = 365
    recording         = { record = "all_except", resource_types = ["AWS::EC2::NetworkInterface"], every = "day", change_types = ["AWS::S3::Bucket"], snapshot_every_hours = 6 }
    resources         = { sqs = {} }
    rules = {
      guard    = { policy = "rule a { true }", resource_types = ["AWS::S3::Bucket"], debug_logs = true, before_deploy = true }
      function = { lambda_function_arn = "arn:aws:lambda:eu-west-1:111122223333:function:check", every_hours = 6, tag_key = "Team", tag_value = "shop" }
      managed  = { managed_rule = "CLOUDFORMATION_TERMINATION_PROTECTION_CHECK", every_hours = 24, parameters = { a = "b" } }
    }
    remediations = {
      sqs-queue-no-public-access = { document = "AWS-PublishSNSNotification", automatic = true, role_arn = "arn:aws:iam::111122223333:role/repair", resource_parameter = "Queue", parameters = { A = "1" }, list_parameters = { B = ["2", "3"] } }
      guard                      = { document = "my-runbook" }
    }
    conformance_packs              = { cis = { template = "Resources: {}", parameters = { A = "1" } } }
    organization_rules             = { managed = { managed_rule = "REQUIRED_TAGS", excluded_accounts = ["444455556666"] }, policy = { policy = "rule a { true }", debug_accounts = ["444455556666"] }, quiet = { policy = "rule a { true }" }, function = { lambda_function_arn = "arn:aws:lambda:eu-west-1:111122223333:function:check", every_hours = 3 } }
    organization_conformance_packs = { base = { template_s3_uri = "s3://packs/base.yaml" } }
    aggregator                     = { organization = true }
    allow_aggregation_by           = { audit = { account_id = "444455556666", region = "eu-west-1" } }
    azure_connectors               = { main = { client_id = "00000000-0000-0000-0000-000000000000", tenant_id = "11111111-1111-1111-1111-111111111111" } }
    alerts                         = { ops = { sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:alerts" }, all = { sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:alerts", events = ["compliant"], enabled = false } }
  }

  assert {
    condition     = !aws_config_configuration_recorder.this[0].recording_group[0].all_supported && aws_config_configuration_recorder.this[0].recording_group[0].recording_strategy[0].use_only == "EXCLUSION_BY_RESOURCE_TYPES" && length(aws_config_configuration_recorder.this[0].recording_group[0].exclusion_by_resource_types) == 1 && aws_config_configuration_recorder.this[0].recording_mode[0].recording_frequency == "DAILY" && aws_config_configuration_recorder.this[0].recording_mode[0].recording_mode_override[0].recording_frequency == "CONTINUOUS"
    error_message = "Recording must have its exceptions."
  }

  assert {
    condition     = aws_config_config_rule.own["guard"].source[0].owner == "CUSTOM_POLICY" && length(aws_config_config_rule.own["guard"].source[0].source_detail) == 2 && aws_config_config_rule.own["function"].source[0].owner == "CUSTOM_LAMBDA" && length(aws_config_config_rule.own["function"].source[0].source_detail) == 3 && aws_config_config_rule.own["managed"].maximum_execution_frequency == "TwentyFour_Hours" && aws_config_config_rule.own["function"].scope[0].tag_key == "Team" && keys(aws_lambda_permission.config) == ["function"]
    error_message = "Each kind of rule must have its source."
  }

  assert {
    condition     = aws_config_remediation_configuration.this["sqs-queue-no-public-access"].automatic && length(aws_config_remediation_configuration.this["sqs-queue-no-public-access"].parameter) == 4 && aws_config_remediation_configuration.this["guard"].config_rule_name == "shop-dev-main-guard" && !aws_config_remediation_configuration.this["guard"].automatic
    error_message = "A repair must belong to its rule, and wait for a click unless told otherwise."
  }

  assert {
    condition     = jsonencode(aws_config_remediation_configuration.this["sqs-queue-no-public-access"].parameter[*].name) == jsonencode(["A", "AutomationAssumeRole", "B", "Queue"])
    error_message = "The parameters must be sorted by name, as the provider reads them, or each plan shows a change."
  }

  assert {
    condition     = length(aws_config_organization_managed_rule.this) + length(aws_config_organization_custom_policy_rule.this) + length(aws_config_organization_custom_rule.this) + length(aws_config_organization_conformance_pack.this) + length(aws_config_conformance_pack.this) == 6 && length(output.organization_rule_arns) == 4
    error_message = "Rules and packs of the organization."
  }

  assert {
    condition     = aws_config_config_rule.own["guard"].evaluation_mode[*].mode == tolist(["DETECTIVE", "PROACTIVE"]) && one(aws_config_config_rule.own["managed"].evaluation_mode[*].mode) == "DETECTIVE" && aws_config_organization_custom_policy_rule.this["policy"].debug_log_delivery_accounts == toset(["444455556666"]) && aws_config_organization_custom_policy_rule.this["quiet"].debug_log_delivery_accounts == null
    error_message = "Only the named rule may answer before a resource exists, and only the named account may write debug logs."
  }

  assert {
    condition     = length(module.aggregator_role) == 1 && aws_config_configuration_aggregator.this[0].organization_aggregation_source[0].all_regions && aws_config_aggregate_authorization.this["audit"].authorized_aws_region == "eu-west-1" && length(output.azure_connector_arns) == 1 && aws_config_retention_configuration.this[0].retention_period_in_days == 365
    error_message = "One view, its permission, Azure and the end of the history."
  }

  assert {
    condition     = aws_cloudwatch_event_rule.alert["all"].state == "DISABLED" && length(jsondecode(aws_cloudwatch_event_rule.alert["ops"].event_pattern)["$or"]) == 2
    error_message = "Two alerts, one paused."
  }
}

run "only_rules" {
  command   = apply
  state_key = "rules"

  variables {
    create_recorder = false
    bucket_name     = null
    kms_key_arn     = null
    resources       = { sns = {} }
  }

  assert {
    condition     = length(aws_config_configuration_recorder.this) + length(aws_config_delivery_channel.this) + length(module.role) == 0 && length(aws_config_config_rule.catalog) > 0 && output.id == null && output.role_arn == null
    error_message = "The recorder of somebody else is used."
  }
}

run "own_role_some_types" {
  command   = apply
  state_key = "role"

  variables {
    role        = { arn = "arn:aws:iam::111122223333:role/config" }
    encryption  = "aws_key"
    kms_key_arn = null
    recording   = { record = "only", resource_types = ["AWS::S3::Bucket"] }
    aggregator  = { account_ids = ["444455556666"], regions = ["eu-west-1"] }
  }

  assert {
    condition     = length(module.role) + length(module.aggregator_role) == 0 && output.role_arn == "arn:aws:iam::111122223333:role/config" && aws_config_configuration_recorder.this[0].recording_group[0].recording_strategy[0].use_only == "INCLUSION_BY_RESOURCE_TYPES" && aws_config_configuration_aggregator.this[0].account_aggregation_source[0].regions == tolist(["eu-west-1"])
    error_message = "Your role, and only buckets."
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
    name = join("", [for index in range(60) : "a"])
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

run "encryption_fails" {
  command = plan

  variables {
    encryption = "none"
  }

  expect_failures = [var.encryption]
}

run "kms_key_arn_fails" {
  command = plan

  variables {
    kms_key_arn = "alias/x"
  }

  expect_failures = [var.kms_key_arn]
}

run "kms_key_missing_fails" {
  command = plan

  variables {
    kms_key_arn = null
  }

  expect_failures = [var.kms_key_arn]
}

run "role_fails" {
  command = plan

  variables {
    role = { arn = "x" }
  }

  expect_failures = [var.role]
}

run "role_and_boundary_fails" {
  command = plan

  variables {
    role                     = { arn = "arn:aws:iam::111122223333:role/a" }
    permissions_boundary_arn = "arn:aws:iam::111122223333:policy/a"
  }

  expect_failures = [var.role]
}

run "managed_policy_arns_fails" {
  command = plan

  variables {
    managed_policy_arns = ["x"]
  }

  expect_failures = [var.managed_policy_arns]
}

run "permissions_boundary_arn_fails" {
  command = plan

  variables {
    permissions_boundary_arn = "x"
  }

  expect_failures = [var.permissions_boundary_arn]
}

run "alerts_key_fails" {
  command = plan

  variables {
    alerts = { X = { sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:alerts" } }
  }

  expect_failures = [var.alerts]
}

run "alerts_topic_fails" {
  command = plan

  variables {
    alerts = { a = { sns_topic_arn = "x" } }
  }

  expect_failures = [var.alerts]
}

run "alerts_event_fails" {
  command = plan

  variables {
    alerts = { a = { sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:alerts", events = ["x"] } }
  }

  expect_failures = [var.alerts]
}

run "bucket_name_fails" {
  command = plan

  variables {
    bucket_name = "A"
  }

  expect_failures = [var.bucket_name]
}

run "bucket_missing_fails" {
  command = plan

  variables {
    bucket_name = null
  }

  expect_failures = [var.bucket_name]
}

run "bucket_prefix_fails" {
  command = plan

  variables {
    bucket_prefix = "a/"
  }

  expect_failures = [var.bucket_prefix]
}

run "changes_topic_arn_fails" {
  command = plan

  variables {
    changes_topic_arn = "x"
  }

  expect_failures = [var.changes_topic_arn]
}

run "recording_types_fails" {
  command = plan

  variables {
    recording = { record = "only" }
  }

  expect_failures = [var.recording]
}

run "recording_every_fails" {
  command = plan

  variables {
    recording = { change_types = ["AWS::S3::Bucket"] }
  }

  expect_failures = [var.recording]
}

run "recording_type_name_fails" {
  command = plan

  variables {
    recording = { day_types = ["s3"] }
  }

  expect_failures = [var.recording]
}

run "recording_snapshot_fails" {
  command = plan

  variables {
    recording = { snapshot_every_hours = 2 }
  }

  expect_failures = [var.recording]
}

run "retention_days_fails" {
  command = plan

  variables {
    retention_days = 7
  }

  expect_failures = [var.retention_days]
}

run "unknown_service_fails" {
  command = plan

  variables {
    resources = { appmesh = {} }
  }

  expect_failures = [var.resources]
}

run "unknown_rule_fails" {
  command = plan

  variables {
    resources = { s3 = { disabled_rules = ["rds-multi-az-support"] } }
  }

  expect_failures = [var.resources]
}

run "rule_key_fails" {
  command = plan

  variables {
    rules = { A = { managed_rule = "A_B" } }
  }

  expect_failures = [var.rules]
}

run "rule_two_sources_fails" {
  command = plan

  variables {
    rules = { a = { managed_rule = "A_B", policy = "x" } }
  }

  expect_failures = [var.rules]
}

run "rule_identifier_fails" {
  command = plan

  variables {
    rules = { a = { managed_rule = "a-b" } }
  }

  expect_failures = [var.rules]
}

run "rule_hours_fails" {
  command = plan

  variables {
    rules = { a = { policy = "x", every_hours = 3 } }
  }

  expect_failures = [var.rules]
}

run "rule_scope_fails" {
  command = plan

  variables {
    rules = { a = { policy = "x", tag_value = "x" } }
  }

  expect_failures = [var.rules]
}

run "rule_description_fails" {
  command = plan

  variables {
    rules = { a = { policy = "x", description = join("", [for index in range(257) : "a"]) } }
  }

  expect_failures = [var.rules]
}

run "rule_twice_fails" {
  command = plan

  variables {
    resources = { sqs = {} }
    rules     = { sqs-queue-dlq-check = { policy = "x" } }
  }

  expect_failures = [aws_config_config_rule.catalog]
}

run "remediation_role_fails" {
  command = plan

  variables {
    rules        = { a = { policy = "x" } }
    remediations = { a = { document = "abc", automatic = true } }
  }

  expect_failures = [var.remediations]
}

run "remediation_numbers_fails" {
  command = plan

  variables {
    rules        = { a = { policy = "x" } }
    remediations = { a = { document = "abc", attempts = 0 } }
  }

  expect_failures = [var.remediations]
}

run "remediation_parameters" {
  command = plan

  variables {
    resources = { s3 = {} }
    remediations = {
      s3-bucket-level-public-access-prohibited = {
        document           = "AWSConfigRemediation-ConfigureS3BucketPublicAccessBlock"
        role_arn           = "arn:aws:iam::111122223333:role/repair"
        resource_parameter = "BucketName"
        parameters         = { BlockPublicAcls = "true", RestrictPublicBuckets = "true" }
        list_parameters    = { One = ["a"], Two = ["a", "b"] }
      }
    }
  }

  assert {
    condition     = jsonencode(aws_config_remediation_configuration.this["s3-bucket-level-public-access-prohibited"].parameter[*].name) == jsonencode(["AutomationAssumeRole", "BlockPublicAcls", "BucketName", "One", "RestrictPublicBuckets", "Two"])
    error_message = "The parameters must be sorted by name."
  }

  assert {
    condition     = aws_config_remediation_configuration.this["s3-bucket-level-public-access-prohibited"].parameter[2].resource_value == "RESOURCE_ID" && aws_config_remediation_configuration.this["s3-bucket-level-public-access-prohibited"].parameter[1].static_value == "true" && aws_config_remediation_configuration.this["s3-bucket-level-public-access-prohibited"].parameter[3].static_value == "a" && jsonencode(aws_config_remediation_configuration.this["s3-bucket-level-public-access-prohibited"].parameter[5].static_values) == jsonencode(["a", "b"])
    error_message = "Each parameter must keep its value. A list with one value must be sent as the provider reads it back."
  }
}

run "remediation_name_of_64" {
  command = plan

  variables {
    name         = "n"
    rules        = { (join("", [for index in range(53) : "a"])) = { policy = "x" } }
    remediations = { (join("", [for index in range(53) : "a"])) = { document = "abc" } }
  }

  assert {
    condition     = length(one(values(aws_config_remediation_configuration.this)).config_rule_name) == 64
    error_message = "A rule with 64 characters can have a repair."
  }
}

run "remediation_name_over_64_fails" {
  command = plan

  variables {
    name         = "n"
    rules        = { (join("", [for index in range(54) : "a"])) = { policy = "x" } }
    remediations = { (join("", [for index in range(54) : "a"])) = { document = "abc" } }
  }

  expect_failures = [aws_config_remediation_configuration.this]
}

run "organization_rule_name_of_64" {
  command = plan

  variables {
    organization_rules = { (join("", [for index in range(50) : "a"])) = { policy = "x" } }
  }

  assert {
    condition     = length(one(values(aws_config_organization_custom_policy_rule.this)).name) == 64
    error_message = "A rule of the organization can have 64 characters."
  }
}

run "organization_rule_name_over_64_fails" {
  command = plan

  variables {
    organization_rules = { (join("", [for index in range(51) : "a"])) = { policy = "x" } }
  }

  expect_failures = [var.organization_rules]
}

run "catalog_descriptions" {
  command = plan

  assert {
    condition     = length(flatten([for rules in values(local.catalog.groups) : [for rule, spec in rules : rule if startswith(spec.description, "Important")]])) == 0
    error_message = "A description must say what the rule checks, not repeat a note of the AWS page."
  }
}

run "remediation_unknown_fails" {
  command = plan

  variables {
    remediations = { a = { document = "abc" } }
  }

  expect_failures = [aws_config_remediation_configuration.this]
}

run "pack_template_fails" {
  command = plan

  variables {
    conformance_packs = { a = {} }
  }

  expect_failures = [var.conformance_packs]
}

run "pack_uri_fails" {
  command = plan

  variables {
    conformance_packs = { a = { template_s3_uri = "x" } }
  }

  expect_failures = [var.conformance_packs]
}

run "organization_rule_key_fails" {
  command = plan

  variables {
    organization_rules = { A = { policy = "x" } }
  }

  expect_failures = [var.organization_rules]
}

run "organization_rule_source_fails" {
  command = plan

  variables {
    organization_rules = { a = {} }
  }

  expect_failures = [var.organization_rules]
}

run "organization_rule_identifier_fails" {
  command = plan

  variables {
    organization_rules = { a = { managed_rule = "x" } }
  }

  expect_failures = [var.organization_rules]
}

run "organization_rule_hours_fails" {
  command = plan

  variables {
    organization_rules = { a = { managed_rule = "A_B", every_hours = 2 } }
  }

  expect_failures = [var.organization_rules]
}

run "organization_rule_scope_fails" {
  command = plan

  variables {
    organization_rules = { a = { policy = "x", resource_id = "x" } }
  }

  expect_failures = [var.organization_rules]
}

run "organization_rule_description_fails" {
  command = plan

  variables {
    organization_rules = { a = { policy = "x", description = join("", [for index in range(257) : "a"]) } }
  }

  expect_failures = [var.organization_rules]
}

run "organization_rule_accounts_fails" {
  command = plan

  variables {
    organization_rules = { a = { policy = "x", excluded_accounts = ["1"] } }
  }

  expect_failures = [var.organization_rules]
}

run "organization_pack_template_fails" {
  command = plan

  variables {
    organization_conformance_packs = { a = {} }
  }

  expect_failures = [var.organization_conformance_packs]
}

run "organization_pack_bucket_fails" {
  command = plan

  variables {
    organization_conformance_packs = { a = { template = "x", bucket_name = "packs" } }
  }

  expect_failures = [var.organization_conformance_packs]
}

run "aggregator_fails" {
  command = plan

  variables {
    aggregator = {}
  }

  expect_failures = [var.aggregator]
}

run "allow_aggregation_by_fails" {
  command = plan

  variables {
    allow_aggregation_by = { a = { account_id = "1", region = "eu-west-1" } }
  }

  expect_failures = [var.allow_aggregation_by]
}

run "azure_connectors_fails" {
  command = plan

  variables {
    azure_connectors = { a = { client_id = "x", tenant_id = "x" } }
  }

  expect_failures = [var.azure_connectors]
}

run "alert_with_one_event" {
  command = plan

  variables {
    alerts = { one = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts", events = ["delivery_failed"] } }
  }

  assert {
    condition     = !can(jsondecode(aws_cloudwatch_event_rule.alert["one"].event_pattern)["$or"]) && jsondecode(aws_cloudwatch_event_rule.alert["one"].event_pattern).source[0] == "aws.config" && jsondecode(aws_cloudwatch_event_rule.alert["one"].event_pattern)["detail-type"][0] == "Config Configuration Snapshot Delivery Status"
    error_message = "EventBridge ignores $or with one entry, so one event stands alone."
  }
}

run "debug_accounts_without_policy_fails" {
  command = plan

  variables {
    organization_rules = { a = { managed_rule = "REQUIRED_TAGS", debug_accounts = ["444455556666"] } }
  }

  expect_failures = [var.organization_rules]
}

run "debug_account_id_fails" {
  command = plan

  variables {
    organization_rules = { a = { policy = "x", debug_accounts = ["x"] } }
  }

  expect_failures = [var.organization_rules]
}
