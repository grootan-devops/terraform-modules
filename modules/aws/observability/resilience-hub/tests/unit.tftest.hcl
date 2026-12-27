mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_region" {
    defaults = { region = "eu-west-1" }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws", dns_suffix = "amazonaws.com" }
  }

  mock_data "aws_iam_policy_document" {
    defaults = { json = "{}" }
  }

  mock_data "aws_kms_key" {
    defaults = {
      arn            = "arn:aws:kms:eu-west-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/mocked" }
  }

  mock_resource "aws_resiliencehubv2_policy" {
    defaults = { arn = "arn:aws:resiliencehub:eu-west-1:111122223333:policy/p:1" }
  }

  mock_resource "aws_resiliencehubv2_system" {
    defaults = { arn = "arn:aws:resiliencehub:eu-west-1:111122223333:system/s:1" }
  }

  mock_resource "aws_resiliencehubv2_service" {
    defaults = { arn = "arn:aws:resiliencehub:eu-west-1:111122223333:service/s:1" }
  }

  mock_resource "aws_resiliencehubv2_user_journey" {
    defaults = { user_journey_id = "journey-1" }
  }

  mock_resource "aws_fis_experiment_template" {
    defaults = { id = "EXT123AbCdEfGhIjK" }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = { arn = "arn:aws:logs:eu-west-1:111122223333:log-group:/aws/vendedlogs/fis/shop-dev-rh/failure-tests" }
  }

  mock_resource "aws_cloudwatch_event_rule" {
    defaults = { arn = "arn:aws:events:eu-west-1:111122223333:rule/mocked" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:eu-west-1:111122223333:alarm:mocked" }
  }
}

variables {
  application = "shop"
  environment = "dev"
  name        = "rh"
}

run "defaults" {
  command = plan

  assert {
    condition     = length(aws_resiliencehubv2_policy.this) + length(aws_resiliencehubv2_system.this) + length(aws_resiliencehubv2_user_journey.this) + length(aws_resiliencehubv2_service.this) + length(aws_resiliencehubv2_service_function.this) + length(aws_resiliencehubv2_assertion.this) + length(aws_resiliencehubv2_input_source.this) + length(module.role) + length(aws_fis_experiment_template.this) + length(aws_fis_target_account_configuration.this) + length(module.failure_test_role) + length(module.failure_test_logs) == 0
    error_message = "Nothing may exist by default, and no key is needed."
  }

  assert {
    condition     = length(output.policy_arns) + length(output.system_arns) + length(output.service_arns) + length(output.role_arns) + length(output.alarm_arns) == 0
    error_message = "Outputs must be empty."
  }
}

run "null_inputs" {
  command = plan

  variables {
    policies   = null
    systems    = null
    services   = null
    alarms     = null
    tags       = null
    encryption = null
  }

  assert {
    condition     = length(aws_resiliencehubv2_policy.this) + length(aws_resiliencehubv2_system.this) + length(aws_resiliencehubv2_user_journey.this) + length(aws_resiliencehubv2_service.this) + length(aws_resiliencehubv2_service_function.this) + length(aws_resiliencehubv2_assertion.this) + length(aws_resiliencehubv2_input_source.this) + length(module.role) == 0
    error_message = "null must behave as not set."
  }
}

run "policy_one_part" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
    policies    = { p = { availability_target = 99.9 } }
  }

  assert {
    condition     = aws_resiliencehubv2_policy.this["p"].name == "shop-dev-rh-p" && aws_resiliencehubv2_policy.this["p"].kms_key_id == "arn:aws:kms:eu-west-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab" && !aws_resiliencehubv2_policy.this["p"].sharing_enabled && aws_resiliencehubv2_policy.this["p"].availability_slo[0].target == 99.9 && length(aws_resiliencehubv2_policy.this["p"].multi_az) + length(aws_resiliencehubv2_policy.this["p"].multi_region) + length(aws_resiliencehubv2_policy.this["p"].data_recovery) == 0 && aws_resiliencehubv2_policy.this["p"].tags["Name"] == "shop-dev-rh-p" && aws_resiliencehubv2_policy.this["p"].tags["ManagedBy"] == "Terraform"
    error_message = "Only this part may be set, with your key."
  }
}

run "policy_every_part" {
  command = apply

  variables {
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
    tags        = { Team = "sre", Name = "x" }
    policies = {
      p = {
        description             = "Tier 1"
        availability_target     = 99.99
        minutes_between_backups = 60
        multi_az                = { approach = "ACTIVE_ACTIVE", rpo_minutes = 0, rto_minutes = 5 }
        multi_region            = { approach = "PILOT_LIGHT", rpo_minutes = 15, rto_minutes = 60 }
        share_with_organization = true
      }
    }
  }

  assert {
    condition     = aws_resiliencehubv2_policy.this["p"].description == "Tier 1" && aws_resiliencehubv2_policy.this["p"].sharing_enabled && aws_resiliencehubv2_policy.this["p"].data_recovery[0].time_between_backups_in_minutes == 60 && aws_resiliencehubv2_policy.this["p"].multi_az[0].disaster_recovery_approach == "ACTIVE_ACTIVE" && aws_resiliencehubv2_policy.this["p"].multi_az[0].rpo_in_minutes == 0 && aws_resiliencehubv2_policy.this["p"].multi_az[0].rto_in_minutes == 5 && aws_resiliencehubv2_policy.this["p"].multi_region[0].disaster_recovery_approach == "PILOT_LIGHT" && aws_resiliencehubv2_policy.this["p"].multi_region[0].rpo_in_minutes == 15 && aws_resiliencehubv2_policy.this["p"].multi_region[0].rto_in_minutes == 60 && aws_resiliencehubv2_policy.this["p"].tags["Team"] == "sre" && output.policy_arns["p"] == "arn:aws:resiliencehub:eu-west-1:111122223333:policy/p:1"
    error_message = "Every field must be passed."
  }
}

run "aws_key" {
  command = plan

  variables {
    encryption = "aws_key"
    policies   = { p = { minutes_between_backups = 1 } }
    systems    = { s = {} }
    services   = { api = { regions = ["eu-west-1"] } }
  }

  assert {
    condition     = length(data.aws_kms_key.this) == 0 && aws_resiliencehubv2_policy.this["p"].kms_key_id == null && aws_resiliencehubv2_system.this["s"].kms_key_id == null && aws_resiliencehubv2_service.this["api"].kms_key_id == null
    error_message = "No key may be sent."
  }
}

run "systems" {
  command = apply

  variables {
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
    policies    = { p = { availability_target = 99.9 } }
    systems     = { shop = { description = "Web shop", share_with_other_accounts = true, user_journeys = { "path-to-purchase" = { description = "Buy", policy = "p" }, Search = {}, Return = { policy = "arn:aws:resiliencehub:eu-west-1:111122223333:policy/other:2" } } } }
  }

  assert {
    condition     = aws_resiliencehubv2_system.this["shop"].name == "shop-dev-rh-shop" && aws_resiliencehubv2_system.this["shop"].description == "Web shop" && aws_resiliencehubv2_system.this["shop"].sharing_enabled && aws_resiliencehubv2_system.this["shop"].kms_key_id == "arn:aws:kms:eu-west-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab" && aws_resiliencehubv2_system.this["shop"].tags["Name"] == "shop-dev-rh-shop"
    error_message = "The system must have every field."
  }

  assert {
    condition     = aws_resiliencehubv2_user_journey.this["shop/path-to-purchase"].policy_arn == "arn:aws:resiliencehub:eu-west-1:111122223333:policy/p:1" && aws_resiliencehubv2_user_journey.this["shop/path-to-purchase"].name == "path-to-purchase" && aws_resiliencehubv2_user_journey.this["shop/path-to-purchase"].description == "Buy" && aws_resiliencehubv2_user_journey.this["shop/path-to-purchase"].system_arn == output.system_arns["shop"] && aws_resiliencehubv2_user_journey.this["shop/Search"].policy_arn == null && aws_resiliencehubv2_user_journey.this["shop/Return"].policy_arn == "arn:aws:resiliencehub:eu-west-1:111122223333:policy/other:2"
    error_message = "A policy may be a label or an ARN."
  }
}

run "service_defaults" {
  command = apply

  variables {
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
    services    = { api = { regions = ["eu-west-1"] } }
  }

  assert {
    condition     = aws_resiliencehubv2_service.this["api"].name == "shop-dev-rh-api" && aws_resiliencehubv2_service.this["api"].regions == toset(["eu-west-1"]) && aws_resiliencehubv2_service.this["api"].policy_arn == null && aws_resiliencehubv2_service.this["api"].dependency_discovery == "DISABLED" && aws_resiliencehubv2_service.this["api"].kms_key_id == "arn:aws:kms:eu-west-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab" && aws_resiliencehubv2_service.this["api"].tags["Name"] == "shop-dev-rh-api" && length(aws_resiliencehubv2_service.this["api"].associated_system) + length(aws_resiliencehubv2_service.this["api"].permission_model[0].cross_account_role) == 0
    error_message = "What costs extra must be off."
  }

  assert {
    condition     = aws_resiliencehubv2_service.this["api"].permission_model[0].invoker_role_name == "shop-dev-rh-resilience-hub-api-eu-west-1" && keys(output.role_arns) == tolist(["api"])
    error_message = "The module must create the role."
  }

  assert {
    condition     = jsonencode(local.role_statements["api"]) == jsonencode({ WriteMetrics = { actions = ["cloudwatch:PutMetricData"], resources = ["*"], conditions = [{ test = "StringEquals", variable = "cloudwatch:namespace", values = ["ResilienceHub"] }] } })
    error_message = "The role may add only metrics of Resilience Hub."
  }

  assert {
    condition     = jsonencode(local.role_policy_arns) == jsonencode({ api = ["arn:aws:iam::aws:policy/AWSResilienceHubV2AssessmentExecutionPolicy"] })
    error_message = "The role must have only the read policy of AWS for assessments."
  }
}

run "service_every_field" {
  command = apply

  variables {
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
    policies    = { p = { availability_target = 99.9 } }
    systems     = { shop = { description = "Web shop", share_with_other_accounts = true, user_journeys = { "path-to-purchase" = { description = "Buy", policy = "p" }, Search = {}, Return = { policy = "arn:aws:resiliencehub:eu-west-1:111122223333:policy/other:2" } } } }
    services = {
      api = {
        regions     = ["eu-west-1", "eu-central-1"]
        description = "Checkout"
        policy      = "p"
        systems     = { shop = ["path-to-purchase", "Search"] }

        sources = {
          tags    = { tags = { Application = ["shop"], Environment = ["prod", "staging"] } }
          state   = { terraform_state_url = "s3://states/shop/prod.tfstate" }
          state2  = { terraform_state_url = "https://states.s3.eu-west-1.amazonaws.com/shop/net.tfstate" }
          design  = { design_file_url = "s3://designs/shop.md" }
          stack   = { cloudformation_stack_arn = "arn:aws:cloudformation:eu-west-1:111122223333:stack/shop/1" }
          cluster = { eks = { cluster_arn = "arn:aws:eks:eu-west-1:111122223333:cluster/shop", namespaces = ["shop"], match_labels = { app = "api" }, match_expressions = [{ key = "old", operator = "DOES_NOT_EXIST" }, { key = "tier", operator = "IN", values = ["web"] }] } }
          plain   = { eks = { cluster_arn = "arn:aws:eks:eu-west-1:111122223333:cluster/shop", namespaces = ["jobs"] } }
        }

        functions            = { Pay = { description = "Card" }, Mail = { primary = false } }
        assertions           = { traffic = "1000 requests a second" }
        dependency_discovery = true
        source_kms_key_arns  = ["arn:aws:kms:eu-west-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"]
        other_account_roles  = { data = { role_arn = "arn:aws:iam::444455556666:role/rh", external_id = "shop-444455556666" } }
      }
    }
  }

  assert {
    condition     = aws_resiliencehubv2_service.this["api"].description == "Checkout" && aws_resiliencehubv2_service.this["api"].policy_arn == "arn:aws:resiliencehub:eu-west-1:111122223333:policy/p:1" && aws_resiliencehubv2_service.this["api"].dependency_discovery == "ENABLED" && one(aws_resiliencehubv2_service.this["api"].associated_system).system_arn == "arn:aws:resiliencehub:eu-west-1:111122223333:system/s:1" && one(aws_resiliencehubv2_service.this["api"].associated_system).user_journey_ids == toset(["journey-1"])
    error_message = "Every field must be passed."
  }

  assert {
    condition     = aws_resiliencehubv2_service.this["api"].permission_model[0].cross_account_role[0].cross_account_role_arn == "arn:aws:iam::444455556666:role/rh" && aws_resiliencehubv2_service.this["api"].permission_model[0].cross_account_role[0].external_id == "shop-444455556666"
    error_message = "The role of the other account must be passed."
  }

  assert {
    condition     = jsonencode({ for sid, statement in local.role_statements["api"] : sid => { actions = statement.actions, resources = statement.resources } if sid != "WriteMetrics" }) == jsonencode({ ReadSourceFiles = { actions = ["s3:GetObject"], resources = ["arn:aws:s3:::designs/shop.md", "arn:aws:s3:::states/shop/prod.tfstate", "arn:aws:s3:::states/shop/net.tfstate"] }, ListSourceBuckets = { actions = ["s3:ListBucket"], resources = ["arn:aws:s3:::designs", "arn:aws:s3:::states"] }, DecryptSourceFiles = { actions = ["kms:Decrypt"], resources = ["arn:aws:kms:eu-west-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"] }, ReadOtherAccounts = { actions = ["sts:AssumeRole"], resources = ["arn:aws:iam::444455556666:role/rh"] } })
    error_message = "The role may read only these files, with this key, and take only this role."
  }

  assert {
    condition     = { for item in aws_resiliencehubv2_input_source.this["api/tags"].resource_configuration[0].resource_tag : item.key => item.values } == { Application = toset(["shop"]), Environment = toset(["prod", "staging"]) } && aws_resiliencehubv2_input_source.this["api/state"].resource_configuration[0].tf_state_file_url == "s3://states/shop/prod.tfstate" && aws_resiliencehubv2_input_source.this["api/design"].resource_configuration[0].design_file_s3_url == "s3://designs/shop.md" && aws_resiliencehubv2_input_source.this["api/stack"].resource_configuration[0].cfn_stack_arn == "arn:aws:cloudformation:eu-west-1:111122223333:stack/shop/1" && length(aws_resiliencehubv2_input_source.this["api/state"].resource_configuration[0].eks) + length(aws_resiliencehubv2_input_source.this["api/state"].resource_configuration[0].resource_tag) == 0
    error_message = "Each source must have only its own setting."
  }

  assert {
    condition     = aws_resiliencehubv2_input_source.this["api/cluster"].resource_configuration[0].eks[0].cluster_arn == "arn:aws:eks:eu-west-1:111122223333:cluster/shop" && aws_resiliencehubv2_input_source.this["api/cluster"].resource_configuration[0].eks[0].namespaces == toset(["shop"]) && aws_resiliencehubv2_input_source.this["api/cluster"].resource_configuration[0].eks[0].label_selector[0].match_labels == tomap({ app = "api" }) && { for item in aws_resiliencehubv2_input_source.this["api/cluster"].resource_configuration[0].eks[0].label_selector[0].match_expressions : item.key => item.operator } == { old = "DOES_NOT_EXIST", tier = "IN" } && length(aws_resiliencehubv2_input_source.this["api/plain"].resource_configuration[0].eks[0].label_selector) == 0
    error_message = "The labels must narrow the cluster only when set."
  }

  assert {
    condition     = [for item in aws_resiliencehubv2_input_source.this["api/cluster"].resource_configuration[0].eks[0].label_selector[0].match_expressions : item.values == null ? "none" : join(",", item.values)] == ["none", "web"]
    error_message = "Values must be passed, and left out when there are none."
  }

  assert {
    condition     = aws_resiliencehubv2_service_function.this["api/Pay"].criticality == "PRIMARY" && aws_resiliencehubv2_service_function.this["api/Pay"].description == "Card" && aws_resiliencehubv2_service_function.this["api/Mail"].criticality == "SUPPLEMENTAL" && aws_resiliencehubv2_service_function.this["api/Mail"].name == "Mail" && aws_resiliencehubv2_assertion.this["api/traffic"].text == "1000 requests a second" && aws_resiliencehubv2_assertion.this["api/traffic"].service_arn == output.service_arns["api"]
    error_message = "Functions and facts must belong to the service."
  }
}

run "own_role" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
    services    = { api = { regions = ["eu-west-1"], role_name = "team/rh" } }
  }

  assert {
    condition     = aws_resiliencehubv2_service.this["api"].permission_model[0].invoker_role_name == "team/rh" && length(module.role) == 0
    error_message = "No role may be created."
  }
}

run "on" {
  state_key = "onoff"
  command   = apply

  variables {
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
    policies    = { p = { availability_target = 99.9 } }
    systems     = { shop = { description = "Web shop", share_with_other_accounts = true, user_journeys = { "path-to-purchase" = { description = "Buy", policy = "p" }, Search = {}, Return = { policy = "arn:aws:resiliencehub:eu-west-1:111122223333:policy/other:2" } } } }
    services = {
      api = {
        regions     = ["eu-west-1", "eu-central-1"]
        description = "Checkout"
        policy      = "p"
        systems     = { shop = ["path-to-purchase", "Search"] }

        sources = {
          tags    = { tags = { Application = ["shop"], Environment = ["prod", "staging"] } }
          state   = { terraform_state_url = "s3://states/shop/prod.tfstate" }
          state2  = { terraform_state_url = "https://states.s3.eu-west-1.amazonaws.com/shop/net.tfstate" }
          design  = { design_file_url = "s3://designs/shop.md" }
          stack   = { cloudformation_stack_arn = "arn:aws:cloudformation:eu-west-1:111122223333:stack/shop/1" }
          cluster = { eks = { cluster_arn = "arn:aws:eks:eu-west-1:111122223333:cluster/shop", namespaces = ["shop"], match_labels = { app = "api" }, match_expressions = [{ key = "old", operator = "DOES_NOT_EXIST" }, { key = "tier", operator = "IN", values = ["web"] }] } }
          plain   = { eks = { cluster_arn = "arn:aws:eks:eu-west-1:111122223333:cluster/shop", namespaces = ["jobs"] } }
        }

        functions            = { Pay = { description = "Card" }, Mail = { primary = false } }
        assertions           = { traffic = "1000 requests a second" }
        dependency_discovery = true
        source_kms_key_arns  = ["arn:aws:kms:eu-west-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"]
        other_account_roles  = { data = { role_arn = "arn:aws:iam::444455556666:role/rh", external_id = "shop-444455556666" } }
      }
    }
  }

  assert {
    condition     = length(aws_resiliencehubv2_input_source.this) == 7
    error_message = "Everything must exist."
  }
}

run "off" {
  state_key = "onoff"
  command   = apply

  variables {
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
    services    = { api = { regions = ["eu-west-1"] } }
  }

  assert {
    condition     = length(aws_resiliencehubv2_policy.this) + length(aws_resiliencehubv2_system.this) + length(aws_resiliencehubv2_user_journey.this) + length(aws_resiliencehubv2_service_function.this) + length(aws_resiliencehubv2_assertion.this) + length(aws_resiliencehubv2_input_source.this) == 0
    error_message = "The extra parts must go, and the service stay."
  }
}

run "null_fields" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
    policies    = { p = { description = null, availability_target = 99.9, minutes_between_backups = null, multi_az = null, multi_region = null, share_with_organization = null } }
    systems     = { s = { description = null, share_with_other_accounts = null, user_journeys = null } }
    services    = { api = { regions = ["eu-west-1"], description = null, policy = null, systems = null, sources = null, functions = null, assertions = null, dependency_discovery = null, role_name = null, source_kms_key_arns = null, other_account_roles = null } }
  }

  assert {
    condition     = aws_resiliencehubv2_service.this["api"].dependency_discovery == "DISABLED" && length(module.role) == 1
    error_message = "null must behave as not set."
  }
}

run "limits" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
    name        = join("", [for n in range(48) : "a"])
    policies    = { p = { description = format("%0615d", 1), minutes_between_backups = 1 } }
    systems     = { s = { description = format("%0500d", 1), user_journeys = { for n in range(20) : "j${n}" => {} } } }
    services    = { a = { regions = ["eu-west-1", "eu-west-2", "eu-west-3", "eu-north-1", "eu-central-1"], assertions = { for n in range(20) : "a${n}" => format("%01000d", 1) }, functions = { for n in range(20) : "f${n}" => {} } } }
  }

  assert {
    condition     = length(aws_resiliencehubv2_service.this["a"].name) <= 60 && length(aws_resiliencehubv2_assertion.this) == 20 && length(aws_resiliencehubv2_user_journey.this) == 20
    error_message = "The highest accepted values must work."
  }
}

run "alarms_off" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
    policies    = { p = { availability_target = 99.9, multi_az = { approach = "ACTIVE_ACTIVE" } }, r = { multi_region = { approach = "PILOT_LIGHT" } } }
    services    = { api = { regions = ["eu-west-1"], policy = "p" }, dr = { regions = ["eu-west-1"], policy = "r" }, ext = { regions = ["eu-west-1"], policy = "arn:aws:resiliencehub:eu-west-1:111122223333:policy/x:1" }, none = { regions = ["eu-west-1"] } }
  }

  assert {
    condition     = length(local.alarms) == 0
    error_message = "Alarms must be off by default."
  }
}

run "alarms_on" {
  command = apply

  variables {
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
    policies    = { p = { availability_target = 99.9, multi_az = { approach = "ACTIVE_ACTIVE" } }, r = { multi_region = { approach = "PILOT_LIGHT" } } }
    services    = { api = { regions = ["eu-west-1"], policy = "p" }, dr = { regions = ["eu-west-1"], policy = "r" }, ext = { regions = ["eu-west-1"], policy = "arn:aws:resiliencehub:eu-west-1:111122223333:policy/x:1" }, none = { regions = ["eu-west-1"] } }
    alarms      = { create = true, sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:alerts" }
  }

  assert {
    condition     = join(",", keys(output.alarm_arns)) == "api_availability,api_multi_az,dr_multi_region,ext_availability,ext_multi_az,ext_multi_region"
    error_message = "There must be an alarm for each part of each policy."
  }

  assert {
    condition     = local.alarms["api_multi_az"].dimensions == { Service = "shop-dev-rh-api", PolicyComponent = "MultiAzRtoRpo" } && local.alarms["api_availability"].dimensions.PolicyComponent == "AvailabilitySlo" && local.alarms["dr_multi_region"].dimensions.PolicyComponent == "MultiRegionRtoRpo" && alltrue([for alarm in values(local.alarms) : alarm.namespace == "ResilienceHub" && alarm.metric_name == "PolicyAchievable" && alarm.statistic == "Minimum" && alarm.period == 86400 && alarm.threshold == 1 && alarm.comparison_operator == "LessThanThreshold" && alarm.treat_missing_data == "notBreaching"])
    error_message = "The alarms must be as AWS describes them."
  }
}

run "alarms_disabled" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
    policies    = { p = { availability_target = 99.9, multi_az = { approach = "ACTIVE_ACTIVE" } }, r = { multi_region = { approach = "PILOT_LIGHT" } } }
    services    = { api = { regions = ["eu-west-1"], policy = "p" }, dr = { regions = ["eu-west-1"], policy = "r" }, ext = { regions = ["eu-west-1"], policy = "arn:aws:resiliencehub:eu-west-1:111122223333:policy/x:1" }, none = { regions = ["eu-west-1"] } }
    alarms      = { create = true, disabled = ["ext_multi_az"] }
  }

  assert {
    condition     = length(local.alarms) == 5 && !contains(keys(local.alarms), "ext_multi_az")
    error_message = "Only this alarm may go."
  }
}

run "rejects_application" {
  command = plan

  variables {
    application = "a b"
  }

  expect_failures = [var.application]
}

run "rejects_environment" {
  command = plan

  variables {
    environment = "production"
  }

  expect_failures = [var.environment]
}

run "rejects_name" {
  command = plan

  variables {
    name = "a b"
  }

  expect_failures = [var.name]
}

run "rejects_long_name" {
  command = plan

  variables {
    application = "shop"
    environment = "dev"
    name        = join("", [for n in range(49) : "a"])
  }

  expect_failures = [var.name]
}

run "rejects_many_tags" {
  command = plan

  variables {
    tags = { for n in range(47) : "k${n}" => "v" }
  }

  expect_failures = [var.tags]
}

run "rejects_tag_key" {
  command = plan

  variables {
    tags = { "a*b" = "v" }
  }

  expect_failures = [var.tags]
}

run "rejects_aws_tag" {
  command = plan

  variables {
    tags = { "AWS:x" = "v" }
  }

  expect_failures = [var.tags]
}

run "rejects_encryption" {
  command = plan

  variables {
    encryption = "off"
  }

  expect_failures = [var.encryption]
}

run "rejects_key_alias" {
  command = plan

  variables {
    kms_key_arn = "alias/x"
  }

  expect_failures = [var.kms_key_arn]
}

run "rejects_key_missing" {
  command = plan

  variables {
    policies = { p = { availability_target = 99.9 } }
  }

  expect_failures = [var.kms_key_arn]
}

run "rejects_key_with_aws_key" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
    encryption  = "aws_key"
  }

  expect_failures = [var.kms_key_arn]
}

run "rejects_key_disabled" {
  command = plan

  override_data {
    target = data.aws_kms_key.this[0]
    values = { arn = "arn:aws:kms:eu-west-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab", key_state = "Disabled", enabled = false, key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_usage = "ENCRYPT_DECRYPT", aws_account_id = "111122223333" }
  }

  variables {
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
    policies    = { p = { availability_target = 99.9 } }
  }

  expect_failures = [data.aws_kms_key.this[0]]
}

run "rejects_key_aws_managed" {
  command = plan

  override_data {
    target = data.aws_kms_key.this[0]
    values = { arn = "arn:aws:kms:eu-west-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab", key_state = "Enabled", enabled = true, key_manager = "AWS", key_spec = "SYMMETRIC_DEFAULT", key_usage = "ENCRYPT_DECRYPT", aws_account_id = "111122223333" }
  }

  variables {
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
    policies    = { p = { availability_target = 99.9 } }
  }

  expect_failures = [data.aws_kms_key.this[0]]
}

run "rejects_key_asymmetric" {
  command = plan

  override_data {
    target = data.aws_kms_key.this[0]
    values = { arn = "arn:aws:kms:eu-west-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab", key_state = "Enabled", enabled = true, key_manager = "CUSTOMER", key_spec = "RSA_2048", key_usage = "ENCRYPT_DECRYPT", aws_account_id = "111122223333" }
  }

  variables {
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
    policies    = { p = { availability_target = 99.9 } }
  }

  expect_failures = [data.aws_kms_key.this[0]]
}

run "rejects_key_usage" {
  command = plan

  override_data {
    target = data.aws_kms_key.this[0]
    values = { arn = "arn:aws:kms:eu-west-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab", key_state = "Enabled", enabled = true, key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_usage = "SIGN_VERIFY", aws_account_id = "111122223333" }
  }

  variables {
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
    policies    = { p = { availability_target = 99.9 } }
  }

  expect_failures = [data.aws_kms_key.this[0]]
}

run "rejects_key_other_account" {
  command = plan

  override_data {
    target = data.aws_kms_key.this[0]
    values = { arn = "arn:aws:kms:eu-west-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab", key_state = "Enabled", enabled = true, key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_usage = "ENCRYPT_DECRYPT", aws_account_id = "444455556666" }
  }

  variables {
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
    policies    = { p = { availability_target = 99.9 } }
  }

  expect_failures = [data.aws_kms_key.this[0]]
}

run "rejects_key_other_region" {
  command = plan

  override_data {
    target = data.aws_kms_key.this[0]
    values = { arn = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab", key_state = "Enabled", enabled = true, key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_usage = "ENCRYPT_DECRYPT", aws_account_id = "111122223333" }
  }

  variables {
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
    policies    = { p = { availability_target = 99.9 } }
  }

  expect_failures = [data.aws_kms_key.this[0]]
}

run "rejects_policy_key" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
    policies    = { P = { availability_target = 99.9 } }
  }

  expect_failures = [var.policies]
}

run "rejects_policy_null" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
    policies    = { p = null }
  }

  expect_failures = [var.policies]
}

run "rejects_policy_long_name" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
    name        = join("", [for n in range(48) : "a"])
    policies    = { pab = { availability_target = 99.9 } }
  }

  expect_failures = [var.policies]
}

run "rejects_policy_empty" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
    policies    = { p = {} }
  }

  expect_failures = [var.policies]
}

run "rejects_policy_target" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
    policies    = { p = { availability_target = 99 } }
  }

  expect_failures = [var.policies]
}

run "rejects_policy_backups" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
    policies    = { p = { minutes_between_backups = 0 } }
  }

  expect_failures = [var.policies]
}

run "rejects_policy_approach" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
    policies    = { p = { multi_az = { approach = "FAST" } } }
  }

  expect_failures = [var.policies]
}

run "rejects_policy_minutes" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
    policies    = { p = { multi_az = { approach = "PILOT_LIGHT", rpo_minutes = 1.5 } } }
  }

  expect_failures = [var.policies]
}

run "rejects_policy_region_approach" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
    policies    = { p = { multi_region = { approach = "FAST" } } }
  }

  expect_failures = [var.policies]
}

run "rejects_policy_region_minutes" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
    policies    = { p = { multi_region = { approach = "PILOT_LIGHT", rto_minutes = -1 } } }
  }

  expect_failures = [var.policies]
}

run "rejects_policy_description" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
    policies    = { p = { availability_target = 99.9, description = format("%0616d", 1) } }
  }

  expect_failures = [var.policies]
}

run "rejects_system_key" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
    systems     = { S = {} }
  }

  expect_failures = [var.systems]
}

run "rejects_system_null" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
    systems     = { s = null }
  }

  expect_failures = [var.systems]
}

run "rejects_system_long_name" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
    name        = join("", [for n in range(48) : "a"])
    systems     = { sab = {} }
  }

  expect_failures = [var.systems]
}

run "rejects_system_description" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
    systems     = { s = { description = format("%0501d", 1) } }
  }

  expect_failures = [var.systems]
}

run "rejects_system_journey_name" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
    systems     = { s = { user_journeys = { "a/b" = {} } } }
  }

  expect_failures = [var.systems]
}

run "rejects_system_many_journeys" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
    systems     = { s = { user_journeys = { for n in range(21) : "j${n}" => {} } } }
  }

  expect_failures = [var.systems]
}

run "rejects_system_journey_description" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
    systems     = { s = { user_journeys = { ab = { description = "" } } } }
  }

  expect_failures = [var.systems]
}

run "rejects_system_journey_policy" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
    systems     = { s = { user_journeys = { ab = { policy = "x" } } } }
  }

  expect_failures = [var.systems]
}

run "rejects_service_key" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
    services    = { API = { regions = ["eu-west-1"] } }
  }

  expect_failures = [var.services]
}

run "rejects_service_null" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
    services    = { api = null }
  }

  expect_failures = [var.services]
}

run "rejects_service_long_name" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
    name        = join("", [for n in range(48) : "a"])
    services    = { abc = { regions = ["eu-west-1"] } }
  }

  expect_failures = [var.services]
}

run "rejects_service_no_region" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
    services    = { api = { regions = [] } }
  }

  expect_failures = [var.services]
}

run "rejects_service_region" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
    services    = { api = { regions = ["Ireland"] } }
  }

  expect_failures = [var.services]
}

run "rejects_service_description" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
    services    = { api = { regions = ["eu-west-1"], description = "" } }
  }

  expect_failures = [var.services]
}

run "rejects_service_policy" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
    services    = { api = { regions = ["eu-west-1"], policy = "x" } }
  }

  expect_failures = [var.services]
}

run "rejects_service_system" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
    services    = { api = { regions = ["eu-west-1"], systems = { x = [] } } }
  }

  expect_failures = [var.services]
}

run "rejects_service_journey" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
    systems     = { s = {} }
    services    = { api = { regions = ["eu-west-1"], systems = { s = ["ab"] } } }
  }

  expect_failures = [var.services]
}

run "service_many_sources" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
    services    = { api = { regions = ["eu-west-1"], sources = { for number in range(21) : "s${number}" => { tags = { App = ["app-${number}"] } } } } }
  }

  assert {
    condition     = length(aws_resiliencehubv2_input_source.this) == 21
    error_message = "AWS can raise the quota of 20 sources."
  }
}

run "rejects_service_empty_source" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
    services    = { api = { regions = ["eu-west-1"], sources = { a = {} } } }
  }

  expect_failures = [var.services]
}

run "rejects_service_two_in_source" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
    services    = { api = { regions = ["eu-west-1"], sources = { a = { tags = { A = ["b"] }, design_file_url = "s3://a/b" } } } }
  }

  expect_failures = [var.services]
}

run "rejects_service_source_url" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
    services    = { api = { regions = ["eu-west-1"], sources = { a = { terraform_state_url = "states/prod" } } } }
  }

  expect_failures = [var.services]
}

run "rejects_service_stack" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
    services    = { api = { regions = ["eu-west-1"], sources = { a = { cloudformation_stack_arn = "shop" } } } }
  }

  expect_failures = [var.services]
}

run "rejects_service_many_tag_values" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
    services    = { api = { regions = ["eu-west-1"], sources = { a = { tags = { A = [for n in range(11) : "v${n}"] } } } } }
  }

  expect_failures = [var.services]
}

run "rejects_service_cluster" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
    services    = { api = { regions = ["eu-west-1"], sources = { a = { eks = { cluster_arn = "c", namespaces = ["a"] } } } } }
  }

  expect_failures = [var.services]
}

run "rejects_service_no_namespace" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
    services    = { api = { regions = ["eu-west-1"], sources = { a = { eks = { cluster_arn = "arn:aws:eks:eu-west-1:111122223333:cluster/c", namespaces = [] } } } } }
  }

  expect_failures = [var.services]
}

run "rejects_service_operator" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
    services    = { api = { regions = ["eu-west-1"], sources = { a = { eks = { cluster_arn = "arn:aws:eks:eu-west-1:111122223333:cluster/c", namespaces = ["a"], match_expressions = [{ key = "k", operator = "LIKE" }] } } } } }
  }

  expect_failures = [var.services]
}

run "rejects_service_in_without_values" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
    services    = { api = { regions = ["eu-west-1"], sources = { a = { eks = { cluster_arn = "arn:aws:eks:eu-west-1:111122223333:cluster/c", namespaces = ["a"], match_expressions = [{ key = "k", operator = "IN" }] } } } } }
  }

  expect_failures = [var.services]
}

run "rejects_service_exists_with_values" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
    services    = { api = { regions = ["eu-west-1"], sources = { a = { eks = { cluster_arn = "arn:aws:eks:eu-west-1:111122223333:cluster/c", namespaces = ["a"], match_expressions = [{ key = "k", operator = "EXISTS", values = ["v"] }] } } } } }
  }

  expect_failures = [var.services]
}

run "rejects_service_function" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
    services    = { api = { regions = ["eu-west-1"], functions = { "a/b" = {} } } }
  }

  expect_failures = [var.services]
}

run "rejects_service_assertion" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
    services    = { api = { regions = ["eu-west-1"], assertions = { a = " " } } }
  }

  expect_failures = [var.services]
}

run "rejects_service_many_assertions" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
    services    = { api = { regions = ["eu-west-1"], assertions = { for n in range(21) : "a${n}" => "b" } } }
  }

  expect_failures = [var.services]
}

run "rejects_service_role_arn" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
    services    = { api = { regions = ["eu-west-1"], role_name = "arn:aws:iam::111122223333:role/x" } }
  }

  expect_failures = [var.services]
}

run "rejects_service_key_with_own_role" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
    services    = { api = { regions = ["eu-west-1"], role_name = "x", source_kms_key_arns = ["arn:aws:kms:eu-west-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"] } }
  }

  expect_failures = [var.services]
}

run "rejects_service_source_key" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
    services    = { api = { regions = ["eu-west-1"], source_kms_key_arns = ["alias/x"] } }
  }

  expect_failures = [var.services]
}

run "rejects_service_other_role" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
    services    = { api = { regions = ["eu-west-1"], other_account_roles = { a = { role_arn = "x", external_id = "ab" } } } }
  }

  expect_failures = [var.services]
}

run "rejects_service_external_id" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
    services    = { api = { regions = ["eu-west-1"], other_account_roles = { a = { role_arn = "arn:aws:iam::444455556666:role/x", external_id = "a" } } } }
  }

  expect_failures = [var.services]
}

run "rejects_alarm_topic" {
  command = plan

  variables {
    alarms = { sns_topic_arn = "x" }
  }

  expect_failures = [var.alarms]
}

run "rejects_alarm_disabled" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
    policies    = { p = { availability_target = 99.9, multi_az = { approach = "ACTIVE_ACTIVE" } }, r = { multi_region = { approach = "PILOT_LIGHT" } } }
    services    = { api = { regions = ["eu-west-1"], policy = "p" }, dr = { regions = ["eu-west-1"], policy = "r" }, ext = { regions = ["eu-west-1"], policy = "arn:aws:resiliencehub:eu-west-1:111122223333:policy/x:1" }, none = { regions = ["eu-west-1"] } }
    alarms      = { disabled = ["none_availability"] }
  }

  expect_failures = [var.alarms]
}

run "role_extended" {
  command = plan

  variables {
    encryption = "aws_key"
    services = {
      api  = { regions = ["eu-west-1"], managed_policy_arns = ["arn:aws:iam::111122223333:policy/extra"], permissions_boundary_arn = "arn:aws:iam::111122223333:policy/limit" }
      jobs = { regions = ["eu-west-1"] }
    }
  }

  assert {
    condition     = jsonencode(local.role_policy_arns) == jsonencode({ api = ["arn:aws:iam::aws:policy/AWSResilienceHubV2AssessmentExecutionPolicy", "arn:aws:iam::111122223333:policy/extra"], jobs = ["arn:aws:iam::aws:policy/AWSResilienceHubV2AssessmentExecutionPolicy"] }) && length(module.role) == 2
    error_message = "Only the role of this service may get the policy."
  }
}

run "rejects_service_policy_name" {
  command = plan

  variables {
    encryption = "aws_key"
    services   = { api = { regions = ["eu-west-1"], managed_policy_arns = ["extra"] } }
  }

  expect_failures = [var.services]
}

run "rejects_service_policy_twice" {
  command = plan

  variables {
    encryption = "aws_key"
    services   = { api = { regions = ["eu-west-1"], managed_policy_arns = ["arn:aws:iam::111122223333:policy/extra", "arn:aws:iam::111122223333:policy/extra"] } }
  }

  expect_failures = [var.services]
}

run "rejects_service_boundary" {
  command = plan

  variables {
    encryption = "aws_key"
    services   = { api = { regions = ["eu-west-1"], permissions_boundary_arn = "limit" } }
  }

  expect_failures = [var.services]
}

run "rejects_service_policy_with_own_role" {
  command = plan

  variables {
    encryption = "aws_key"
    services   = { api = { regions = ["eu-west-1"], role_name = "x", managed_policy_arns = ["arn:aws:iam::111122223333:policy/extra"] } }
  }

  expect_failures = [var.services]
}

run "rejects_service_boundary_with_own_role" {
  command = plan

  variables {
    encryption = "aws_key"
    services   = { api = { regions = ["eu-west-1"], role_name = "x", permissions_boundary_arn = "arn:aws:iam::111122223333:policy/limit" } }
  }

  expect_failures = [var.services]
}

run "tests_every_action" {
  command = apply

  variables {
    encryption = "aws_key"
    failure_tests = {
      group0 = {
        description       = "Group 0"
        stop_alarm_arns   = ["arn:aws:cloudwatch:eu-west-1:111122223333:alarm:errors"]
        lambda_config_arn = "arn:aws:s3:::faults/config/"
        actions = {
          a0  = { id = "aws:arc:start-zonal-autoshift", tags = { App = "shop" }, parameters = { duration = "PT10M", availabilityZoneIdentifier = "10", managedResourceTypes = "10" } }
          a6  = { id = "aws:ec2:asg-insufficient-instance-capacity-error", tags = { App = "shop" }, parameters = { duration = "PT10M", availabilityZoneIdentifiers = "10" } }
          a12 = { id = "aws:ecs:stop-task", tags = { App = "shop" } }
          a18 = { id = "aws:ecs:task-network-packet-loss", tags = { App = "shop" }, parameters = { duration = "PT10M" } }
          a24 = { id = "aws:eks:pod-network-blackhole-port", target_parameters = { clusterIdentifier = "app", namespace = "shop", selectorType = "deploymentName", selectorValue = "api" }, parameters = { duration = "PT10M", protocol = "10", trafficType = "10", port = "10", kubernetesServiceAccount = "10" } }
          a30 = { id = "aws:fis:inject-api-throttle-error", resource_arns = ["arn:aws:iam::111122223333:role/app"], parameters = { duration = "PT10M", service = "ec2", percentage = "10", operations = "10" } }
          a36 = { id = "aws:lambda:invocation-error", tags = { App = "shop" }, parameters = { duration = "PT10M", preventExecution = "true" } }
          a42 = { id = "aws:network:transit-gateway-disrupt-cross-region-connectivity", tags = { App = "shop" }, parameters = { duration = "PT10M", region = "eu-central-1" } }
          a48 = { id = "aws:dsql:cluster-connection-failure", tags = { App = "shop" }, parameters = { duration = "PT10M", percentage = "10" } }
        }
      }
      group1 = {
        description       = "Group 1"
        stop_alarm_arns   = ["arn:aws:cloudwatch:eu-west-1:111122223333:alarm:errors"]
        lambda_config_arn = "arn:aws:s3:::faults/config/"
        actions = {
          a1  = { id = "aws:cloudwatch:assert-alarm-state", parameters = { alarmArns = "arn:aws:cloudwatch:eu-west-1:111122223333:alarm:errors", alarmStates = "OK" } }
          a7  = { id = "aws:ec2:reboot-instances", tags = { App = "shop" } }
          a13 = { id = "aws:ecs:task-cpu-stress", tags = { App = "shop" }, parameters = { duration = "PT10M" } }
          a19 = { id = "aws:eks:inject-kubernetes-custom-resource", resource_arns = ["arn:aws:eks:eu-west-1:111122223333:cluster/app"], parameters = { kubernetesApiVersion = "10", kubernetesKind = "10", kubernetesNamespace = "10", kubernetesSpec = "10", maxDuration = "PT10M" } }
          a25 = { id = "aws:eks:pod-network-latency", target_parameters = { clusterIdentifier = "app", namespace = "shop", selectorType = "deploymentName", selectorValue = "api" }, parameters = { duration = "PT10M", kubernetesServiceAccount = "10" } }
          a31 = { id = "aws:fis:inject-api-unavailable-error", resource_arns = ["arn:aws:iam::111122223333:role/app"], parameters = { duration = "PT10M", service = "ec2", percentage = "10", operations = "10" } }
          a37 = { id = "aws:lambda:invocation-http-integration-response", tags = { App = "shop" }, parameters = { contentTypeHeader = "10", duration = "PT10M", preventExecution = "true", statusCode = "10" } }
          a43 = { id = "aws:rds:failover-db-cluster", tags = { App = "shop" } }
        }
      }
      group2 = {
        description     = "Group 2"
        stop_alarm_arns = ["arn:aws:cloudwatch:eu-west-1:111122223333:alarm:errors"]
        actions = {
          a2  = { id = "aws:dynamodb:global-table-pause-replication", tags = { App = "shop" }, parameters = { duration = "PT10M" } }
          a8  = { id = "aws:ec2:send-spot-instance-interruptions", tags = { App = "shop" }, parameters = { durationBeforeInterruption = "PT2M" } }
          a14 = { id = "aws:ecs:task-io-stress", tags = { App = "shop" }, parameters = { duration = "PT10M" } }
          a20 = { id = "aws:eks:pod-cpu-stress", target_parameters = { clusterIdentifier = "app", namespace = "shop", selectorType = "deploymentName", selectorValue = "api" }, parameters = { duration = "PT10M", kubernetesServiceAccount = "10" } }
          a26 = { id = "aws:eks:pod-network-packet-loss", target_parameters = { clusterIdentifier = "app", namespace = "shop", selectorType = "deploymentName", selectorValue = "api" }, parameters = { duration = "PT10M", kubernetesServiceAccount = "10" } }
          a32 = { id = "aws:fis:wait", parameters = { duration = "PT10M" } }
          a38 = { id = "aws:memorydb:multi-region-cluster-pause-replication", tags = { App = "shop" }, parameters = { duration = "PT10M" } }
          a44 = { id = "aws:rds:reboot-db-instances", tags = { App = "shop" } }
        }
      }
      group3 = {
        description     = "Group 3"
        stop_alarm_arns = ["arn:aws:cloudwatch:eu-west-1:111122223333:alarm:errors"]
        actions = {
          a3  = { id = "aws:ebs:pause-volume-io", tags = { App = "shop" }, parameters = { duration = "PT10M" } }
          a9  = { id = "aws:ec2:stop-instances", tags = { App = "shop" } }
          a15 = { id = "aws:ecs:task-kill-process", tags = { App = "shop" }, parameters = { processName = "10" } }
          a21 = { id = "aws:eks:pod-delete", target_parameters = { clusterIdentifier = "app", namespace = "shop", selectorType = "deploymentName", selectorValue = "api" }, parameters = { kubernetesServiceAccount = "10" } }
          a27 = { id = "aws:eks:terminate-nodegroup-instances", tags = { App = "shop" }, parameters = { instanceTerminationPercentage = "10" } }
          a33 = { id = "aws:kinesis:stream-expired-iterator-exception", tags = { App = "shop" }, parameters = { duration = "PT10M", percentage = "10" } }
          a39 = { id = "aws:network:disrupt-connectivity", tags = { App = "shop" }, parameters = { duration = "PT10M", scope = "all" } }
          a45 = { id = "aws:s3:bucket-pause-replication", tags = { App = "shop" }, parameters = { duration = "PT10M", region = "eu-central-1" } }
        }
      }
      group4 = {
        description     = "Group 4"
        stop_alarm_arns = ["arn:aws:cloudwatch:eu-west-1:111122223333:alarm:errors"]
        actions = {
          a4  = { id = "aws:ebs:volume-io-latency", tags = { App = "shop" }, parameters = { duration = "PT10M" } }
          a10 = { id = "aws:ec2:terminate-instances", tags = { App = "shop" } }
          a16 = { id = "aws:ecs:task-network-blackhole-port", tags = { App = "shop" }, parameters = { duration = "PT10M", port = "10", trafficType = "10" } }
          a22 = { id = "aws:eks:pod-io-stress", target_parameters = { clusterIdentifier = "app", namespace = "shop", selectorType = "deploymentName", selectorValue = "api" }, parameters = { duration = "PT10M", kubernetesServiceAccount = "10" } }
          a28 = { id = "aws:elasticache:replicationgroup-interrupt-az-power", tags = { App = "shop" }, target_parameters = { availabilityZoneIdentifier = "eu-west-1a" }, parameters = { duration = "PT10M" } }
          a34 = { id = "aws:kinesis:stream-provisioned-throughput-exception", tags = { App = "shop" }, parameters = { duration = "PT10M", percentage = "10" } }
          a40 = { id = "aws:network:disrupt-vpc-endpoint", tags = { App = "shop" }, parameters = { duration = "PT10M" } }
          a46 = { id = "aws:ssm:send-command", tags = { App = "shop" }, parameters = { documentArn = "arn:aws:ssm:eu-west-1::document/AWSFIS-Run-CPU-Stress", duration = "PT10M" } }
        }
      }
      group5 = {
        description       = "Group 5"
        stop_alarm_arns   = ["arn:aws:cloudwatch:eu-west-1:111122223333:alarm:errors"]
        lambda_config_arn = "arn:aws:s3:::faults/config/"
        actions = {
          a5  = { id = "aws:ec2:api-insufficient-instance-capacity-error", resource_arns = ["arn:aws:iam::111122223333:role/app"], parameters = { duration = "PT10M", availabilityZoneIdentifiers = "10", percentage = "10" } }
          a11 = { id = "aws:ecs:drain-container-instances", tags = { App = "shop" }, parameters = { drainagePercentage = "10", duration = "PT10M" } }
          a17 = { id = "aws:ecs:task-network-latency", tags = { App = "shop" }, parameters = { duration = "PT10M" } }
          a23 = { id = "aws:eks:pod-memory-stress", target_parameters = { clusterIdentifier = "app", namespace = "shop", selectorType = "deploymentName", selectorValue = "api" }, parameters = { duration = "PT10M", kubernetesServiceAccount = "10" } }
          a29 = { id = "aws:fis:inject-api-internal-error", resource_arns = ["arn:aws:iam::111122223333:role/app"], parameters = { duration = "PT10M", service = "ec2", percentage = "10", operations = "10" } }
          a35 = { id = "aws:lambda:invocation-add-delay", tags = { App = "shop" }, parameters = { duration = "PT10M" } }
          a41 = { id = "aws:network:route-table-disrupt-cross-region-connectivity", tags = { App = "shop" }, parameters = { duration = "PT10M", region = "eu-central-1" } }
          a47 = { id = "aws:ssm:start-automation-execution", parameters = { documentArn = "arn:aws:ssm:eu-west-1::document/AWSFIS-Run-CPU-Stress", maxDuration = "PT10M" } }
        }
      }
    }
  }

  assert {
    condition     = sum([for test in aws_fis_experiment_template.this : length(test.action)]) == length(local.failure_actions) && length(local.failure_actions) == 49 && sum([for test in aws_fis_experiment_template.this : length(test.target)]) == 46
    error_message = "Every action must be accepted, each with its own target."
  }

  assert {
    condition     = alltrue(flatten([for test in aws_fis_experiment_template.this : [for action in test.action : local.failure_actions[action.action_id].target == null ? length(action.target) == 0 : action.target[0].key == local.failure_actions[action.action_id].target && action.target[0].value == action.name]]))
    error_message = "Each action must hit its target with the right key."
  }

  assert {
    condition     = alltrue([for id, action in local.failure_actions : alltrue([for sid in action.permissions : contains(keys(local.failure_permissions), sid)])])
    error_message = "Every permission must exist."
  }
}

run "test_minimal" {
  command = apply

  variables {
    encryption        = "aws_key"
    failure_test_logs = { create = true }
    failure_tests = {
      lose-tasks = {
        description     = "Half of the tasks stop"
        stop_alarm_arns = ["arn:aws:cloudwatch:eu-west-1:111122223333:alarm:errors"]
        actions         = { stop = { id = "aws:ecs:stop-task", tags = { Application = "shop" }, choose = "PERCENT(50)" } }
      }
    }
  }

  assert {
    condition     = one(aws_fis_experiment_template.this["lose-tasks"].target).selection_mode == "PERCENT(50)" && one(aws_fis_experiment_template.this["lose-tasks"].target).resource_type == "aws:ecs:task" && one(one(aws_fis_experiment_template.this["lose-tasks"].target).resource_tag).value == "shop" && one(aws_fis_experiment_template.this["lose-tasks"].stop_condition).source == "aws:cloudwatch:alarm" && one(aws_fis_experiment_template.this["lose-tasks"].stop_condition).value == "arn:aws:cloudwatch:eu-west-1:111122223333:alarm:errors"
    error_message = "Only the tagged tasks may be hit, and an alarm must stop the test."
  }

  assert {
    condition     = aws_fis_experiment_template.this["lose-tasks"].experiment_options[0].empty_target_resolution_mode == "fail" && aws_fis_experiment_template.this["lose-tasks"].experiment_options[0].account_targeting == "single-account" && aws_fis_experiment_template.this["lose-tasks"].log_configuration[0].log_schema_version == 2 && endswith(aws_fis_experiment_template.this["lose-tasks"].log_configuration[0].cloudwatch_logs_configuration[0].log_group_arn, ":*") && length(aws_fis_experiment_template.this["lose-tasks"].experiment_report_configuration) == 0 && aws_fis_experiment_template.this["lose-tasks"].tags["Name"] == "shop-dev-rh-lose-tasks" && aws_fis_experiment_template.this["lose-tasks"].description == "Half of the tasks stop"
    error_message = "A test must fail without targets, and write logs."
  }

  assert {
    condition = jsonencode(local.failure_role_statements["lose-tasks"]) == jsonencode({
      DescribeTasks = { actions = ["ecs:DescribeTasks", "ecs:ListTasks"], conditions = [], resources = ["*"] }
      FindByTags    = { actions = ["tag:GetResources"], conditions = [], resources = ["*"] }
      StopTasks0    = { actions = ["ecs:StopTask"], conditions = [{ test = "StringEquals", variable = "aws:ResourceTag/Application", values = ["shop"] }], resources = ["arn:aws:ecs:eu-west-1:111122223333:task/*"] }
      WriteLogs     = { actions = ["logs:CreateLogDelivery", "logs:PutResourcePolicy", "logs:DescribeResourcePolicies", "logs:DescribeLogGroups"], conditions = [], resources = ["*"] }
    })
    error_message = "The role may stop only tasks with this tag."
  }

  assert {
    condition     = output.failure_test_log_group_name == "/aws/vendedlogs/fis/shop-dev-rh/failure-tests" && keys(output.failure_test_ids) == tolist(["lose-tasks"]) && output.failure_test_role_arns["lose-tasks"] == "arn:aws:iam::111122223333:role/mocked" && aws_fis_experiment_template.this["lose-tasks"].role_arn == "arn:aws:iam::111122223333:role/mocked"
    error_message = "Outputs must fit."
  }
}

run "test_logs_with_key" {
  command = apply

  variables {
    kms_key_arn       = "arn:aws:kms:eu-west-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
    failure_test_logs = { create = true, retention_in_days = 30 }
    failure_tests     = { wait = { description = "x", stop_alarm_arns = ["arn:aws:cloudwatch:eu-west-1:111122223333:alarm:errors"], actions = { wait = { id = "aws:fis:wait", parameters = { duration = "PT1M" } } } } }
  }

  assert {
    condition     = module.failure_test_logs[0].kms_key_arn == "arn:aws:kms:eu-west-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
    error_message = "The logs must use the key of the module."
  }
}

run "test_without_logs" {
  command = plan

  variables {
    failure_tests = { wait = { description = "x", run_without_stop_alarm = true, actions = { wait = { id = "aws:fis:wait", parameters = { duration = "PT1M" } } } } }
  }

  assert {
    condition     = length(module.failure_test_logs) == 0 && length(aws_fis_experiment_template.this["wait"].log_configuration) == 0 && output.failure_test_log_group_name == null && length(aws_fis_experiment_template.this["wait"].target) == 0 && one(aws_fis_experiment_template.this["wait"].stop_condition).source == "none" && length(local.failure_role_statements["wait"]) == 0
    error_message = "Without logs no key is needed."
  }

  assert {
    condition     = !var.failure_test_logs.create && var.failure_test_logs.retention_in_days == 3
    error_message = "Logs must be off by default, and keep 3 days when on."
  }
}

run "test_zone_outage" {
  command = apply

  variables {
    encryption    = "aws_key"
    failure_tests = { zone = { description = "x", stop_alarm_arns = ["arn:aws:cloudwatch:eu-west-1:111122223333:alarm:errors"], ready_made = { type = "ZONE_OUTAGE", zone = "eu-west-1a", tags = { App = "shop" } } } }
  }

  assert {
    condition = jsonencode({ for action in aws_fis_experiment_template.this["zone"].action : action.name => { id = action.action_id, after = join(",", coalesce(action.start_after, [])), parameters = { for item in action.parameter : item.key => item.value } } }) == jsonencode({
      stop-instances       = { id = "aws:ec2:stop-instances", after = "", parameters = tomap({ startInstancesAfterDuration = "PT30M", completeIfInstancesTerminated = "true" }) }
      refuse-new-instances = { id = "aws:ec2:asg-insufficient-instance-capacity-error", after = "", parameters = tomap({ duration = "PT30M", availabilityZoneIdentifiers = "eu-west-1a", percentage = "100" }) }
      cut-network          = { id = "aws:network:disrupt-connectivity", after = "", parameters = tomap({ duration = "PT2M", scope = "all" }) }
      failover-database    = { id = "aws:rds:failover-db-cluster", after = "", parameters = tomap({}) }
      cut-cache-power      = { id = "aws:elasticache:replicationgroup-interrupt-az-power", after = "", parameters = tomap({ duration = "PT30M" }) }
      freeze-disk          = { id = "aws:ebs:pause-volume-io", after = "stop-instances", parameters = tomap({ duration = "PT30M" }) }
    })
    error_message = "The zone must lose servers, network, database, cache and a disk."
  }

  assert {
    condition = { for target in aws_fis_experiment_template.this["zone"].target : target.name => { choose = target.selection_mode, parameters = jsonencode(target.parameters), filters = jsonencode({ for filter in target.filter : filter.path => join(",", filter.values) }), tags = jsonencode({ for tag in target.resource_tag : tag.key => tag.value }) } } == {
      stop-instances       = { choose = "ALL", parameters = "null", filters = jsonencode({ "State.Name" = "running", "Placement.AvailabilityZone" = "eu-west-1a" }), tags = jsonencode({ App = "shop" }) }
      refuse-new-instances = { choose = "ALL", parameters = "null", filters = "{}", tags = jsonencode({ App = "shop" }) }
      cut-network          = { choose = "ALL", parameters = jsonencode({ availabilityZoneIdentifier = "eu-west-1a" }), filters = "{}", tags = jsonencode({ App = "shop" }) }
      failover-database    = { choose = "ALL", parameters = jsonencode({ writerAvailabilityZoneIdentifiers = "eu-west-1a" }), filters = "{}", tags = jsonencode({ App = "shop" }) }
      cut-cache-power      = { choose = "ALL", parameters = jsonencode({ availabilityZoneIdentifier = "eu-west-1a" }), filters = "{}", tags = jsonencode({ App = "shop" }) }
      freeze-disk          = { choose = "COUNT(1)", parameters = jsonencode({ availabilityZoneIdentifier = "eu-west-1a" }), filters = jsonencode({ "Attachments.DeleteOnTermination" = "false" }), tags = jsonencode({ App = "shop" }) }
    }
    error_message = "Only resources of this zone with the tag may be hit."
  }

  assert {
    condition     = aws_fis_experiment_template.this["zone"].experiment_options[0].empty_target_resolution_mode == "skip"
    error_message = "What the app does not have must be skipped."
  }
}

run "test_region_disconnect" {
  command = apply

  variables {
    encryption    = "aws_key"
    failure_tests = { region = { description = "x", stop_alarm_arns = ["arn:aws:cloudwatch:eu-west-1:111122223333:alarm:errors"], skip_missing_targets = false, ready_made = { type = "REGION_DISCONNECT", region = "eu-central-1", minutes = 60, tags = { App = "shop" } } } }
  }

  assert {
    condition = jsonencode({ for action in aws_fis_experiment_template.this["region"].action : action.name => { id = action.action_id, parameters = { for item in action.parameter : item.key => item.value } } }) == jsonencode({
      cut-transit-gateway      = { id = "aws:network:transit-gateway-disrupt-cross-region-connectivity", parameters = tomap({ duration = "PT60M", region = "eu-central-1" }) }
      cut-subnets              = { id = "aws:network:route-table-disrupt-cross-region-connectivity", parameters = tomap({ duration = "PT60M", region = "eu-central-1" }) }
      cut-endpoints            = { id = "aws:network:disrupt-vpc-endpoint", parameters = tomap({ duration = "PT60M" }) }
      pause-bucket-replication = { id = "aws:s3:bucket-pause-replication", parameters = tomap({ duration = "PT60M", region = "eu-central-1" }) }
      pause-table-replication  = { id = "aws:dynamodb:global-table-pause-replication", parameters = tomap({ duration = "PT60M" }) }
    }) && aws_fis_experiment_template.this["region"].experiment_options[0].empty_target_resolution_mode == "fail"
    error_message = "The other Region must be cut off, and skip_missing_targets must win."
  }

  assert {
    condition     = { for target in aws_fis_experiment_template.this["region"].target : target.name => { for filter in target.filter : filter.path => join(",", filter.values) } if length(target.filter) > 0 } == { cut-endpoints = { ServiceRegion = "eu-central-1" } }
    error_message = "Only endpoints to a service in the other Region may be cut."
  }
}

run "test_dependency_outage" {
  command = apply

  variables {
    encryption    = "aws_key"
    failure_tests = { payments = { description = "x", stop_alarm_arns = ["arn:aws:cloudwatch:eu-west-1:111122223333:alarm:errors"], ready_made = { type = "DEPENDENCY_OUTAGE", dependencies = ["api.example.com", "S3"], minutes = 10, tags = { App = "shop" } } } }
  }

  assert {
    condition = jsonencode({ for action in aws_fis_experiment_template.this["payments"].action : action.name => { id = action.action_id, parameters = { for item in action.parameter : item.key => item.value } } }) == jsonencode({
      block-from-tasks     = { id = "aws:ecs:task-network-packet-loss", parameters = tomap({ duration = "PT10M", lossPercent = "100", sources = "api.example.com,S3", useEcsFaultInjectionEndpoints = "true" }) }
      block-from-instances = { id = "aws:ssm:send-command", parameters = tomap({ duration = "PT10M", documentArn = "arn:aws:ssm:eu-west-1::document/AWSFIS-Run-Network-Packet-Loss-Sources", documentParameters = jsonencode({ DurationSeconds = "600", LossPercent = "100", Sources = "api.example.com,S3", TrafficType = "egress" }) }) }
    })
    error_message = "Tasks and servers must not reach these addresses."
  }

  assert {
    condition     = jsonencode({ for sid, statement in local.failure_test_statements["payments"] : sid => statement if startswith(sid, "RunDocument") || startswith(sid, "Send") }) == jsonencode({ RunDocument0 = { actions = ["ssm:SendCommand"], conditions = [], resources = ["arn:aws:ssm:eu-west-1::document/AWSFIS-Run-Network-Packet-Loss-Sources"] }, SendCommands0 = { actions = ["ssm:SendCommand"], conditions = [{ test = "StringEquals", variable = "aws:ResourceTag/App", values = ["shop"] }], resources = ["arn:aws:ec2:eu-west-1:111122223333:instance/*"] }, SendTaskFaults = { actions = ["ssm:SendCommand"], conditions = [], resources = ["arn:aws:ssm:eu-west-1:111122223333:managed-instance/*", "arn:aws:ssm:eu-west-1::document/AWSFIS-Run-*"] } })
    error_message = "The role may run only this document, on these servers."
  }
}

run "test_ready_made_changed" {
  command = plan

  variables {
    encryption = "aws_key"
    failure_tests = {
      payments = {
        description     = "x"
        stop_alarm_arns = ["arn:aws:cloudwatch:eu-west-1:111122223333:alarm:errors"]
        ready_made      = { type = "DEPENDENCY_OUTAGE", dependencies = ["10.0.0.0/16"], tags = { App = "shop" } }
        actions = {
          block-from-instances = { id = "aws:fis:wait", parameters = { duration = "PT5M" } }
          then-stop            = { id = "aws:ecs:stop-task", description = "Then a task stops", target_parameters = { cluster = "shop", service = "api" }, start_after = ["block-from-tasks", "block-from-instances"] }
        }
      }
    }
  }

  assert {
    condition     = { for action in aws_fis_experiment_template.this["payments"].action : action.name => "${action.action_id} ${join(",", coalesce(action.start_after, []))} ${action.description == null ? "" : action.description}" } == { block-from-tasks = "aws:ecs:task-network-packet-loss  ", block-from-instances = "aws:fis:wait  ", then-stop = "aws:ecs:stop-task block-from-instances,block-from-tasks Then a task stops" }
    error_message = "Your actions must be added, and win over a ready-made one with the same name."
  }

  assert {
    condition     = one([for target in aws_fis_experiment_template.this["payments"].target : target if target.name == "then-stop"]).parameters == tomap({ cluster = "shop", service = "api" }) && one([for target in aws_fis_experiment_template.this["payments"].target : target if target.name == "then-stop"]).selection_mode == "COUNT(1)"
    error_message = "One task must be hit by default."
  }
}

run "test_arns" {
  command = plan

  variables {
    encryption = "aws_key"
    failure_tests = {
      own = {
        description       = "x"
        stop_alarm_arns   = ["arn:aws:cloudwatch:eu-west-1:111122223333:alarm:errors"]
        lambda_config_arn = "arn:aws:s3:::faults/config/"
        actions = {
          capacity = { id = "aws:ec2:api-insufficient-instance-capacity-error", resource_arns = ["arn:aws:iam::111122223333:role/launch"], parameters = { duration = "PT1H", availabilityZoneIdentifiers = "eu-west-1a", percentage = "100" } }
          database = { id = "aws:rds:failover-db-cluster", resource_arns = ["arn:aws:rds:eu-west-1:111122223333:cluster:shop"] }
          function = { id = "aws:lambda:invocation-error", resource_arns = ["arn:aws:lambda:eu-west-1:111122223333:function:api"], parameters = { duration = "PT5M", preventExecution = "true" } }
          restore  = { id = "aws:ssm:start-automation-execution", parameters = { documentArn = "arn:aws:ssm:eu-west-1:111122223333:document/restore", maxDuration = "PT10M" } }
          table    = { id = "aws:dynamodb:global-table-pause-replication", resource_arns = ["arn:aws:dynamodb:eu-west-1:111122223333:table/orders"], parameters = { duration = "PT5M" } }
        }
      }
    }
  }

  assert {
    condition     = { for sid, statement in local.failure_test_statements["own"] : sid => statement.resources if contains(["FailoverClusters1", "PauseTables4", "RunDocument3", "WriteFunctionFaults"], sid) } == { FailoverClusters1 = ["arn:aws:rds:eu-west-1:111122223333:cluster:shop"], PauseTables4 = ["arn:aws:dynamodb:eu-west-1:111122223333:table/orders", "arn:aws:dynamodb:eu-west-1:111122223333:table/orders/stream/*"], RunDocument3 = ["arn:aws:ssm:eu-west-1:111122223333:document/restore", "arn:aws:ssm:eu-west-1:111122223333:automation-definition/restore:*"], WriteFunctionFaults = ["arn:aws:s3:::faults/config/*"] }
    error_message = "The role may touch only these resources."
  }

  assert {
    condition     = jsonencode(local.failure_test_statements["own"]["RefuseApiCapacity0"].conditions) == jsonencode([{ test = "ForAnyValue:StringEquals", values = ["aws:ec2:api-insufficient-instance-capacity-error"], variable = "ec2:FisActionId" }, { test = "ForAnyValue:StringEquals", values = ["arn:aws:iam::111122223333:role/launch"], variable = "ec2:FisTargetArns" }]) && local.failure_test_statements["own"]["RunDocument3"].actions[0] == "ssm:StartAutomationExecution" && !contains(keys(local.failure_test_statements["own"]), "FindByTags")
    error_message = "Errors may be injected only into calls of this role."
  }

  assert {
    condition     = one([for target in aws_fis_experiment_template.this["own"].target : target if target.name == "database"]).resource_arns == toset(["arn:aws:rds:eu-west-1:111122223333:cluster:shop"])
    error_message = "Only this database may be hit."
  }
}

run "test_own_command" {
  command = plan

  variables {
    encryption = "aws_key"
    failure_tests = {
      slow = {
        description     = "x"
        stop_alarm_arns = ["arn:aws:cloudwatch:eu-west-1:111122223333:alarm:errors"]
        actions         = { slow = { id = "aws:ssm:send-command", tags = { App = "shop" }, parameters = { documentArn = "arn:aws:ssm:eu-west-1::document/AWSFIS-Run-Network-Latency-Sources", duration = "PT10M" } } }
      }
    }
  }

  assert {
    condition     = join(",", keys(local.failure_test_statements["slow"])) == "ControlCommands,DescribeInstances,DescribeSubnets,FindByTags,RunDocument0,SendCommands0"
    error_message = "The role must also read servers and subnets, which the network documents of AWS need."
  }
}

run "test_dsql" {
  command = plan

  variables {
    encryption = "aws_key"
    failure_tests = {
      database = {
        description     = "x"
        stop_alarm_arns = ["arn:aws:cloudwatch:eu-west-1:111122223333:alarm:errors"]
        actions         = { refuse = { id = "aws:dsql:cluster-connection-failure", resource_arns = ["arn:aws:dsql:eu-west-1:111122223333:cluster/abcdefghijklmnopqrstuvwxyz"], parameters = { duration = "PT5M", percentage = "50" } } }
      }
    }
  }

  assert {
    condition     = one(aws_fis_experiment_template.this["database"].target).resource_type == "aws:dsql:cluster" && one(one(aws_fis_experiment_template.this["database"].action).target).key == "Clusters"
    error_message = "The cluster must be the target."
  }

  assert {
    condition = jsonencode(local.failure_test_statements["database"]) == jsonencode({
      DescribeDsqlClusters = { actions = ["dsql:GetCluster"], conditions = [], resources = ["arn:aws:dsql:eu-west-1:111122223333:cluster/*"] }
      InjectDsqlErrors0    = { actions = ["dsql:InjectError"], conditions = [{ test = "ForAnyValue:StringEquals", values = ["aws:dsql:cluster-connection-failure"], variable = "dsql:FisActionId" }, { test = "ForAnyValue:StringEquals", values = ["arn:aws:dsql:eu-west-1:111122223333:cluster/abcdefghijklmnopqrstuvwxyz"], variable = "dsql:FisTargetArns" }], resources = ["*"] }
    })
    error_message = "The role may refuse connections only for this cluster."
  }
}

run "test_other_accounts" {
  command = apply

  variables {
    encryption = "aws_key"
    failure_tests = {
      shared = {
        description         = "x"
        stop_alarm_arns     = ["arn:aws:cloudwatch:eu-west-1:111122223333:alarm:errors"]
        actions             = { stop = { id = "aws:ec2:stop-instances", tags = { App = "shop" } } }
        other_account_roles = { data = { role_arn = "arn:aws:iam::444455556666:role/faults", description = "Data" } }
      }
    }
  }

  assert {
    condition     = aws_fis_target_account_configuration.this["shared/data"].account_id == "444455556666" && aws_fis_target_account_configuration.this["shared/data"].role_arn == "arn:aws:iam::444455556666:role/faults" && aws_fis_target_account_configuration.this["shared/data"].description == "Data" && aws_fis_target_account_configuration.this["shared/data"].experiment_template_id == output.failure_test_ids["shared"] && aws_fis_experiment_template.this["shared"].experiment_options[0].account_targeting == "multi-account"
    error_message = "The other account must be part of the test."
  }

  assert {
    condition     = join(",", keys(local.failure_role_statements["shared"])) == "UseOtherAccounts" && local.failure_role_statements["shared"]["UseOtherAccounts"].resources[0] == "arn:aws:iam::444455556666:role/faults" && local.failure_role_statements["shared"]["UseOtherAccounts"].actions[0] == "sts:AssumeRole" && output.failure_test_statements["shared"]["StopInstances0"].resources[0] == "arn:aws:ec2:eu-west-1:*:instance/*"
    error_message = "The role here may only take the role there, and the output must have the rights for that one."
  }
}

run "test_report" {
  command = plan

  variables {
    encryption = "aws_key"
    failure_tests = {
      wait = {
        description     = "x"
        stop_alarm_arns = ["arn:aws:cloudwatch:eu-west-1:111122223333:alarm:errors"]
        actions         = { wait = { id = "aws:fis:wait", parameters = { duration = "PT1M" } } }
        report          = { bucket_name = "reports", prefix = "fis/shop", kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab", dashboard_arn = "arn:aws:cloudwatch::111122223333:dashboard/shop", minutes_before = 5, minutes_after = 60 }
      }
      short = { description = "x", stop_alarm_arns = ["arn:aws:cloudwatch:eu-west-1:111122223333:alarm:errors"], actions = { wait = { id = "aws:fis:wait", parameters = { duration = "PT1M" } } }, report = { bucket_name = "reports", prefix = "fis" } }
    }
  }

  assert {
    condition     = aws_fis_experiment_template.this["wait"].experiment_report_configuration[0].pre_experiment_duration == "PT5M" && aws_fis_experiment_template.this["wait"].experiment_report_configuration[0].post_experiment_duration == "PT60M" && aws_fis_experiment_template.this["wait"].experiment_report_configuration[0].data_sources[0].cloudwatch_dashboard[0].dashboard_arn == "arn:aws:cloudwatch::111122223333:dashboard/shop" && aws_fis_experiment_template.this["wait"].experiment_report_configuration[0].outputs[0].s3_configuration[0].bucket_name == "reports" && aws_fis_experiment_template.this["wait"].experiment_report_configuration[0].outputs[0].s3_configuration[0].prefix == "fis/shop" && length(aws_fis_experiment_template.this["short"].experiment_report_configuration[0].data_sources) == 0 && aws_fis_experiment_template.this["short"].experiment_report_configuration[0].pre_experiment_duration == "PT20M"
    error_message = "The report must have every setting."
  }

  assert {
    condition     = { for sid, statement in local.failure_role_statements["wait"] : sid => join(" ", concat(statement.actions, statement.resources)) } == { WriteReport = "s3:PutObject s3:GetObject arn:aws:s3:::reports/fis/shop/*", EncryptReport = "kms:GenerateDataKey kms:Decrypt arn:aws:kms:eu-west-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab", ReadDashboard = "cloudwatch:GetDashboard arn:aws:cloudwatch::111122223333:dashboard/shop", DrawDashboard = "cloudwatch:GetMetricWidgetImage *" } && join(",", keys(local.failure_role_statements["short"])) == "WriteReport"
    error_message = "The role may write only this folder."
  }
}

run "test_own_role" {
  command = plan

  variables {
    encryption    = "aws_key"
    failure_tests = { wait = { description = "x", stop_alarm_arns = ["arn:aws:cloudwatch:eu-west-1:111122223333:alarm:errors"], role = { arn = "arn:aws:iam::111122223333:role/mine" }, actions = { wait = { id = "aws:fis:wait", parameters = { duration = "PT1M" } } } } }
  }

  assert {
    condition     = length(module.failure_test_role) == 0 && aws_fis_experiment_template.this["wait"].role_arn == "arn:aws:iam::111122223333:role/mine"
    error_message = "Your role must be used."
  }
}

run "test_role_extended" {
  command = plan

  variables {
    encryption    = "aws_key"
    failure_tests = { wait = { description = "x", stop_alarm_arns = ["arn:aws:cloudwatch:eu-west-1:111122223333:alarm:errors"], managed_policy_arns = ["arn:aws:iam::111122223333:policy/extra"], permissions_boundary_arn = "arn:aws:iam::111122223333:policy/limit", actions = { wait = { id = "aws:fis:wait", parameters = { duration = "PT1M" } } } } }
  }

  assert {
    condition     = length(module.failure_test_role) == 1
    error_message = "The role must take more policies and a limit."
  }
}

run "rejects_test_key" {
  command = plan

  variables {
    encryption    = "aws_key"
    failure_tests = { "Test" = { description = "x", stop_alarm_arns = ["arn:aws:cloudwatch:eu-west-1:111122223333:alarm:errors"], actions = { wait = { id = "aws:fis:wait", parameters = { duration = "PT1M" } } } } }
  }

  expect_failures = [var.failure_tests]
}

run "rejects_test_long_name" {
  command = plan

  variables {
    encryption    = "aws_key"
    failure_tests = { "tttttttttttttttttttttttttttttttttttttttttttttttttttttttttttt" = { description = "x", stop_alarm_arns = ["arn:aws:cloudwatch:eu-west-1:111122223333:alarm:errors"], actions = { wait = { id = "aws:fis:wait", parameters = { duration = "PT1M" } } } } }
  }

  expect_failures = [var.failure_tests]
}

run "rejects_test_null" {
  command = plan

  variables {
    encryption    = "aws_key"
    failure_tests = { "t" = null }
  }

  expect_failures = [var.failure_tests]
}

run "rejects_test_description" {
  command = plan

  variables {
    encryption    = "aws_key"
    failure_tests = { "t" = { description = " ", stop_alarm_arns = ["arn:aws:cloudwatch:eu-west-1:111122223333:alarm:errors"], actions = { wait = { id = "aws:fis:wait", parameters = { duration = "PT1M" } } } } }
  }

  expect_failures = [var.failure_tests]
}

run "rejects_test_empty" {
  command = plan

  variables {
    encryption    = "aws_key"
    failure_tests = { "t" = { description = "x", stop_alarm_arns = ["arn:aws:cloudwatch:eu-west-1:111122223333:alarm:errors"], actions = {} } }
  }

  expect_failures = [var.failure_tests]
}

run "rejects_test_no_stop_alarm" {
  command = plan

  variables {
    encryption    = "aws_key"
    failure_tests = { "t" = { description = "x", actions = { wait = { id = "aws:fis:wait", parameters = { duration = "PT1M" } } } } }
  }

  expect_failures = [var.failure_tests]
}

run "rejects_test_stop_alarm_and_none" {
  command = plan

  variables {
    encryption    = "aws_key"
    failure_tests = { "t" = { description = "x", stop_alarm_arns = ["arn:aws:cloudwatch:eu-west-1:111122223333:alarm:errors"], run_without_stop_alarm = true, actions = { wait = { id = "aws:fis:wait", parameters = { duration = "PT1M" } } } } }
  }

  expect_failures = [var.failure_tests]
}

run "rejects_test_stop_alarm_name" {
  command = plan

  variables {
    encryption    = "aws_key"
    failure_tests = { "t" = { description = "x", stop_alarm_arns = ["errors"], actions = { wait = { id = "aws:fis:wait", parameters = { duration = "PT1M" } } } } }
  }

  expect_failures = [var.failure_tests]
}

run "rejects_test_many_stop_alarms" {
  command = plan

  variables {
    encryption    = "aws_key"
    failure_tests = { "t" = { description = "x", stop_alarm_arns = [for i in range(6) : "arn:aws:cloudwatch:eu-west-1:111122223333:alarm:a${i}"], actions = { wait = { id = "aws:fis:wait", parameters = { duration = "PT1M" } } } } }
  }

  expect_failures = [var.failure_tests]
}

run "rejects_ready_made_type" {
  command = plan

  variables {
    encryption    = "aws_key"
    failure_tests = { "t" = { description = "x", stop_alarm_arns = ["arn:aws:cloudwatch:eu-west-1:111122223333:alarm:errors"], ready_made = { tags = { App = "shop" }, type = "OTHER" } } }
  }

  expect_failures = [var.failure_tests]
}

run "rejects_ready_made_no_tags" {
  command = plan

  variables {
    encryption    = "aws_key"
    failure_tests = { "t" = { description = "x", stop_alarm_arns = ["arn:aws:cloudwatch:eu-west-1:111122223333:alarm:errors"], ready_made = { type = "ZONE_OUTAGE", zone = "eu-west-1a", tags = {} } } }
  }

  expect_failures = [var.failure_tests]
}

run "rejects_ready_made_minutes" {
  command = plan

  variables {
    encryption    = "aws_key"
    failure_tests = { "t" = { description = "x", stop_alarm_arns = ["arn:aws:cloudwatch:eu-west-1:111122223333:alarm:errors"], ready_made = { tags = { App = "shop" }, type = "ZONE_OUTAGE", zone = "eu-west-1a", minutes = 361 } } }
  }

  expect_failures = [var.failure_tests]
}

run "rejects_ready_made_half_minute" {
  command = plan

  variables {
    encryption    = "aws_key"
    failure_tests = { "t" = { description = "x", stop_alarm_arns = ["arn:aws:cloudwatch:eu-west-1:111122223333:alarm:errors"], ready_made = { tags = { App = "shop" }, type = "ZONE_OUTAGE", zone = "eu-west-1a", minutes = 1.5 } } }
  }

  expect_failures = [var.failure_tests]
}

run "rejects_ready_made_no_minutes" {
  command = plan

  variables {
    encryption    = "aws_key"
    failure_tests = { "t" = { description = "x", stop_alarm_arns = ["arn:aws:cloudwatch:eu-west-1:111122223333:alarm:errors"], ready_made = { tags = { App = "shop" }, type = "ZONE_OUTAGE", zone = "eu-west-1a", minutes = 0 } } }
  }

  expect_failures = [var.failure_tests]
}

run "rejects_ready_made_no_zone" {
  command = plan

  variables {
    encryption    = "aws_key"
    failure_tests = { "t" = { description = "x", stop_alarm_arns = ["arn:aws:cloudwatch:eu-west-1:111122223333:alarm:errors"], ready_made = { tags = { App = "shop" }, type = "ZONE_OUTAGE" } } }
  }

  expect_failures = [var.failure_tests]
}

run "rejects_ready_made_wrong_zone" {
  command = plan

  variables {
    encryption    = "aws_key"
    failure_tests = { "t" = { description = "x", stop_alarm_arns = ["arn:aws:cloudwatch:eu-west-1:111122223333:alarm:errors"], ready_made = { tags = { App = "shop" }, type = "ZONE_OUTAGE", zone = "eu-west-1" } } }
  }

  expect_failures = [var.failure_tests]
}

run "rejects_ready_made_zone_not_used" {
  command = plan

  variables {
    encryption    = "aws_key"
    failure_tests = { "t" = { description = "x", stop_alarm_arns = ["arn:aws:cloudwatch:eu-west-1:111122223333:alarm:errors"], ready_made = { tags = { App = "shop" }, type = "REGION_DISCONNECT", region = "eu-central-1", zone = "eu-west-1a" } } }
  }

  expect_failures = [var.failure_tests]
}

run "rejects_ready_made_no_region" {
  command = plan

  variables {
    encryption    = "aws_key"
    failure_tests = { "t" = { description = "x", stop_alarm_arns = ["arn:aws:cloudwatch:eu-west-1:111122223333:alarm:errors"], ready_made = { tags = { App = "shop" }, type = "REGION_DISCONNECT" } } }
  }

  expect_failures = [var.failure_tests]
}

run "rejects_ready_made_region_not_used" {
  command = plan

  variables {
    encryption    = "aws_key"
    failure_tests = { "t" = { description = "x", stop_alarm_arns = ["arn:aws:cloudwatch:eu-west-1:111122223333:alarm:errors"], ready_made = { tags = { App = "shop" }, type = "ZONE_OUTAGE", zone = "eu-west-1a", region = "eu-central-1" } } }
  }

  expect_failures = [var.failure_tests]
}

run "rejects_ready_made_no_dependency" {
  command = plan

  variables {
    encryption    = "aws_key"
    failure_tests = { "t" = { description = "x", stop_alarm_arns = ["arn:aws:cloudwatch:eu-west-1:111122223333:alarm:errors"], ready_made = { tags = { App = "shop" }, type = "DEPENDENCY_OUTAGE" } } }
  }

  expect_failures = [var.failure_tests]
}

run "rejects_ready_made_dependency_url" {
  command = plan

  variables {
    encryption    = "aws_key"
    failure_tests = { "t" = { description = "x", stop_alarm_arns = ["arn:aws:cloudwatch:eu-west-1:111122223333:alarm:errors"], ready_made = { tags = { App = "shop" }, type = "DEPENDENCY_OUTAGE", dependencies = ["https://api.example.com"] } } }
  }

  expect_failures = [var.failure_tests]
}

run "rejects_ready_made_dependency_not_used" {
  command = plan

  variables {
    encryption    = "aws_key"
    failure_tests = { "t" = { description = "x", stop_alarm_arns = ["arn:aws:cloudwatch:eu-west-1:111122223333:alarm:errors"], ready_made = { tags = { App = "shop" }, type = "ZONE_OUTAGE", zone = "eu-west-1a", dependencies = ["S3"] } } }
  }

  expect_failures = [var.failure_tests]
}

run "rejects_ready_made_zone_other_account" {
  command = plan

  variables {
    encryption    = "aws_key"
    failure_tests = { "t" = { description = "x", stop_alarm_arns = ["arn:aws:cloudwatch:eu-west-1:111122223333:alarm:errors"], ready_made = { type = "ZONE_OUTAGE", zone = "eu-west-1a", tags = { App = "shop" } }, other_account_roles = { a = { role_arn = "arn:aws:iam::444455556666:role/x" } } } }
  }

  expect_failures = [var.failure_tests]
}

run "rejects_action_key" {
  command = plan

  variables {
    encryption    = "aws_key"
    failure_tests = { "t" = { description = "x", stop_alarm_arns = ["arn:aws:cloudwatch:eu-west-1:111122223333:alarm:errors"], actions = { A = { id = "aws:fis:wait", parameters = { duration = "PT1M" } } } } }
  }

  expect_failures = [var.failure_tests]
}

run "rejects_action_unknown" {
  command = plan

  variables {
    encryption    = "aws_key"
    failure_tests = { "t" = { description = "x", stop_alarm_arns = ["arn:aws:cloudwatch:eu-west-1:111122223333:alarm:errors"], actions = { a = { id = "aws:ec2:explode", tags = { App = "shop" } } } } }
  }

  expect_failures = [var.failure_tests]
}

run "rejects_action_missing_parameter" {
  command = plan

  variables {
    encryption    = "aws_key"
    failure_tests = { "t" = { description = "x", stop_alarm_arns = ["arn:aws:cloudwatch:eu-west-1:111122223333:alarm:errors"], actions = { a = { id = "aws:fis:wait" } } } }
  }

  expect_failures = [var.failure_tests]
}

run "rejects_action_unknown_parameter" {
  command = plan

  variables {
    encryption    = "aws_key"
    failure_tests = { "t" = { description = "x", stop_alarm_arns = ["arn:aws:cloudwatch:eu-west-1:111122223333:alarm:errors"], actions = { a = { id = "aws:ecs:stop-task", tags = { App = "shop" }, parameters = { speed = "1" } } } } }
  }

  expect_failures = [var.failure_tests]
}

run "rejects_action_duration" {
  command = plan

  variables {
    encryption    = "aws_key"
    failure_tests = { "t" = { description = "x", stop_alarm_arns = ["arn:aws:cloudwatch:eu-west-1:111122223333:alarm:errors"], actions = { a = { id = "aws:fis:wait", parameters = { duration = "10" } } } } }
  }

  expect_failures = [var.failure_tests]
}

run "rejects_action_empty_duration" {
  command = plan

  variables {
    encryption    = "aws_key"
    failure_tests = { "t" = { description = "x", stop_alarm_arns = ["arn:aws:cloudwatch:eu-west-1:111122223333:alarm:errors"], actions = { a = { id = "aws:fis:wait", parameters = { duration = "PT" } } } } }
  }

  expect_failures = [var.failure_tests]
}

run "rejects_action_arn_and_tag" {
  command = plan

  variables {
    encryption    = "aws_key"
    failure_tests = { "t" = { description = "x", stop_alarm_arns = ["arn:aws:cloudwatch:eu-west-1:111122223333:alarm:errors"], actions = { a = { id = "aws:ecs:stop-task", tags = { App = "shop" }, resource_arns = ["arn:aws:ecs:eu-west-1:111122223333:task/a/b"] } } } }
  }

  expect_failures = [var.failure_tests]
}

run "rejects_action_not_arn" {
  command = plan

  variables {
    encryption    = "aws_key"
    failure_tests = { "t" = { description = "x", stop_alarm_arns = ["arn:aws:cloudwatch:eu-west-1:111122223333:alarm:errors"], actions = { a = { id = "aws:ecs:stop-task", resource_arns = ["task"] } } } }
  }

  expect_failures = [var.failure_tests]
}

run "rejects_action_many_arns" {
  command = plan

  variables {
    encryption    = "aws_key"
    failure_tests = { "t" = { description = "x", stop_alarm_arns = ["arn:aws:cloudwatch:eu-west-1:111122223333:alarm:errors"], actions = { a = { id = "aws:ecs:stop-task", resource_arns = [for i in range(6) : "arn:aws:ecs:eu-west-1:111122223333:task/a/b${i}"] } } } }
  }

  expect_failures = [var.failure_tests]
}

run "rejects_action_arn_twice" {
  command = plan

  variables {
    encryption    = "aws_key"
    failure_tests = { "t" = { description = "x", stop_alarm_arns = ["arn:aws:cloudwatch:eu-west-1:111122223333:alarm:errors"], actions = { a = { id = "aws:ecs:stop-task", resource_arns = ["arn:aws:ecs:eu-west-1:111122223333:task/a/b", "arn:aws:ecs:eu-west-1:111122223333:task/a/b"] } } } }
  }

  expect_failures = [var.failure_tests]
}

run "rejects_action_tag_value" {
  command = plan

  variables {
    encryption    = "aws_key"
    failure_tests = { "t" = { description = "x", stop_alarm_arns = ["arn:aws:cloudwatch:eu-west-1:111122223333:alarm:errors"], actions = { a = { id = "aws:ecs:stop-task", tags = { App = join("", [for i in range(257) : "a"]) } } } } }
  }

  expect_failures = [var.failure_tests]
}

run "rejects_action_no_target" {
  command = plan

  variables {
    encryption    = "aws_key"
    failure_tests = { "t" = { description = "x", stop_alarm_arns = ["arn:aws:cloudwatch:eu-west-1:111122223333:alarm:errors"], actions = { a = { id = "aws:ecs:stop-task" } } } }
  }

  expect_failures = [var.failure_tests]
}

run "rejects_action_instances_no_target" {
  command = plan

  variables {
    encryption    = "aws_key"
    failure_tests = { "t" = { description = "x", stop_alarm_arns = ["arn:aws:cloudwatch:eu-west-1:111122223333:alarm:errors"], actions = { a = { id = "aws:ec2:reboot-instances" } } } }
  }

  expect_failures = [var.failure_tests]
}

run "rejects_action_role_by_tag" {
  command = plan

  variables {
    encryption    = "aws_key"
    failure_tests = { "t" = { description = "x", stop_alarm_arns = ["arn:aws:cloudwatch:eu-west-1:111122223333:alarm:errors"], actions = { a = { id = "aws:fis:inject-api-throttle-error", tags = { App = "shop" }, parameters = { duration = "PT1M", service = "ec2", percentage = "10", operations = "DescribeInstances" } } } } }
  }

  expect_failures = [var.failure_tests]
}

run "rejects_action_bucket_by_arn" {
  command = plan

  variables {
    encryption    = "aws_key"
    failure_tests = { "t" = { description = "x", stop_alarm_arns = ["arn:aws:cloudwatch:eu-west-1:111122223333:alarm:errors"], actions = { a = { id = "aws:s3:bucket-pause-replication", resource_arns = ["arn:aws:s3:::shop"], parameters = { duration = "PT1M", region = "eu-central-1" } } } } }
  }

  expect_failures = [var.failure_tests]
}

run "rejects_action_pod_parameters" {
  command = plan

  variables {
    encryption    = "aws_key"
    failure_tests = { "t" = { description = "x", stop_alarm_arns = ["arn:aws:cloudwatch:eu-west-1:111122223333:alarm:errors"], actions = { a = { id = "aws:eks:pod-delete", target_parameters = { namespace = "shop" }, parameters = { kubernetesServiceAccount = "fis" } } } } }
  }

  expect_failures = [var.failure_tests]
}

run "rejects_action_wait_with_target" {
  command = plan

  variables {
    encryption    = "aws_key"
    failure_tests = { "t" = { description = "x", stop_alarm_arns = ["arn:aws:cloudwatch:eu-west-1:111122223333:alarm:errors"], actions = { a = { id = "aws:fis:wait", tags = { App = "shop" }, parameters = { duration = "PT1M" } } } } }
  }

  expect_failures = [var.failure_tests]
}

run "rejects_action_cache_without_zone" {
  command = plan

  variables {
    encryption    = "aws_key"
    failure_tests = { "t" = { description = "x", stop_alarm_arns = ["arn:aws:cloudwatch:eu-west-1:111122223333:alarm:errors"], actions = { a = { id = "aws:elasticache:replicationgroup-interrupt-az-power", tags = { App = "shop" }, parameters = { duration = "PT1M" } } } } }
  }

  expect_failures = [var.failure_tests]
}

run "rejects_action_choose" {
  command = plan

  variables {
    encryption    = "aws_key"
    failure_tests = { "t" = { description = "x", stop_alarm_arns = ["arn:aws:cloudwatch:eu-west-1:111122223333:alarm:errors"], actions = { a = { id = "aws:ecs:stop-task", tags = { App = "shop" }, choose = "PERCENT(101)" } } } }
  }

  expect_failures = [var.failure_tests]
}

run "rejects_action_description" {
  command = plan

  variables {
    encryption    = "aws_key"
    failure_tests = { "t" = { description = "x", stop_alarm_arns = ["arn:aws:cloudwatch:eu-west-1:111122223333:alarm:errors"], actions = { a = { id = "aws:ecs:stop-task", tags = { App = "shop" }, description = "" } } } }
  }

  expect_failures = [var.failure_tests]
}

run "rejects_action_document" {
  command = plan

  variables {
    encryption    = "aws_key"
    failure_tests = { "t" = { description = "x", stop_alarm_arns = ["arn:aws:cloudwatch:eu-west-1:111122223333:alarm:errors"], actions = { a = { id = "aws:ssm:send-command", tags = { App = "shop" }, parameters = { documentArn = "AWSFIS-Run-CPU-Stress", duration = "PT1M" } } } } }
  }

  expect_failures = [var.failure_tests]
}

run "rejects_lambda_without_config" {
  command = plan

  variables {
    encryption    = "aws_key"
    failure_tests = { "t" = { description = "x", stop_alarm_arns = ["arn:aws:cloudwatch:eu-west-1:111122223333:alarm:errors"], actions = { a = { id = "aws:lambda:invocation-add-delay", tags = { App = "shop" }, parameters = { duration = "PT1M" } } } } }
  }

  expect_failures = [var.failure_tests]
}

run "rejects_lambda_config_not_used" {
  command = plan

  variables {
    encryption    = "aws_key"
    failure_tests = { "t" = { description = "x", stop_alarm_arns = ["arn:aws:cloudwatch:eu-west-1:111122223333:alarm:errors"], lambda_config_arn = "arn:aws:s3:::faults/config/", actions = { wait = { id = "aws:fis:wait", parameters = { duration = "PT1M" } } } } }
  }

  expect_failures = [var.failure_tests]
}

run "rejects_lambda_config_name" {
  command = plan

  variables {
    encryption    = "aws_key"
    failure_tests = { "t" = { description = "x", stop_alarm_arns = ["arn:aws:cloudwatch:eu-west-1:111122223333:alarm:errors"], lambda_config_arn = "faults", actions = { a = { id = "aws:lambda:invocation-add-delay", tags = { App = "shop" }, parameters = { duration = "PT1M" } } } } }
  }

  expect_failures = [var.failure_tests]
}

run "rejects_test_other_role" {
  command = plan

  variables {
    encryption    = "aws_key"
    failure_tests = { "t" = { description = "x", stop_alarm_arns = ["arn:aws:cloudwatch:eu-west-1:111122223333:alarm:errors"], other_account_roles = { a = { role_arn = "x" } }, actions = { wait = { id = "aws:fis:wait", parameters = { duration = "PT1M" } } } } }
  }

  expect_failures = [var.failure_tests]
}

run "rejects_test_other_account_twice" {
  command = plan

  variables {
    encryption    = "aws_key"
    failure_tests = { "t" = { description = "x", stop_alarm_arns = ["arn:aws:cloudwatch:eu-west-1:111122223333:alarm:errors"], other_account_roles = { a = { role_arn = "arn:aws:iam::444455556666:role/x" }, b = { role_arn = "arn:aws:iam::444455556666:role/y" } }, actions = { wait = { id = "aws:fis:wait", parameters = { duration = "PT1M" } } } } }
  }

  expect_failures = [var.failure_tests]
}

run "rejects_report_bucket" {
  command = plan

  variables {
    encryption    = "aws_key"
    failure_tests = { "t" = { description = "x", stop_alarm_arns = ["arn:aws:cloudwatch:eu-west-1:111122223333:alarm:errors"], report = { bucket_name = "A", prefix = "x" }, actions = { wait = { id = "aws:fis:wait", parameters = { duration = "PT1M" } } } } }
  }

  expect_failures = [var.failure_tests]
}

run "rejects_report_prefix" {
  command = plan

  variables {
    encryption    = "aws_key"
    failure_tests = { "t" = { description = "x", stop_alarm_arns = ["arn:aws:cloudwatch:eu-west-1:111122223333:alarm:errors"], report = { bucket_name = "reports", prefix = "x/" }, actions = { wait = { id = "aws:fis:wait", parameters = { duration = "PT1M" } } } } }
  }

  expect_failures = [var.failure_tests]
}

run "rejects_report_minutes_before" {
  command = plan

  variables {
    encryption    = "aws_key"
    failure_tests = { "t" = { description = "x", stop_alarm_arns = ["arn:aws:cloudwatch:eu-west-1:111122223333:alarm:errors"], report = { bucket_name = "reports", prefix = "x", minutes_before = 31 }, actions = { wait = { id = "aws:fis:wait", parameters = { duration = "PT1M" } } } } }
  }

  expect_failures = [var.failure_tests]
}

run "rejects_report_minutes_after" {
  command = plan

  variables {
    encryption    = "aws_key"
    failure_tests = { "t" = { description = "x", stop_alarm_arns = ["arn:aws:cloudwatch:eu-west-1:111122223333:alarm:errors"], report = { bucket_name = "reports", prefix = "x", minutes_after = 121 }, actions = { wait = { id = "aws:fis:wait", parameters = { duration = "PT1M" } } } } }
  }

  expect_failures = [var.failure_tests]
}

run "rejects_report_dashboard" {
  command = plan

  variables {
    encryption    = "aws_key"
    failure_tests = { "t" = { description = "x", stop_alarm_arns = ["arn:aws:cloudwatch:eu-west-1:111122223333:alarm:errors"], report = { bucket_name = "reports", prefix = "x", dashboard_arn = "shop" }, actions = { wait = { id = "aws:fis:wait", parameters = { duration = "PT1M" } } } } }
  }

  expect_failures = [var.failure_tests]
}

run "rejects_report_key" {
  command = plan

  variables {
    encryption    = "aws_key"
    failure_tests = { "t" = { description = "x", stop_alarm_arns = ["arn:aws:cloudwatch:eu-west-1:111122223333:alarm:errors"], report = { bucket_name = "reports", prefix = "x", kms_key_arn = "alias/x" }, actions = { wait = { id = "aws:fis:wait", parameters = { duration = "PT1M" } } } } }
  }

  expect_failures = [var.failure_tests]
}

run "rejects_test_role" {
  command = plan

  variables {
    encryption    = "aws_key"
    failure_tests = { "t" = { description = "x", stop_alarm_arns = ["arn:aws:cloudwatch:eu-west-1:111122223333:alarm:errors"], role = { arn = "x" }, actions = { wait = { id = "aws:fis:wait", parameters = { duration = "PT1M" } } } } }
  }

  expect_failures = [var.failure_tests]
}

run "rejects_test_policy" {
  command = plan

  variables {
    encryption    = "aws_key"
    failure_tests = { "t" = { description = "x", stop_alarm_arns = ["arn:aws:cloudwatch:eu-west-1:111122223333:alarm:errors"], managed_policy_arns = ["x"], actions = { wait = { id = "aws:fis:wait", parameters = { duration = "PT1M" } } } } }
  }

  expect_failures = [var.failure_tests]
}

run "rejects_test_policy_twice" {
  command = plan

  variables {
    encryption    = "aws_key"
    failure_tests = { "t" = { description = "x", stop_alarm_arns = ["arn:aws:cloudwatch:eu-west-1:111122223333:alarm:errors"], managed_policy_arns = ["arn:aws:iam::111122223333:policy/a", "arn:aws:iam::111122223333:policy/a"], actions = { wait = { id = "aws:fis:wait", parameters = { duration = "PT1M" } } } } }
  }

  expect_failures = [var.failure_tests]
}

run "rejects_test_boundary" {
  command = plan

  variables {
    encryption    = "aws_key"
    failure_tests = { "t" = { description = "x", stop_alarm_arns = ["arn:aws:cloudwatch:eu-west-1:111122223333:alarm:errors"], permissions_boundary_arn = "x", actions = { wait = { id = "aws:fis:wait", parameters = { duration = "PT1M" } } } } }
  }

  expect_failures = [var.failure_tests]
}

run "rejects_test_policy_with_own_role" {
  command = plan

  variables {
    encryption    = "aws_key"
    failure_tests = { "t" = { description = "x", stop_alarm_arns = ["arn:aws:cloudwatch:eu-west-1:111122223333:alarm:errors"], role = { arn = "arn:aws:iam::111122223333:role/x" }, managed_policy_arns = ["arn:aws:iam::111122223333:policy/a"], actions = { wait = { id = "aws:fis:wait", parameters = { duration = "PT1M" } } } } }
  }

  expect_failures = [var.failure_tests]
}

run "rejects_test_boundary_with_own_role" {
  command = plan

  variables {
    encryption    = "aws_key"
    failure_tests = { "t" = { description = "x", stop_alarm_arns = ["arn:aws:cloudwatch:eu-west-1:111122223333:alarm:errors"], role = { arn = "arn:aws:iam::111122223333:role/x" }, permissions_boundary_arn = "arn:aws:iam::111122223333:policy/a", actions = { wait = { id = "aws:fis:wait", parameters = { duration = "PT1M" } } } } }
  }

  expect_failures = [var.failure_tests]
}

run "rejects_start_after_unknown" {
  command = plan

  variables {
    encryption    = "aws_key"
    failure_tests = { "t" = { description = "x", stop_alarm_arns = ["arn:aws:cloudwatch:eu-west-1:111122223333:alarm:errors"], actions = { a = { id = "aws:fis:wait", parameters = { duration = "PT1M" }, start_after = ["b"] } } } }
  }

  expect_failures = [aws_fis_experiment_template.this]
}

run "rejects_start_after_itself" {
  command = plan

  variables {
    encryption    = "aws_key"
    failure_tests = { "t" = { description = "x", stop_alarm_arns = ["arn:aws:cloudwatch:eu-west-1:111122223333:alarm:errors"], actions = { a = { id = "aws:fis:wait", parameters = { duration = "PT1M" }, start_after = ["a"] } } } }
  }

  expect_failures = [aws_fis_experiment_template.this]
}

run "rejects_many_actions" {
  command = plan

  variables {
    encryption    = "aws_key"
    failure_tests = { "t" = { description = "x", stop_alarm_arns = ["arn:aws:cloudwatch:eu-west-1:111122223333:alarm:errors"], actions = { for i in range(21) : "a${i}" => { id = "aws:fis:wait", parameters = { duration = "PT1M" } } } } }
  }

  expect_failures = [aws_fis_experiment_template.this]
}

run "rejects_test_logs_retention" {
  command = plan

  variables {
    failure_test_logs = { retention_in_days = 8 }
  }

  expect_failures = [var.failure_test_logs]
}

run "rejects_key_missing_for_logs" {
  command = plan

  variables {
    failure_test_logs = { create = true }
    failure_tests     = { t = { description = "x", stop_alarm_arns = ["arn:aws:cloudwatch:eu-west-1:111122223333:alarm:errors"], actions = { wait = { id = "aws:fis:wait", parameters = { duration = "PT1M" } } } } }
  }

  expect_failures = [var.kms_key_arn]
}

run "alerts_on" {
  command = apply

  variables {
    encryption    = "aws_key"
    services      = { api = { regions = ["eu-west-1"] } }
    failure_tests = { wait = { description = "x", run_without_stop_alarm = true, actions = { wait = { id = "aws:fis:wait", parameters = { duration = "PT1M" } } } } }
    alerts        = { team = { sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:alerts", events = ["assessment", "dependency", "test"] }, night = { sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:alerts", events = ["test"], enabled = false } }
  }

  assert {
    condition     = join(",", keys(output.alert_rule_arns)) == "night/test,team/assessment,team/dependency,team/test" && aws_cloudwatch_event_rule.alert["team/test"].name == "shop-dev-rh-resilience-hub-team-test" && aws_cloudwatch_event_rule.alert["team/test"].event_bus_name == "default" && aws_cloudwatch_event_rule.alert["team/test"].state == "ENABLED" && aws_cloudwatch_event_rule.alert["night/test"].state == "DISABLED" && aws_cloudwatch_event_rule.alert["team/test"].tags["Name"] == "shop-dev-rh-resilience-hub-team-test"
    error_message = "There must be a rule for each event."
  }

  assert {
    condition     = aws_cloudwatch_event_target.alert["team/test"].arn == "arn:aws:sns:eu-west-1:111122223333:alerts" && aws_cloudwatch_event_target.alert["team/test"].event_bus_name == "default" && alltrue([for target in aws_cloudwatch_event_target.alert : startswith(target.input_transformer[0].input_template, "\"") && endswith(target.input_transformer[0].input_template, "\"") && alltrue([for name in flatten(regexall("<([a-z]+)>", target.input_transformer[0].input_template)) : contains(keys(target.input_transformer[0].input_paths), name)])])
    error_message = "Each message must have a path for every word in it."
  }

  assert {
    condition     = jsondecode(aws_cloudwatch_event_rule.alert["team/assessment"].event_pattern) == jsondecode(jsonencode({ source = ["aws.resiliencehub"], detail-type = ["Failure Mode Assessment Failed"], resources = [{ prefix = "arn:aws:resiliencehub:eu-west-1:111122223333:service/shop-dev-rh-" }] })) && jsondecode(aws_cloudwatch_event_rule.alert["team/dependency"].event_pattern) == jsondecode(jsonencode({ source = ["aws.resiliencehub"], detail-type = ["New Dependency Discovered"], resources = [{ prefix = "arn:aws:resiliencehub:eu-west-1:111122223333:service/shop-dev-rh-" }] })) && jsondecode(aws_cloudwatch_event_rule.alert["team/test"].event_pattern) == jsondecode(jsonencode({ source = ["aws.fis"], detail-type = ["FIS Experiment State Change"], detail = { experiment-template-id = ["EXT123AbCdEfGhIjK"], new-state = { status = ["failed", "stopped"] } } }))
    error_message = "Each rule must fit only services and tests of this module."
  }
}

run "alerts_default_events" {
  command = plan

  variables {
    encryption    = "aws_key"
    services      = { api = { regions = ["eu-west-1"] } }
    failure_tests = { wait = { description = "x", run_without_stop_alarm = true, actions = { wait = { id = "aws:fis:wait", parameters = { duration = "PT1M" } } } } }
    alerts        = { team = { sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:alerts" } }
  }

  assert {
    condition     = join(",", keys(aws_cloudwatch_event_rule.alert)) == "team/assessment,team/test"
    error_message = "The default events must be right."
  }
}

run "alerts_off" {
  command = plan

  assert {
    condition     = length(aws_cloudwatch_event_rule.alert) + length(aws_cloudwatch_event_target.alert) == 0
    error_message = "Alerts must be off by default."
  }
}

run "alerts_key" {
  command = plan

  variables {
    alerts = { Team = { sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:alerts" } }
  }

  expect_failures = [var.alerts]
}

run "alerts_long_key" {
  command = plan

  variables {
    alerts = { aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa = { sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:alerts" } }
  }

  expect_failures = [var.alerts]
}

run "alerts_fifo" {
  command = plan

  variables {
    alerts = { team = { sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:alerts.fifo" } }
  }

  expect_failures = [var.alerts]
}

run "alerts_no_event" {
  command = plan

  variables {
    alerts = { team = { sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:alerts", events = [] } }
  }

  expect_failures = [var.alerts]
}

run "alerts_unknown_event" {
  command = plan

  variables {
    alerts = { team = { sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:alerts", events = ["other"] } }
  }

  expect_failures = [var.alerts]
}

run "alerts_without_resources" {
  command = plan

  variables {
    alerts = { team = { sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:alerts" } }
  }

  assert {
    condition     = length(aws_cloudwatch_event_rule.alert) == 0
    error_message = "Without a service or test there is nothing to watch."
  }
}

run "test_schedule" {
  command = apply

  variables {
    kms_key_arn       = "arn:aws:kms:eu-west-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
    failure_test_logs = { create = false }
    failure_tests = {
      monthly = { description = "x", stop_alarm_arns = ["arn:aws:cloudwatch:eu-west-1:111122223333:alarm:errors"], actions = { wait = { id = "aws:fis:wait", parameters = { duration = "PT1M" } } }, schedule = { expression = "cron(0 10 ? * TUE#1 *)", timezone = "Europe/Berlin" } }
      paused  = { description = "x", stop_alarm_arns = ["arn:aws:cloudwatch:eu-west-1:111122223333:alarm:errors"], actions = { wait = { id = "aws:fis:wait", parameters = { duration = "PT1M" } } }, schedule = { expression = "rate(7 days)", enabled = false } }
      by-hand = { description = "x", stop_alarm_arns = ["arn:aws:cloudwatch:eu-west-1:111122223333:alarm:errors"], actions = { wait = { id = "aws:fis:wait", parameters = { duration = "PT1M" } } } }
    }
  }

  assert {
    condition     = join(",", keys(aws_scheduler_schedule.failure_test)) == "monthly,paused" && aws_scheduler_schedule.failure_test["monthly"].schedule_expression == "cron(0 10 ? * TUE#1 *)" && aws_scheduler_schedule.failure_test["monthly"].schedule_expression_timezone == "Europe/Berlin" && aws_scheduler_schedule.failure_test["monthly"].state == "ENABLED" && aws_scheduler_schedule.failure_test["paused"].state == "DISABLED" && aws_scheduler_schedule.failure_test["paused"].schedule_expression_timezone == "UTC" && aws_scheduler_schedule.failure_test["monthly"].kms_key_arn == "arn:aws:kms:eu-west-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab" && aws_scheduler_schedule.failure_test["monthly"].name == "shop-dev-rh-monthly"
    error_message = "Only tests with a schedule may start by themselves."
  }

  assert {
    condition     = aws_scheduler_schedule.failure_test["monthly"].target[0].arn == "arn:aws:scheduler:::aws-sdk:fis:startExperiment" && aws_scheduler_schedule.failure_test["monthly"].target[0].input == "{\"ClientToken\":\"<aws.scheduler.execution-id>\",\"ExperimentTemplateId\":\"EXT123AbCdEfGhIjK\"}" && aws_scheduler_schedule.failure_test["monthly"].target[0].retry_policy[0].maximum_retry_attempts == 0 && aws_scheduler_schedule.failure_test["monthly"].flexible_time_window[0].mode == "OFF"
    error_message = "The schedule must start this test once, and never late."
  }

  assert {
    condition     = jsonencode(local.failure_schedule_statements["monthly"]) == jsonencode({ ReadSchedule = { actions = ["kms:Decrypt"], resources = ["arn:aws:kms:eu-west-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"] }, StartTest = { actions = ["fis:StartExperiment"], resources = ["arn:aws:fis:eu-west-1:111122223333:experiment-template/EXT123AbCdEfGhIjK", "arn:aws:fis:eu-west-1:111122223333:experiment/*"] } })
    error_message = "The role may start only this test."
  }
}

run "rejects_schedule_expression" {
  command = plan

  variables {
    encryption    = "aws_key"
    failure_tests = { t = { description = "x", stop_alarm_arns = ["arn:aws:cloudwatch:eu-west-1:111122223333:alarm:errors"], actions = { wait = { id = "aws:fis:wait", parameters = { duration = "PT1M" } } }, schedule = { expression = "every day" } } }
  }

  expect_failures = [var.failure_tests]
}

run "rejects_schedule_timezone" {
  command = plan

  variables {
    encryption    = "aws_key"
    failure_tests = { t = { description = "x", stop_alarm_arns = ["arn:aws:cloudwatch:eu-west-1:111122223333:alarm:errors"], actions = { wait = { id = "aws:fis:wait", parameters = { duration = "PT1M" } } }, schedule = { expression = "rate(7 days)", timezone = "" } } }
  }

  expect_failures = [var.failure_tests]
}

run "rejects_schedule_without_stop_alarm" {
  command = plan

  variables {
    encryption    = "aws_key"
    failure_tests = { t = { description = "x", run_without_stop_alarm = true, actions = { wait = { id = "aws:fis:wait", parameters = { duration = "PT1M" } } }, schedule = { expression = "rate(7 days)" } } }
  }

  expect_failures = [var.failure_tests]
}

run "rejects_schedule_without_key" {
  command = plan

  variables {
    failure_test_logs = { create = false }
    failure_tests     = { t = { description = "x", stop_alarm_arns = ["arn:aws:cloudwatch:eu-west-1:111122223333:alarm:errors"], actions = { wait = { id = "aws:fis:wait", parameters = { duration = "PT1M" } } }, schedule = { expression = "rate(7 days)" } } }
  }

  expect_failures = [var.kms_key_arn]
}

run "test_schedule_own_role" {
  command = plan

  variables {
    encryption = "aws_key"

    failure_tests = {
      monthly = { description = "x", stop_alarm_arns = ["arn:aws:cloudwatch:eu-west-1:111122223333:alarm:errors"], actions = { wait = { id = "aws:fis:wait", parameters = { duration = "PT1M" } } }, schedule = { expression = "cron(0 10 ? * TUE#1 *)", role = { arn = "arn:aws:iam::111122223333:role/own" } } }
    }
  }

  assert {
    condition     = length(module.failure_schedule_role) == 0 && aws_scheduler_schedule.failure_test["monthly"].target[0].role_arn == "arn:aws:iam::111122223333:role/own"
    error_message = "The schedule must use the role of the caller, and the module must create none."
  }
}
