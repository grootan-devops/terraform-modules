resource "aws_internetmonitor_monitor" "this" {
  monitor_name                  = local.rendered_name
  resources                     = var.resources
  traffic_percentage_to_monitor = var.traffic_percentage_to_monitor
  max_city_networks_to_monitor  = var.max_city_networks_to_monitor
  status                        = var.status

  dynamic "internet_measurements_log_delivery" {
    for_each = var.internet_measurements_s3 == null ? [] : [var.internet_measurements_s3]

    content {
      s3_config {
        bucket_name         = internet_measurements_log_delivery.value.bucket_name
        bucket_prefix       = internet_measurements_log_delivery.value.bucket_prefix
        log_delivery_status = internet_measurements_log_delivery.value.log_delivery_status
      }
    }
  }

  tags = local.tags
}
