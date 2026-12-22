resource "aws_customer_gateway" "this" {
  bgp_asn     = var.customer_gateway.bgp_asn
  ip_address  = var.customer_gateway.ip_address
  type        = "ipsec.1"
  device_name = var.customer_gateway.device_name

  tags = local.tags
}
