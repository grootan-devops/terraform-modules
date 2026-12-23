module "failure_test_logs" {
  source = "../../observability/cloudwatch/log-group"
  count  = local.failure_logs_created ? 1 : 0

  application       = var.application
  environment       = var.environment
  name              = "${var.name}-failure-tests"
  tags              = var.tags
  log_group_name    = "/aws/vendedlogs/fis/${local.rendered_name}/failure-tests"
  retention_in_days = var.failure_test_logs.retention_in_days
  encryption        = var.encryption
  kms_key_arn       = local.kms_key_arn
}

module "failure_test_role" {
  source   = "../../security/iam/role"
  for_each = local.failure_role_statements

  application              = var.application
  environment              = var.environment
  name                     = "${var.name}-resilience-hub-${each.key}-test-${data.aws_region.current.region}"
  description              = "Lets AWS Fault Injection Service run the failure test ${each.key}."
  tags                     = var.tags
  trusted_services         = ["fis.amazonaws.com"]
  managed_policy_arns      = var.failure_tests[each.key].managed_policy_arns
  permissions_boundary_arn = var.failure_tests[each.key].permissions_boundary_arn

  trust_conditions = {
    "fis.amazonaws.com" = {
      source_accounts = [local.account_id]
      source_arns     = ["arn:${local.partition}:fis:${local.region}:${local.account_id}:experiment/*"]
    }
  }

  inline_policies = {
    for key in local.failure_role_needs_policy[each.key] ? ["test"] : [] : key => { statements = each.value }
  }
}

resource "aws_fis_experiment_template" "this" {
  for_each = var.failure_tests

  description = each.value.description
  role_arn    = each.value.role == null ? module.failure_test_role[each.key].arn : each.value.role.arn
  tags        = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })

  dynamic "action" {
    for_each = local.failure_test_actions[each.key]

    content {
      name        = action.key
      action_id   = action.value.id
      description = action.value.description
      start_after = length(action.value.start_after) > 0 ? action.value.start_after : null

      dynamic "parameter" {
        for_each = action.value.parameters

        content {
          key   = parameter.key
          value = parameter.value
        }
      }

      dynamic "target" {
        for_each = action.value.target == null ? [] : [action.value.target]

        content {
          key   = target.value
          value = action.key
        }
      }
    }
  }

  dynamic "target" {
    for_each = { for name, action in local.failure_test_actions[each.key] : name => action if action.target != null }

    content {
      name           = target.key
      resource_type  = target.value.type
      selection_mode = target.value.choose
      resource_arns  = length(target.value.resource_arns) > 0 ? target.value.resource_arns : null
      parameters     = length(target.value.target_parameters) > 0 ? target.value.target_parameters : null

      dynamic "resource_tag" {
        for_each = target.value.tags

        content {
          key   = resource_tag.key
          value = resource_tag.value
        }
      }

      dynamic "filter" {
        for_each = target.value.filters

        content {
          path   = filter.key
          values = filter.value
        }
      }
    }
  }

  dynamic "stop_condition" {
    for_each = each.value.stop_alarm_arns

    content {
      source = "aws:cloudwatch:alarm"
      value  = stop_condition.value
    }
  }

  dynamic "stop_condition" {
    for_each = each.value.run_without_stop_alarm ? ["none"] : []

    content {
      source = stop_condition.value
    }
  }

  experiment_options {
    account_targeting            = length(each.value.other_account_roles) > 0 ? "multi-account" : "single-account"
    empty_target_resolution_mode = coalesce(each.value.skip_missing_targets, each.value.ready_made != null) ? "skip" : "fail"
  }

  dynamic "log_configuration" {
    for_each = module.failure_test_logs

    content {
      log_schema_version = 2

      cloudwatch_logs_configuration {
        log_group_arn = "${log_configuration.value.arn}:*"
      }
    }
  }

  dynamic "experiment_report_configuration" {
    for_each = each.value.report == null ? [] : [each.value.report]

    content {
      pre_experiment_duration  = "PT${experiment_report_configuration.value.minutes_before}M"
      post_experiment_duration = "PT${experiment_report_configuration.value.minutes_after}M"

      dynamic "data_sources" {
        for_each = experiment_report_configuration.value.dashboard_arn == null ? [] : [experiment_report_configuration.value.dashboard_arn]

        content {
          cloudwatch_dashboard {
            dashboard_arn = data_sources.value
          }
        }
      }

      outputs {
        s3_configuration {
          bucket_name = experiment_report_configuration.value.bucket_name
          prefix      = experiment_report_configuration.value.prefix
        }
      }
    }
  }

  lifecycle {
    precondition {
      condition     = length(local.failure_test_actions[each.key]) >= 1 && length(local.failure_test_actions[each.key]) <= 20
      error_message = "failure_tests[\"${each.key}\"] has ${length(local.failure_test_actions[each.key])} actions, with those of ready_made. Allowed: 1 to 20."
    }

    precondition {
      condition     = alltrue([for name, action in local.failure_test_actions[each.key] : length(setsubtract(action.start_after, setsubtract(keys(local.failure_test_actions[each.key]), [name]))) == 0])
      error_message = "failure_tests[\"${each.key}\"] has a start_after that names no other action of the test. Actions: ${join(", ", keys(local.failure_test_actions[each.key]))}."
    }
  }

  depends_on = [module.failure_test_role]
}

resource "aws_fis_target_account_configuration" "this" {
  for_each = local.failure_test_accounts

  experiment_template_id = aws_fis_experiment_template.this[each.value.test].id
  account_id             = split(":", each.value.role_arn)[4]
  role_arn               = each.value.role_arn
  description            = each.value.description
}

resource "aws_fis_safety_lever_state" "this" {
  count = var.safety_lever == null ? 0 : 1

  state {
    status = var.safety_lever.stop_all ? "engaged" : "disengaged"
    reason = var.safety_lever.reason
  }
}
