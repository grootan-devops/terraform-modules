resource "aws_appautoscaling_target" "readers" {
  count = var.reader_auto_scaling == null ? 0 : 1

  service_namespace  = "neptune"
  resource_id        = "cluster:${aws_neptune_cluster.this.cluster_identifier}"
  scalable_dimension = "neptune:cluster:ReadReplicaCount"
  min_capacity       = length(var.instances) - 1
  max_capacity       = var.reader_auto_scaling.max_readers
  tags               = local.tags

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

    predefined_metric_specification {
      predefined_metric_type = "NeptuneReaderAverageCPUUtilization"
    }
  }
}
