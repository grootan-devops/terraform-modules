locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  destinations = merge(
    { for cidr in var.routes.destination_cidr_blocks : cidr => { cidr = cidr, ipv6_cidr = null, prefix_list_id = null } },
    { for cidr in var.routes.destination_ipv6_cidr_blocks : cidr => { cidr = null, ipv6_cidr = cidr, prefix_list_id = null } },
    { for key, id in var.routes.destination_prefix_list_ids : key => { cidr = null, ipv6_cidr = null, prefix_list_id = id } },
  )

  routes = merge([
    for route_table, route_table_id in var.routes.route_table_ids : {
      for key, destination in local.destinations : "${route_table}/${key}" => merge(destination, { route_table_id = route_table_id })
    }
  ]...)
}
