resource "aws_ec2_traffic_mirror_target" "this" {
  for_each = var.targets

  description                       = each.value.description
  network_load_balancer_arn         = each.value.network_load_balancer_arn
  network_interface_id              = each.value.network_interface_id
  gateway_load_balancer_endpoint_id = each.value.gateway_load_balancer_endpoint_id

  tags = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })
}
