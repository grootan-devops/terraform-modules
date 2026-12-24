resource "aws_scheduler_schedule_group" "this" {
  name = local.rendered_name
  tags = local.tags
}

resource "aws_scheduler_schedule" "this" {
  for_each = var.schedules

  name                         = "${local.rendered_name}-${each.key}"
  group_name                   = aws_scheduler_schedule_group.this.name
  description                  = each.value.description
  schedule_expression          = each.value.expression
  schedule_expression_timezone = each.value.timezone
  start_date                   = each.value.start_date
  end_date                     = each.value.end_date
  state                        = each.value.enabled ? "ENABLED" : "DISABLED"
  action_after_completion      = each.value.delete_after_completion ? "DELETE" : "NONE"
  kms_key_arn                  = var.encryption == "customer_key" ? var.kms_key_arn : null

  flexible_time_window {
    mode                      = each.value.flexible_window_minutes == null ? "OFF" : "FLEXIBLE"
    maximum_window_in_minutes = each.value.flexible_window_minutes
  }

  target {
    arn      = local.target_arns[each.key]
    role_arn = local.role_arn
    input    = each.value.target.input

    retry_policy {
      maximum_event_age_in_seconds = each.value.retry.max_age_seconds
      maximum_retry_attempts       = each.value.retry.max_attempts
    }

    dynamic "dead_letter_config" {
      for_each = each.value.dead_letter_queue == null ? [] : [each.value.dead_letter_queue]

      content {
        arn = dead_letter_config.value.arn
      }
    }

    dynamic "sqs_parameters" {
      for_each = each.value.target.sqs == null ? [] : [each.value.target.sqs]

      content {
        message_group_id = sqs_parameters.value.message_group_id
      }
    }

    dynamic "kinesis_parameters" {
      for_each = each.value.target.kinesis == null ? [] : [each.value.target.kinesis]

      content {
        partition_key = kinesis_parameters.value.partition_key
      }
    }

    dynamic "eventbridge_parameters" {
      for_each = each.value.target.event == null ? [] : [each.value.target.event]

      content {
        source      = eventbridge_parameters.value.source
        detail_type = eventbridge_parameters.value.detail_type
      }
    }

    dynamic "sagemaker_pipeline_parameters" {
      for_each = each.value.target.sagemaker == null ? [] : [each.value.target.sagemaker]

      content {
        dynamic "pipeline_parameter" {
          for_each = sagemaker_pipeline_parameters.value.parameters

          content {
            name  = pipeline_parameter.key
            value = pipeline_parameter.value
          }
        }
      }
    }

    dynamic "ecs_parameters" {
      for_each = each.value.target.ecs == null ? [] : [each.value.target.ecs]

      content {
        task_definition_arn     = ecs_parameters.value.task_definition_arn
        task_count              = ecs_parameters.value.task_count
        launch_type             = ecs_parameters.value.launch_type
        platform_version        = ecs_parameters.value.platform_version
        group                   = ecs_parameters.value.group
        reference_id            = ecs_parameters.value.reference_id
        propagate_tags          = ecs_parameters.value.propagate_tags ? "TASK_DEFINITION" : null
        enable_ecs_managed_tags = ecs_parameters.value.managed_tags
        enable_execute_command  = ecs_parameters.value.execute_command
        tags                    = ecs_parameters.value.tags

        dynamic "capacity_provider_strategy" {
          for_each = ecs_parameters.value.capacity_providers

          content {
            capacity_provider = capacity_provider_strategy.key
            weight            = capacity_provider_strategy.value.weight
            base              = capacity_provider_strategy.value.base
          }
        }

        dynamic "network_configuration" {
          for_each = ecs_parameters.value.network == null ? [] : [ecs_parameters.value.network]

          content {
            subnets          = network_configuration.value.subnet_ids
            security_groups  = network_configuration.value.security_group_ids
            assign_public_ip = network_configuration.value.assign_public_ip
          }
        }

        dynamic "placement_constraints" {
          for_each = ecs_parameters.value.placement_constraints

          content {
            type       = placement_constraints.value.type
            expression = placement_constraints.value.expression
          }
        }

        dynamic "placement_strategy" {
          for_each = ecs_parameters.value.placement_strategies

          content {
            type  = placement_strategy.value.type
            field = placement_strategy.value.field
          }
        }
      }
    }
  }

  lifecycle {
    precondition {
      condition     = each.value.target.universal != null || split(":", local.target_arns[each.key])[3] == data.aws_region.current.region
      error_message = "The target of ${each.key} must be in ${data.aws_region.current.region}, like the schedule. Got ${local.target_arns[each.key]}."
    }

    precondition {
      condition     = each.value.dead_letter_queue == null || try(split(":", each.value.dead_letter_queue.arn)[3], data.aws_region.current.region) == data.aws_region.current.region
      error_message = "The dead-letter queue of ${each.key} must be in ${data.aws_region.current.region}, like the schedule. Got ${try(each.value.dead_letter_queue.arn, "null")}."
    }
  }

  depends_on = [module.role, data.aws_kms_key.this]
}
