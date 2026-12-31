resource "aws_route53recoverycontrolconfig_cluster" "this" {
  count = var.routing_control_cluster.create ? 1 : 0

  name         = local.rendered_name
  network_type = var.routing_control_cluster.network_type
  tags         = local.tags
}

resource "aws_route53recoverycontrolconfig_control_panel" "this" {
  for_each = var.control_panels

  name        = "${local.rendered_name}-${each.key}"
  cluster_arn = local.cluster_arn
  tags        = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })
}

resource "aws_route53recoverycontrolconfig_routing_control" "this" {
  for_each = local.controls

  name              = "${local.rendered_name}-${each.value.panel}-${each.value.name}"
  cluster_arn       = local.cluster_arn
  control_panel_arn = aws_route53recoverycontrolconfig_control_panel.this[each.value.panel].arn
}

resource "aws_route53recoverycontrolconfig_safety_rule" "this" {
  for_each = local.safety_rules

  name              = "${local.rendered_name}-${each.value.panel}-${each.value.name}"
  control_panel_arn = aws_route53recoverycontrolconfig_control_panel.this[each.value.panel].arn
  wait_period_ms    = each.value.wait_period_ms
  asserted_controls = length(each.value.asserted_controls) == 0 ? null : [for name in sort(each.value.asserted_controls) : local.routing_control_arns["${each.value.panel}/${name}"]]
  gating_controls   = length(each.value.gating_controls) == 0 ? null : [for name in sort(each.value.gating_controls) : local.routing_control_arns["${each.value.panel}/${name}"]]
  target_controls   = length(each.value.target_controls) == 0 ? null : [for name in sort(each.value.target_controls) : local.routing_control_arns["${each.value.panel}/${name}"]]
  tags              = merge(local.tags, { Name = "${local.rendered_name}-${each.value.panel}-${each.value.name}" })

  rule_config {
    type      = each.value.type
    threshold = coalesce(each.value.threshold, 0)
    inverted  = each.value.inverted
  }
}
