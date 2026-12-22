resource "aws_networkmonitor_probe" "this" {
  for_each = var.probes

  monitor_name     = aws_networkmonitor_monitor.this.monitor_name
  source_arn       = each.value.source_subnet_arn
  destination      = each.value.destination
  destination_port = each.value.destination_port
  protocol         = each.value.protocol
  packet_size      = each.value.packet_size

  tags = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })
}
