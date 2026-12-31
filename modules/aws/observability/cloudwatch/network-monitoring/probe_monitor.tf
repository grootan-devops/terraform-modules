resource "aws_networkmonitor_monitor" "this" {
  for_each = var.probe_monitors

  monitor_name       = "${local.rendered_name}-${each.key}"
  aggregation_period = each.value.aggregation_period
  tags               = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })
}

resource "aws_networkmonitor_probe" "this" {
  for_each = local.probes

  monitor_name     = aws_networkmonitor_monitor.this[each.value.monitor].monitor_name
  source_arn       = each.value.source_subnet_arn
  destination      = each.value.destination
  protocol         = each.value.tcp_port == null ? "ICMP" : "TCP"
  destination_port = each.value.tcp_port
  packet_size      = each.value.packet_size
  tags             = merge(local.tags, { Name = "${local.rendered_name}-${each.value.monitor}-${each.value.label}" })
}
