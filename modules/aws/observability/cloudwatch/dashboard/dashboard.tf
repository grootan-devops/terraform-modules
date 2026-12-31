resource "aws_cloudwatch_dashboard" "this" {
  for_each = var.dashboards

  dashboard_name = "${local.rendered_name}-${each.key}"
  dashboard_body = local.bodies[each.key]
}
