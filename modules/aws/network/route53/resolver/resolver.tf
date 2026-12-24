resource "aws_route53_resolver_endpoint" "this" {
  for_each = var.endpoints

  name                               = "${local.rendered_name}-${each.key}"
  direction                          = each.value.direction
  resolver_endpoint_type             = each.value.ip_type
  protocols                          = each.value.protocols
  security_group_ids                 = each.value.security_group_ids
  rni_enhanced_metrics_enabled       = each.value.address_metrics
  target_name_server_metrics_enabled = each.value.direction == "OUTBOUND" ? each.value.target_metrics : null
  tags                               = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })

  dynamic "ip_address" {
    for_each = { for index, subnet_id in each.value.subnet_ids : index => subnet_id }

    content {
      subnet_id = ip_address.value
      ip        = try(each.value.fixed_ips[ip_address.key].ip, null)
      ipv6      = try(each.value.fixed_ips[ip_address.key].ipv6, null)
    }
  }
}
