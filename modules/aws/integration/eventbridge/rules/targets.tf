resource "aws_lambda_permission" "this" {
  for_each = { for key, target in local.targets : key => target if target.type == "lambda" && !target.use_role }

  statement_id  = local.permission_ids[each.key]
  action        = "lambda:InvokeFunction"
  function_name = join(":", slice(split(":", each.value.arn), 0, 7))
  qualifier     = try(split(":", each.value.arn)[7], null)
  principal     = "events.amazonaws.com"
  source_arn    = aws_cloudwatch_event_rule.this[each.value.rule].arn

  lifecycle {
    precondition {
      condition     = split(":", each.value.arn)[4] == data.aws_caller_identity.current.account_id
      error_message = "The function of ${each.key} is in another account. Set use_role = true, and allow ${data.aws_caller_identity.current.account_id} in the policy of the function. Got ${each.value.arn}."
    }
  }
}

resource "aws_cloudwatch_event_target" "this" {
  for_each = local.targets

  rule           = aws_cloudwatch_event_rule.this[each.value.rule].name
  event_bus_name = local.created_bus_name
  target_id      = each.value.label
  arn            = local.target_arns[each.key]
  role_arn       = each.value.has_role ? local.role_arn : null
  input          = each.value.input
  input_path     = each.value.input_path

  retry_policy {
    maximum_event_age_in_seconds = each.value.retry.max_age_seconds
    maximum_retry_attempts       = each.value.retry.max_attempts
  }

  dynamic "input_transformer" {
    for_each = each.value.input_transformer == null ? [] : [each.value.input_transformer]

    content {
      input_paths    = input_transformer.value.paths
      input_template = input_transformer.value.template
    }
  }

  dynamic "dead_letter_config" {
    for_each = each.value.dead_letter_queue == null ? [] : [each.value.dead_letter_queue]

    content {
      arn = dead_letter_config.value.arn
    }
  }

  dynamic "sqs_target" {
    for_each = each.value.sqs == null ? [] : [each.value.sqs]

    content {
      message_group_id = sqs_target.value.message_group_id
    }
  }

  dynamic "kinesis_target" {
    for_each = each.value.kinesis == null ? [] : [each.value.kinesis]

    content {
      partition_key_path = kinesis_target.value.partition_key_path
    }
  }

  dynamic "http_target" {
    for_each = each.value.http == null ? [] : [each.value.http]

    content {
      header_parameters       = http_target.value.headers
      path_parameter_values   = http_target.value.path_values
      query_string_parameters = http_target.value.query
    }
  }

  dynamic "batch_target" {
    for_each = each.value.batch == null ? [] : [each.value.batch]

    content {
      job_definition = batch_target.value.job_definition_arn
      job_name       = batch_target.value.job_name
      array_size     = batch_target.value.array_size
      job_attempts   = batch_target.value.attempts
    }
  }

  dynamic "ecs_target" {
    for_each = each.value.ecs == null ? [] : [each.value.ecs]

    content {
      task_definition_arn     = ecs_target.value.task_definition_arn
      task_count              = ecs_target.value.task_count
      launch_type             = ecs_target.value.launch_type
      platform_version        = ecs_target.value.platform_version
      group                   = ecs_target.value.group
      propagate_tags          = ecs_target.value.propagate_tags ? "TASK_DEFINITION" : null
      enable_ecs_managed_tags = ecs_target.value.managed_tags
      enable_execute_command  = ecs_target.value.execute_command
      tags                    = ecs_target.value.tags

      dynamic "capacity_provider_strategy" {
        for_each = ecs_target.value.capacity_providers

        content {
          capacity_provider = capacity_provider_strategy.key
          weight            = capacity_provider_strategy.value.weight
          base              = capacity_provider_strategy.value.base
        }
      }

      dynamic "network_configuration" {
        for_each = ecs_target.value.network == null ? [] : [ecs_target.value.network]

        content {
          subnets          = network_configuration.value.subnet_ids
          security_groups  = network_configuration.value.security_group_ids
          assign_public_ip = network_configuration.value.assign_public_ip
        }
      }

      dynamic "placement_constraint" {
        for_each = ecs_target.value.placement_constraints

        content {
          type       = placement_constraint.value.type
          expression = placement_constraint.value.expression
        }
      }

      dynamic "ordered_placement_strategy" {
        for_each = ecs_target.value.placement_strategies

        content {
          type  = ordered_placement_strategy.value.type
          field = ordered_placement_strategy.value.field
        }
      }
    }
  }

  dynamic "run_command_targets" {
    for_each = each.value.run_command == null ? {} : merge(
      length(each.value.run_command.instance_ids) == 0 ? {} : { InstanceIds = each.value.run_command.instance_ids },
      { for tag, values in each.value.run_command.instance_tags : "tag:${tag}" => values },
    )

    content {
      key    = run_command_targets.key
      values = run_command_targets.value
    }
  }

  dynamic "redshift_target" {
    for_each = each.value.redshift == null ? [] : [each.value.redshift]

    content {
      database            = redshift_target.value.database
      db_user             = redshift_target.value.db_user
      secrets_manager_arn = redshift_target.value.secret_arn
      sql                 = redshift_target.value.sql
      statement_name      = aws_cloudwatch_event_rule.this[each.value.rule].name
      with_event          = redshift_target.value.send_event
    }
  }

  dynamic "sagemaker_pipeline_target" {
    for_each = each.value.sagemaker == null ? [] : [each.value.sagemaker]

    content {
      dynamic "pipeline_parameter_list" {
        for_each = sagemaker_pipeline_target.value.parameters

        content {
          name  = pipeline_parameter_list.key
          value = pipeline_parameter_list.value
        }
      }
    }
  }

  dynamic "appsync_target" {
    for_each = each.value.appsync == null ? [] : [each.value.appsync]

    content {
      graphql_operation = appsync_target.value.mutation
    }
  }

  lifecycle {
    precondition {
      condition     = contains(["", "amazon", data.aws_caller_identity.current.account_id], split(":", local.target_arns[each.key])[4]) || (local.target_types[each.value.type].other_account && each.value.has_role)
      error_message = "The target of ${each.key} is in another account. AWS allows this for ${join(", ", [for type, settings in local.target_types : type if settings.other_account])}, and only with a role: set use_role = true. Got ${local.target_arns[each.key]}."
    }

    precondition {
      condition     = split(":", local.target_arns[each.key])[3] == data.aws_region.current.region || (each.value.type == "event-bus" && strcontains(local.target_arns[each.key], ":event-bus/"))
      error_message = "The target of ${each.key} must be in ${data.aws_region.current.region}, like the rule. Only a default or classic event bus may be in another Region. Got ${local.target_arns[each.key]}."
    }

    precondition {
      condition     = each.value.dead_letter_queue == null || try(split(":", each.value.dead_letter_queue.arn)[3], data.aws_region.current.region) == data.aws_region.current.region
      error_message = "The dead-letter queue of ${each.key} must be in ${data.aws_region.current.region}, like the rule. Got ${try(each.value.dead_letter_queue.arn, "null")}."
    }
  }

  depends_on = [module.target_role, aws_lambda_permission.this]
}
