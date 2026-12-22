resource "aws_vpn_connection" "this" {
  customer_gateway_id = aws_customer_gateway.this.id
  type                = "ipsec.1"

  transit_gateway_id = var.target.transit_gateway_id
  vpn_gateway_id     = one([for gateway in aws_vpn_gateway.this : gateway.id])

  static_routes_only = length(var.routing.static_routes) > 0

  tunnel1_preshared_key                = var.tunnel_preshared_keys.tunnel1
  tunnel1_inside_cidr                  = var.tunnels.tunnel1.inside_cidr
  tunnel1_ike_versions                 = var.tunnels.tunnel1.ike_versions
  tunnel1_phase1_encryption_algorithms = var.tunnels.tunnel1.phase1_encryption_algorithms
  tunnel1_phase1_integrity_algorithms  = var.tunnels.tunnel1.phase1_integrity_algorithms
  tunnel1_phase1_dh_group_numbers      = var.tunnels.tunnel1.phase1_dh_group_numbers
  tunnel1_phase2_encryption_algorithms = var.tunnels.tunnel1.phase2_encryption_algorithms
  tunnel1_phase2_integrity_algorithms  = var.tunnels.tunnel1.phase2_integrity_algorithms
  tunnel1_phase2_dh_group_numbers      = var.tunnels.tunnel1.phase2_dh_group_numbers

  tunnel2_preshared_key                = var.tunnel_preshared_keys.tunnel2
  tunnel2_inside_cidr                  = var.tunnels.tunnel2.inside_cidr
  tunnel2_ike_versions                 = var.tunnels.tunnel2.ike_versions
  tunnel2_phase1_encryption_algorithms = var.tunnels.tunnel2.phase1_encryption_algorithms
  tunnel2_phase1_integrity_algorithms  = var.tunnels.tunnel2.phase1_integrity_algorithms
  tunnel2_phase1_dh_group_numbers      = var.tunnels.tunnel2.phase1_dh_group_numbers
  tunnel2_phase2_encryption_algorithms = var.tunnels.tunnel2.phase2_encryption_algorithms
  tunnel2_phase2_integrity_algorithms  = var.tunnels.tunnel2.phase2_integrity_algorithms
  tunnel2_phase2_dh_group_numbers      = var.tunnels.tunnel2.phase2_dh_group_numbers

  tags = local.tags

  lifecycle {
    precondition {
      condition     = !local.target_is_vpc || length(var.routing.propagate_to_transit_gateway_route_table_ids) == 0
      error_message = "routing.propagate_to_transit_gateway_route_table_ids is set but the target is a VPC. Use propagate_to_vpc_route_table_ids."
    }
    precondition {
      condition     = local.target_is_vpc || length(var.routing.propagate_to_vpc_route_table_ids) == 0
      error_message = "routing.propagate_to_vpc_route_table_ids is set but the target is a transit gateway. Use propagate_to_transit_gateway_route_table_ids."
    }
  }
}
