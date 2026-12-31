resource "aws_ec2_traffic_mirror_filter" "this" {
  for_each = var.filters

  description      = each.value.description
  network_services = length(each.value.network_services) > 0 ? each.value.network_services : null

  tags = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_ec2_traffic_mirror_filter_rule" "this" {
  for_each = local.rules

  traffic_mirror_filter_id = aws_ec2_traffic_mirror_filter.this[each.value.filter_key].id
  traffic_direction        = each.value.direction
  rule_number              = each.value.rule_number
  rule_action              = each.value.rule_action
  source_cidr_block        = each.value.source_cidr_block
  destination_cidr_block   = each.value.destination_cidr_block
  protocol                 = each.value.protocol
  description              = each.value.description

  dynamic "source_port_range" {
    for_each = each.value.source_port_range == null ? [] : [each.value.source_port_range]

    content {
      from_port = source_port_range.value.from_port
      to_port   = coalesce(source_port_range.value.to_port, source_port_range.value.from_port)
    }
  }

  dynamic "destination_port_range" {
    for_each = each.value.destination_port_range == null ? [] : [each.value.destination_port_range]

    content {
      from_port = destination_port_range.value.from_port
      to_port   = coalesce(destination_port_range.value.to_port, destination_port_range.value.from_port)
    }
  }

  lifecycle {
    create_before_destroy = true
  }
}
