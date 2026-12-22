resource "aws_ec2_client_vpn_endpoint" "this" {
  description            = local.rendered_name
  server_certificate_arn = var.server_certificate_arn
  client_cidr_block      = var.client_cidr_block
  security_group_ids     = var.security_group_ids
  split_tunnel           = var.split_tunnel
  session_timeout_hours  = var.session_timeout_hours
  transport_protocol     = var.transport_protocol
  vpn_port               = var.vpn_port
  dns_servers            = length(var.dns_servers) == 0 ? null : var.dns_servers
  self_service_portal    = "disabled"

  authentication_options {
    type                       = var.authentication.type == "federated" ? "federated-authentication" : "certificate-authentication"
    saml_provider_arn          = var.authentication.saml_provider_arn
    root_certificate_chain_arn = var.authentication.root_certificate_chain_arn
  }

  connection_log_options {
    enabled              = true
    cloudwatch_log_group = aws_cloudwatch_log_group.this.name
  }

  tags = local.tags
}
