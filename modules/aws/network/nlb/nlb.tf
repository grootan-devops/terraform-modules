resource "aws_lb" "this" {
  name               = local.lb_name
  load_balancer_type = "network"
  internal           = !var.network.internet_facing
  ip_address_type    = var.network.ip_address_type
  subnets            = var.network.subnet_ids

  # A load balancer created without security groups can never gain one, and one created
  # with them must keep at least one (AWS NLB security groups page).
  security_groups = var.security_group.enabled ? local.security_group_ids : null
  enforce_security_group_inbound_rules_on_private_link_traffic = var.security_group.enabled ? (
    coalesce(var.security_group.enforce_inbound_rules_on_private_link_traffic, true) ? "on" : "off"
  ) : null

  enable_cross_zone_load_balancing       = var.ha.cross_zone_enabled
  enable_zonal_shift                     = var.ha.zonal_shift_enabled
  dns_record_client_routing_policy       = var.ha.dns_client_routing_policy
  enable_deletion_protection             = var.load_balancer.deletion_protection
  enable_prefix_for_ipv6_source_nat      = var.network.ip_address_type == "dualstack" ? (var.network.ipv6_source_nat_prefix ? "on" : "off") : null
  secondary_ips_auto_assigned_per_subnet = var.network.secondary_ips_per_subnet

  dynamic "subnet_mapping" {
    for_each = local.subnet_mappings

    content {
      subnet_id            = subnet_mapping.value.subnet_id
      allocation_id        = subnet_mapping.value.allocation_id
      private_ipv4_address = subnet_mapping.value.private_ipv4_address
      ipv6_address         = subnet_mapping.value.ipv6_address
    }
  }

  dynamic "access_logs" {
    for_each = var.access_logs.enabled ? [var.access_logs] : []

    content {
      enabled = true
      bucket  = access_logs.value.bucket
      prefix  = access_logs.value.prefix
    }
  }

  tags = local.tags

  depends_on = [data.aws_security_group.additional]

  lifecycle {
    precondition {
      condition     = length(distinct([for az in values(data.aws_availability_zone.this) : az.name])) == length(data.aws_availability_zone.this)
      error_message = "Each subnet must be in a different Availability Zone. Given: ${join(", ", [for k, s in data.aws_subnet.this : "${s.id}=${s.availability_zone}"])}."
    }
  }
}
