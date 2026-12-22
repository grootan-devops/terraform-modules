resource "aws_globalaccelerator_endpoint_group" "this" {
  for_each = local.endpoint_groups

  listener_arn          = aws_globalaccelerator_listener.this[each.value.listener].arn
  endpoint_group_region = each.value.region

  # Global Accelerator uses these settings for EC2 instance and Elastic IP endpoints only;
  # load balancer endpoints use their own target group health checks.
  health_check_protocol         = each.value.health_check.protocol
  health_check_port             = each.value.health_check.port
  health_check_path             = each.value.health_check.protocol == "TCP" ? null : coalesce(each.value.health_check.path, "/")
  health_check_interval_seconds = each.value.health_check.interval_seconds
  threshold_count               = each.value.health_check.threshold_count
  traffic_dial_percentage       = each.value.traffic_dial_percentage

  dynamic "endpoint_configuration" {
    for_each = each.value.endpoints

    content {
      endpoint_id                    = endpoint_configuration.value.endpoint_id
      weight                         = endpoint_configuration.value.weight
      client_ip_preservation_enabled = endpoint_configuration.value.client_ip_preservation_enabled
      attachment_arn                 = endpoint_configuration.value.attachment_arn
    }
  }

  dynamic "port_override" {
    for_each = each.value.port_overrides

    content {
      listener_port = port_override.value.listener_port
      endpoint_port = port_override.value.endpoint_port
    }
  }

  lifecycle {
    precondition {
      condition     = alltrue([for e in values(each.value.endpoints) : e.account == data.aws_caller_identity.current.account_id || e.attachment_arn != null])
      error_message = "Endpoint group ${each.key} has endpoints in another account without attachment_arn: ${join(", ", [for k, e in each.value.endpoints : "${k} (${e.account})" if e.account != data.aws_caller_identity.current.account_id && e.attachment_arn == null])}. The accelerator is in account ${data.aws_caller_identity.current.account_id}. Set attachment_arn to the cross-account attachment the endpoint owner shares with this account."
    }
  }
}
