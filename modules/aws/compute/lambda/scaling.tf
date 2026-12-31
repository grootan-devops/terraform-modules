resource "terraform_data" "scaling_switch" {
  count = var.provisioned_concurrency == null ? 0 : 1

  triggers_replace = var.provisioned_scaling != null
}

resource "aws_lambda_provisioned_concurrency_config" "scaled" {
  count = local.scales ? 1 : 0

  function_name                     = local.function.function_name
  qualifier                         = local.qualifier
  provisioned_concurrent_executions = var.provisioned_concurrency

  lifecycle {
    ignore_changes = [provisioned_concurrent_executions]
  }

  depends_on = [terraform_data.scaling_switch]
}

resource "terraform_data" "scaling_limits" {
  count = local.scales ? 1 : 0

  triggers_replace = [var.provisioned_concurrency, var.provisioned_scaling.max]
}

resource "aws_appautoscaling_target" "this" {
  count = local.scales ? 1 : 0

  service_namespace  = "lambda"
  scalable_dimension = "lambda:function:ProvisionedConcurrency"
  resource_id        = "function:${aws_lambda_provisioned_concurrency_config.scaled[0].function_name}:${aws_lambda_provisioned_concurrency_config.scaled[0].qualifier}"
  min_capacity       = var.provisioned_concurrency
  max_capacity       = var.provisioned_scaling.max
  tags               = local.tags

  lifecycle {
    ignore_changes       = [min_capacity, max_capacity]
    replace_triggered_by = [terraform_data.scaling_limits[0]]
  }
}

resource "aws_appautoscaling_policy" "this" {
  count = local.scales && try(var.provisioned_scaling.by_load, false) ? 1 : 0

  name               = "${local.name}-lambda-load"
  policy_type        = "TargetTrackingScaling"
  service_namespace  = aws_appautoscaling_target.this[0].service_namespace
  scalable_dimension = aws_appautoscaling_target.this[0].scalable_dimension
  resource_id        = aws_appautoscaling_target.this[0].resource_id

  target_tracking_scaling_policy_configuration {
    target_value       = var.provisioned_scaling.target_percent / 100
    scale_out_cooldown = var.provisioned_scaling.wait_after_adding_seconds
    scale_in_cooldown  = var.provisioned_scaling.wait_after_removing_seconds

    predefined_metric_specification {
      predefined_metric_type = "LambdaProvisionedConcurrencyUtilization"
    }
  }

  lifecycle {
    replace_triggered_by = [terraform_data.scaling_limits[0]]
  }
}

resource "aws_appautoscaling_scheduled_action" "this" {
  for_each = local.scales ? var.provisioned_scaling.schedules : {}

  name               = "${local.name}-lambda-${each.key}"
  service_namespace  = aws_appautoscaling_target.this[0].service_namespace
  scalable_dimension = aws_appautoscaling_target.this[0].scalable_dimension
  resource_id        = aws_appautoscaling_target.this[0].resource_id
  schedule           = each.value.expression
  timezone           = each.value.timezone
  start_time         = each.value.start_time
  end_time           = each.value.end_time

  scalable_target_action {
    min_capacity = each.value.min
    max_capacity = each.value.max
  }

  lifecycle {
    replace_triggered_by = [terraform_data.scaling_limits[0]]
  }
}
