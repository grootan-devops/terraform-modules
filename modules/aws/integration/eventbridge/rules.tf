resource "aws_cloudwatch_event_rule" "this" {
  for_each = var.rules

  name                = each.key
  description         = each.value.description
  event_bus_name      = local.bus_name
  event_pattern       = each.value.event_pattern
  schedule_expression = each.value.schedule_expression
  state               = each.value.state
  role_arn            = each.value.role_arn
  force_destroy       = each.value.force_destroy
  tags                = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" }, each.value.tags)
}
