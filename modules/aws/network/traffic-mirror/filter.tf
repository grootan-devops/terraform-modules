resource "aws_ec2_traffic_mirror_filter" "this" {
  for_each = var.filters

  description      = each.value.description
  network_services = each.value.network_services

  tags = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })
}

resource "aws_ec2_traffic_mirror_filter_rule" "this" {
  for_each = local.rules

  traffic_mirror_filter_id = aws_ec2_traffic_mirror_filter.this[each.value.filter].id
  traffic_direction        = each.value.direction
  rule_number              = each.value.rule.rule_number
  rule_action              = each.value.rule.rule_action
  protocol                 = each.value.rule.protocol
  source_cidr_block        = each.value.rule.source_cidr_block
  destination_cidr_block   = each.value.rule.destination_cidr_block
  description              = each.value.rule.description

  dynamic "source_port_range" {
    for_each = each.value.rule.source_port_range == null ? [] : [each.value.rule.source_port_range]

    content {
      from_port = source_port_range.value.from_port
      to_port   = source_port_range.value.to_port
    }
  }

  dynamic "destination_port_range" {
    for_each = each.value.rule.destination_port_range == null ? [] : [each.value.rule.destination_port_range]

    content {
      from_port = destination_port_range.value.from_port
      to_port   = destination_port_range.value.to_port
    }
  }
}
