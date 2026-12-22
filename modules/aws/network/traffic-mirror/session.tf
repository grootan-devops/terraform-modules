resource "aws_ec2_traffic_mirror_session" "this" {
  for_each = var.sessions

  network_interface_id     = each.value.network_interface_id
  traffic_mirror_filter_id = aws_ec2_traffic_mirror_filter.this[each.value.filter].id
  traffic_mirror_target_id = aws_ec2_traffic_mirror_target.this[each.value.target].id
  session_number           = each.value.session_number
  packet_length            = each.value.packet_length
  virtual_network_id       = each.value.virtual_network_id
  description              = each.value.description

  tags = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })

  lifecycle {
    precondition {
      condition     = contains(keys(var.filters), each.value.filter)
      error_message = "sessions.${each.key}.filter \"${each.value.filter}\" is not a key of filters. Keys: ${join(", ", keys(var.filters))}."
    }
    precondition {
      condition     = contains(keys(var.targets), each.value.target)
      error_message = "sessions.${each.key}.target \"${each.value.target}\" is not a key of targets. Keys: ${join(", ", keys(var.targets))}."
    }
  }
}
