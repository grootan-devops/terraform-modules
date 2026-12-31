override_data {
  target = module.vpn_offices.data.aws_ec2_transit_gateway_vpn_attachment.this["berlin"]
  values = { id = "tgw-attach-1123456789abcdef0" }
}

override_data {
  target = module.vpn_offices.data.aws_ec2_transit_gateway_vpn_attachment.this["berlin-ipv6"]
  values = { id = "tgw-attach-2123456789abcdef0" }
}

override_data {
  target = module.vpn_offices.data.aws_ec2_transit_gateway_vpn_attachment.this["chennai"]
  values = { id = "tgw-attach-3123456789abcdef0" }
}

override_data {
  target = module.vpn_offices.data.aws_ec2_transit_gateway_vpn_attachment.this["datacenter"]
  values = { id = "tgw-attach-4123456789abcdef0" }
}

override_data {
  target = module.vpn_offices.data.aws_ec2_transit_gateway_vpn_attachment.this["munich"]
  values = { id = "tgw-attach-5123456789abcdef0" }
}

override_data {
  target = module.vpn_offices.data.aws_ec2_transit_gateway_vpn_attachment.this["warehouse"]
  values = { id = "tgw-attach-6123456789abcdef0" }
}

override_resource {
  target = module.vpn_branches.aws_vpn_concentrator.this
  values = { id = "vcn-0123456789abcdef0", transit_gateway_attachment_id = "tgw-attach-7123456789abcdef0" }
}
