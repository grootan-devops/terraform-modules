resource "aws_networkmonitor_monitor" "this" {
  monitor_name       = local.rendered_name
  aggregation_period = var.aggregation_period

  tags = local.tags
}
