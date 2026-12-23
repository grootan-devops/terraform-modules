resource "aws_globalaccelerator_endpoint_group" "this" {
  for_each = local.endpoint_groups

  listener_arn            = aws_globalaccelerator_listener.this[each.value.listener_key].arn
  endpoint_group_region   = each.value.region
  traffic_dial_percentage = each.value.traffic_dial_percentage

  health_check_protocol         = each.value.health_check.protocol
  health_check_port             = coalesce(each.value.health_check.port, each.value.first_port)
  health_check_path             = each.value.health_check.protocol == "TCP" ? null : coalesce(each.value.health_check.path, "/")
  health_check_interval_seconds = each.value.health_check.interval_seconds
  threshold_count               = each.value.health_check.threshold_count

  dynamic "port_override" {
    for_each = each.value.port_overrides

    content {
      listener_port = port_override.value.listener_port
      endpoint_port = port_override.value.endpoint_port
    }
  }

  dynamic "endpoint_configuration" {
    for_each = each.value.endpoints

    content {
      endpoint_id                    = endpoint_configuration.value.id
      weight                         = endpoint_configuration.value.weight
      client_ip_preservation_enabled = endpoint_configuration.value.client_ip_preservation
      attachment_arn                 = endpoint_configuration.value.attachment_arn
    }
  }
}
