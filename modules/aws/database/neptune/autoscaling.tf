resource "terraform_data" "scaling_limits" {
  count = var.reader_auto_scaling == null ? 0 : 1

  triggers_replace = [length(var.instances) - 1, var.reader_auto_scaling.max_readers]
}

resource "aws_appautoscaling_target" "readers" {
  count = var.reader_auto_scaling == null ? 0 : 1

  service_namespace  = "neptune"
  resource_id        = "cluster:${aws_neptune_cluster.this.cluster_identifier}"
  scalable_dimension = "neptune:cluster:ReadReplicaCount"
  min_capacity       = length(var.instances) - 1
  max_capacity       = var.reader_auto_scaling.max_readers
  tags               = local.tags

  lifecycle {
    ignore_changes       = [min_capacity, max_capacity]
    replace_triggered_by = [terraform_data.scaling_limits[0]]
  }

  depends_on = [aws_neptune_cluster_instance.this]
}

resource "aws_appautoscaling_policy" "readers" {
  count = var.reader_auto_scaling == null ? 0 : 1

  name               = "${local.rendered_name}-neptune-readers"
  policy_type        = "TargetTrackingScaling"
  service_namespace  = aws_appautoscaling_target.readers[0].service_namespace
  resource_id        = aws_appautoscaling_target.readers[0].resource_id
  scalable_dimension = aws_appautoscaling_target.readers[0].scalable_dimension

  target_tracking_scaling_policy_configuration {
    target_value       = var.reader_auto_scaling.cpu_percent
    scale_in_cooldown  = 300
    scale_out_cooldown = 300
    disable_scale_in   = !var.reader_auto_scaling.scale_in

    predefined_metric_specification {
      predefined_metric_type = "NeptuneReaderAverageCPUUtilization"
    }
  }

  lifecycle {
    replace_triggered_by = [terraform_data.scaling_limits[0]]
  }
}

resource "aws_appautoscaling_scheduled_action" "readers" {
  for_each = var.reader_auto_scaling == null ? {} : var.reader_auto_scaling.schedules

  name               = "${local.rendered_name}-neptune-readers-${each.key}"
  service_namespace  = aws_appautoscaling_target.readers[0].service_namespace
  resource_id        = aws_appautoscaling_target.readers[0].resource_id
  scalable_dimension = aws_appautoscaling_target.readers[0].scalable_dimension
  schedule           = each.value.expression
  timezone           = each.value.timezone

  scalable_target_action {
    min_capacity = each.value.min
    max_capacity = each.value.max
  }

  lifecycle {
    replace_triggered_by = [terraform_data.scaling_limits[0]]
  }
}
