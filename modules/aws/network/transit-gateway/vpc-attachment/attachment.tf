resource "aws_ec2_transit_gateway_vpc_attachment" "this" {
  transit_gateway_id                 = var.transit_gateway_id
  vpc_id                             = var.vpc_id
  subnet_ids                         = values(var.subnet_ids)
  appliance_mode_support             = var.appliance_mode ? "enable" : "disable"
  dns_support                        = var.dns_support ? "enable" : "disable"
  ipv6_support                       = var.ipv6_support ? "enable" : "disable"
  security_group_referencing_support = var.security_group_referencing ? "enable" : "disable"
  tags                               = local.tags
}
