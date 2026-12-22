resource "aws_vpc_endpoint" "this" {
  for_each = var.endpoints

  vpc_id            = var.network.vpc_id
  service_name      = each.value.service_name
  vpc_endpoint_type = each.value.type
  policy            = each.value.policy

  private_dns_enabled = each.value.type == "Interface" ? each.value.private_dns_enabled : null
  subnet_ids          = each.value.type == "Interface" ? var.network.subnet_ids : null
  route_table_ids     = each.value.type == "Gateway" ? var.network.route_table_ids : null
  security_group_ids  = each.value.type == "Interface" ? each.value.security_group_ids : null

  tags = local.endpoint_tags[each.key]

  lifecycle {
    precondition {
      condition     = !local.policy_open[each.key]
      error_message = "Endpoint ${each.key}: the policy allows every principal on every resource (Principal \"*\", Resource \"*\"). Scope the policy to the principals and resources that need the service."
    }
    precondition {
      condition     = each.value.type != "Interface" || length(var.network.subnet_ids) > 0
      error_message = "Endpoint ${each.key}: an Interface endpoint needs network.subnet_ids (one per Availability Zone)."
    }
    precondition {
      condition     = each.value.type != "Interface" || length(distinct(local.subnet_azs)) == length(local.subnet_azs)
      error_message = "Endpoint ${each.key}: network.subnet_ids has two subnets in one Availability Zone. An Interface endpoint takes at most one subnet per Availability Zone."
    }
    precondition {
      condition     = each.value.type != "Gateway" || length(var.network.route_table_ids) > 0
      error_message = "Endpoint ${each.key}: a Gateway endpoint needs network.route_table_ids so its prefix-list routes are added."
    }
  }
}
