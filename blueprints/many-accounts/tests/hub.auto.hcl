override_data {
  target = data.aws_ec2_transit_gateway_attachment.home["shared"]
  values = { transit_gateway_attachment_id = "tgw-attach-1123456789abcdef0" }
}

override_data {
  target = data.aws_ec2_transit_gateway_attachment.home["dev"]
  values = { transit_gateway_attachment_id = "tgw-attach-2123456789abcdef0" }
}

override_data {
  target = data.aws_ec2_transit_gateway_attachment.home["prod"]
  values = { transit_gateway_attachment_id = "tgw-attach-3123456789abcdef0" }
}

override_data {
  target = data.aws_ec2_transit_gateway_attachment.second["prod"]
  values = { transit_gateway_attachment_id = "tgw-attach-4123456789abcdef0" }
}
