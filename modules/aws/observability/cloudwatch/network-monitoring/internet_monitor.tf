resource "aws_internetmonitor_monitor" "this" {
  for_each = var.internet_monitors

  monitor_name                  = "${local.rendered_name}-${each.key}"
  resources                     = each.value.resource_arns
  status                        = each.value.enabled ? "ACTIVE" : "INACTIVE"
  traffic_percentage_to_monitor = each.value.traffic_percentage
  max_city_networks_to_monitor  = each.value.max_city_networks

  health_events_config {
    availability_score_threshold = each.value.health_event_thresholds.availability
    performance_score_threshold  = each.value.health_event_thresholds.performance
  }

  dynamic "internet_measurements_log_delivery" {
    for_each = each.value.s3_delivery == null ? [] : [each.value.s3_delivery]

    content {
      s3_config {
        bucket_name         = internet_measurements_log_delivery.value.bucket_name
        bucket_prefix       = internet_measurements_log_delivery.value.prefix
        log_delivery_status = internet_measurements_log_delivery.value.enabled ? "ENABLED" : "DISABLED"
      }
    }
  }

  tags = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })

  depends_on = [module.internet_monitor_log_group]
}
