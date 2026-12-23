resource "aws_ec2_transit_gateway" "this" {
  description                        = coalesce(var.description, local.rendered_name)
  amazon_side_asn                    = var.amazon_side_asn
  auto_accept_shared_attachments     = var.auto_accept_shared_attachments ? "enable" : "disable"
  default_route_table_association    = "disable"
  default_route_table_propagation    = "disable"
  dns_support                        = var.dns_support ? "enable" : "disable"
  vpn_ecmp_support                   = var.vpn_ecmp_support ? "enable" : "disable"
  security_group_referencing_support = var.security_group_referencing ? "enable" : "disable"
  encryption_support                 = var.encryption_support ? "enable" : "disable"
  multicast_support                  = "disable"
  transit_gateway_cidr_blocks        = var.cidr_blocks
  tags                               = local.tags
}
