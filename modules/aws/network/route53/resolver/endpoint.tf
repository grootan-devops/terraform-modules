# direction and the security groups force replacement, and AWS then assigns new IP addresses unless
# ip_addresses fixes them. Callers read the addresses from the endpoint_ip_addresses output.
resource "aws_route53_resolver_endpoint" "this" {
  for_each = local.endpoints

  name                               = "${local.rendered_name}-${each.key}"
  direction                          = each.value.direction
  resolver_endpoint_type             = each.value.ip_type
  protocols                          = each.value.protocols
  security_group_ids                 = concat([aws_security_group.this[each.key].id], var.network.additional_security_group_ids)
  rni_enhanced_metrics_enabled       = each.value.rni_enhanced_metrics
  target_name_server_metrics_enabled = each.value.target_name_server_metrics

  dynamic "ip_address" {
    for_each = { for key, subnet in local.endpoint_subnets : key => subnet if subnet.direction == each.key }

    content {
      subnet_id = data.aws_subnet.this[ip_address.key].id
      ip        = ip_address.value.ip
      ipv6      = ip_address.value.ipv6
    }
  }

  tags = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })

  lifecycle {
    precondition {
      condition     = length(distinct([for key, subnet in data.aws_subnet.this : subnet.availability_zone if local.endpoint_subnets[key].direction == each.key])) >= 2
      error_message = "The ${each.key} endpoint's subnets are in ${jsonencode(distinct([for key, subnet in data.aws_subnet.this : subnet.availability_zone if local.endpoint_subnets[key].direction == each.key]))}. Allowed: subnets in at least two Availability Zones, so the endpoint survives an AZ outage."
    }
  }
}
