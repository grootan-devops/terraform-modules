resource "aws_ec2_client_vpn_endpoint" "this" {
  description                   = local.rendered_name
  server_certificate_arn        = var.server_certificate_arn
  client_cidr_block             = var.client_cidr
  endpoint_ip_address_type      = var.ip_types.endpoint
  traffic_ip_address_type       = var.ip_types.traffic
  split_tunnel                  = var.split_tunnel
  transport_protocol            = var.transport_protocol
  vpn_port                      = var.vpn_port
  session_timeout_hours         = var.session_timeout_hours
  disconnect_on_session_timeout = var.disconnect_on_session_timeout
  dns_servers                   = var.dns_servers
  self_service_portal           = var.self_service_portal ? "enabled" : "disabled"
  vpc_id                        = var.vpc == null ? null : var.vpc.id
  security_group_ids            = var.vpc == null ? null : toset(var.vpc.security_group_ids)
  tags                          = local.tags

  dynamic "authentication_options" {
    for_each = var.authentication.saml == null ? [] : [var.authentication.saml]

    content {
      type                           = "federated-authentication"
      saml_provider_arn              = authentication_options.value.provider_arn
      self_service_saml_provider_arn = authentication_options.value.self_service_provider_arn
    }
  }

  dynamic "authentication_options" {
    for_each = var.authentication.certificate == null ? [] : [var.authentication.certificate]

    content {
      type                       = "certificate-authentication"
      root_certificate_chain_arn = authentication_options.value.root_certificate_chain_arn
    }
  }

  dynamic "authentication_options" {
    for_each = var.authentication.active_directory == null ? [] : [var.authentication.active_directory]

    content {
      type                = "directory-service-authentication"
      active_directory_id = authentication_options.value.directory_id
    }
  }

  dynamic "transit_gateway_configuration" {
    for_each = var.transit_gateway == null ? [] : [var.transit_gateway]

    content {
      transit_gateway_id = transit_gateway_configuration.value.id
      availability_zones = transit_gateway_configuration.value.availability_zones
    }
  }

  connection_log_options {
    enabled              = var.connection_logs.create
    cloudwatch_log_group = var.connection_logs.create ? module.log_group[0].name : null
  }

  client_connect_options {
    enabled             = var.client_connect != null
    lambda_function_arn = var.client_connect == null ? null : var.client_connect.lambda_arn
  }

  client_login_banner_options {
    enabled     = var.login_banner != null
    banner_text = var.login_banner
  }

  client_route_enforcement_options {
    enforced = var.client_route_enforcement
  }
}
