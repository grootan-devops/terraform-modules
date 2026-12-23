resource "aws_customer_gateway" "this" {
  for_each = var.connections

  type             = "ipsec.1"
  device_name      = local.device_names[each.key]
  ip_address       = each.value.ip_address
  bgp_asn          = coalesce(each.value.bgp_asn, 65000) <= 2147483647 ? coalesce(each.value.bgp_asn, 65000) : null
  bgp_asn_extended = coalesce(each.value.bgp_asn, 65000) > 2147483647 ? each.value.bgp_asn : null
  certificate_arn  = each.value.certificate_arn
  tags             = local.connection_tags[each.key]

  lifecycle {
    create_before_destroy = true
  }
}
