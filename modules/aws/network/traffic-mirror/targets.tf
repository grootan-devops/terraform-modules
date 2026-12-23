resource "aws_ec2_traffic_mirror_target" "this" {
  for_each = var.targets

  network_interface_id              = each.value.network_interface_id
  network_load_balancer_arn         = each.value.network_load_balancer_arn
  gateway_load_balancer_endpoint_id = each.value.gateway_load_balancer_endpoint_id
  description                       = each.value.description

  tags = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })
}
