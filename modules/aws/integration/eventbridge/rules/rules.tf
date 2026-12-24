resource "aws_cloudwatch_event_rule" "this" {
  for_each = var.rules

  name           = "${local.rendered_name}-${each.key}"
  description    = each.value.description
  event_bus_name = local.created_bus_name
  event_pattern  = each.value.pattern
  state          = !each.value.enabled ? "DISABLED" : each.value.read_only_events ? "ENABLED_WITH_ALL_CLOUDTRAIL_MANAGEMENT_EVENTS" : "ENABLED"
  tags           = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })
}
