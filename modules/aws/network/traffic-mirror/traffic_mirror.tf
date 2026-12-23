resource "terraform_data" "session_target" {
  for_each = var.sessions

  input = each.value.target != null ? aws_ec2_traffic_mirror_target.this[each.value.target].id : null
}

resource "aws_ec2_traffic_mirror_session" "this" {
  for_each = var.sessions

  network_interface_id     = each.value.network_interface_id
  session_number           = each.value.session_number
  traffic_mirror_target_id = each.value.target != null ? aws_ec2_traffic_mirror_target.this[each.value.target].id : each.value.target_id
  traffic_mirror_filter_id = each.value.filter != null ? aws_ec2_traffic_mirror_filter.this[each.value.filter].id : each.value.filter_id
  packet_length            = each.value.packet_length
  virtual_network_id       = each.value.virtual_network_id
  description              = each.value.description

  tags = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })

  depends_on = [aws_ec2_traffic_mirror_filter_rule.this]

  lifecycle {
    replace_triggered_by = [terraform_data.session_target[each.key]]
  }
}
