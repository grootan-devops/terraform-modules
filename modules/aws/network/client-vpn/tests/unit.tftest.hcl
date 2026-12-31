variables {
  application            = "platform"
  environment            = "dev"
  name                   = "remote"
  server_certificate_arn = "arn:aws:acm:eu-central-1:111122223333:certificate/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
  client_cidr            = "172.16.0.0/22"
  authentication         = { saml = { provider_arn = "arn:aws:iam::111122223333:saml-provider/login" } }
  vpc                    = { id = "vpc-0123456789abcdef0", subnet_ids = { a = "subnet-0123456789abcdef0", b = "subnet-0123456789abcdef1" }, security_group_ids = ["sg-0123456789abcdef0"] }
}

mock_provider "aws" {
  mock_data "aws_partition" {
    defaults = { partition = "aws" }
  }

  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_region" {
    defaults = { region = "eu-central-1" }
  }

  mock_data "aws_kms_key" {
    defaults = {
      arn            = "arn:aws:kms:eu-central-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  mock_resource "aws_ec2_client_vpn_endpoint" {
    defaults = {
      id                      = "cvpn-endpoint-0123456789abcdef0"
      arn                     = "arn:aws:ec2:eu-central-1:111122223333:client-vpn-endpoint/cvpn-endpoint-0123456789abcdef0"
      dns_name                = "*.cvpn-endpoint-0123456789abcdef0.prod.clientvpn.eu-central-1.amazonaws.com"
      self_service_portal_url = "https://self-service.clientvpn.amazonaws.com/endpoints/cvpn-endpoint-0123456789abcdef0"
    }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = { arn = "arn:aws:logs:eu-central-1:111122223333:log-group:/aws/client-vpn/platform-dev-remote/connections" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:eu-central-1:111122223333:alarm:mocked" }
  }
}

run "defaults" {
  command = plan

  assert {
    condition     = aws_ec2_client_vpn_endpoint.this.description == "platform-dev-remote" && aws_ec2_client_vpn_endpoint.this.tags["Name"] == "platform-dev-remote" && aws_ec2_client_vpn_endpoint.this.tags["ManagedBy"] == "Terraform" && aws_ec2_client_vpn_endpoint.this.tags["Application"] == "platform" && aws_ec2_client_vpn_endpoint.this.tags["Environment"] == "dev"
    error_message = "The name and the governance tags must be set."
  }

  assert {
    condition     = aws_ec2_client_vpn_endpoint.this.server_certificate_arn == var.server_certificate_arn && aws_ec2_client_vpn_endpoint.this.client_cidr_block == "172.16.0.0/22"
    error_message = "The certificate and the client range must reach the endpoint."
  }

  assert {
    condition     = aws_ec2_client_vpn_endpoint.this.split_tunnel == true && aws_ec2_client_vpn_endpoint.this.session_timeout_hours == 12 && aws_ec2_client_vpn_endpoint.this.disconnect_on_session_timeout == true
    error_message = "Split tunnel on, 12 hours and disconnect by default."
  }

  assert {
    condition     = aws_ec2_client_vpn_endpoint.this.transport_protocol == "udp" && aws_ec2_client_vpn_endpoint.this.vpn_port == 443
    error_message = "udp on port 443 by default."
  }

  assert {
    condition     = aws_ec2_client_vpn_endpoint.this.self_service_portal == "disabled" && aws_ec2_client_vpn_endpoint.this.client_route_enforcement_options[0].enforced == false
    error_message = "Portal and route enforcement off by default."
  }

  assert {
    condition     = aws_ec2_client_vpn_endpoint.this.client_login_banner_options[0].enabled == false && aws_ec2_client_vpn_endpoint.this.client_connect_options[0].enabled == false
    error_message = "Banner and client connect off by default."
  }

  assert {
    condition     = aws_ec2_client_vpn_endpoint.this.connection_log_options[0].enabled == false && length(module.log_group) == 0
    error_message = "Connection logs off by default."
  }

  assert {
    condition     = aws_ec2_client_vpn_endpoint.this.vpc_id == "vpc-0123456789abcdef0" && aws_ec2_client_vpn_endpoint.this.security_group_ids == toset(["sg-0123456789abcdef0"]) && length(aws_ec2_client_vpn_endpoint.this.transit_gateway_configuration) == 0
    error_message = "The VPC and the security group must reach the endpoint."
  }

  assert {
    condition     = length(aws_ec2_client_vpn_endpoint.this.authentication_options) == 1 && one(aws_ec2_client_vpn_endpoint.this.authentication_options).type == "federated-authentication" && one(aws_ec2_client_vpn_endpoint.this.authentication_options).saml_provider_arn == "arn:aws:iam::111122223333:saml-provider/login"
    error_message = "SAML must reach the endpoint."
  }

  assert {
    condition     = join(",", keys(aws_ec2_client_vpn_network_association.this)) == "a,b" && aws_ec2_client_vpn_network_association.this["b"].subnet_id == "subnet-0123456789abcdef1"
    error_message = "One association for each subnet."
  }

  assert {
    condition     = length(aws_ec2_client_vpn_authorization_rule.this) == 0 && length(aws_ec2_client_vpn_route.this) == 0 && length(output.alarm_arns) == 0
    error_message = "No rule, no route and no alarm by default."
  }
}

run "settings_reach_the_endpoint" {
  command = plan

  variables {
    tags                          = { Team = "network", Name = "other" }
    split_tunnel                  = false
    session_timeout_hours         = 8
    disconnect_on_session_timeout = false
    client_route_enforcement      = true
    login_banner                  = "Company systems."
    dns_servers                   = ["10.0.0.2", "10.0.0.3"]
    transport_protocol            = "tcp"
    vpn_port                      = 1194
    self_service_portal           = true
    authentication                = { saml = { provider_arn = "arn:aws:iam::111122223333:saml-provider/login", self_service_provider_arn = "arn:aws:iam::111122223333:saml-provider/portal" } }
    client_connect                = { lambda_arn = "arn:aws:lambda:eu-central-1:111122223333:function:AWSClientVPN-check" }
  }

  assert {
    condition     = aws_ec2_client_vpn_endpoint.this.tags["Team"] == "network" && aws_ec2_client_vpn_endpoint.this.tags["Name"] == "platform-dev-remote"
    error_message = "Own tags are added, and the module tags win."
  }

  assert {
    condition     = aws_ec2_client_vpn_endpoint.this.split_tunnel == false && aws_ec2_client_vpn_endpoint.this.session_timeout_hours == 8 && aws_ec2_client_vpn_endpoint.this.disconnect_on_session_timeout == false
    error_message = "Tunnel and session settings."
  }

  assert {
    condition     = aws_ec2_client_vpn_endpoint.this.client_route_enforcement_options[0].enforced == true
    error_message = "Route enforcement."
  }

  assert {
    condition     = aws_ec2_client_vpn_endpoint.this.client_login_banner_options[0].enabled == true && aws_ec2_client_vpn_endpoint.this.client_login_banner_options[0].banner_text == "Company systems."
    error_message = "Banner."
  }

  assert {
    condition     = aws_ec2_client_vpn_endpoint.this.dns_servers == tolist(["10.0.0.2", "10.0.0.3"]) && aws_ec2_client_vpn_endpoint.this.transport_protocol == "tcp" && aws_ec2_client_vpn_endpoint.this.vpn_port == 1194
    error_message = "DNS, protocol and port."
  }

  assert {
    condition     = aws_ec2_client_vpn_endpoint.this.self_service_portal == "enabled" && one(aws_ec2_client_vpn_endpoint.this.authentication_options).self_service_saml_provider_arn == "arn:aws:iam::111122223333:saml-provider/portal"
    error_message = "Portal and its SAML provider."
  }

  assert {
    condition     = aws_ec2_client_vpn_endpoint.this.client_connect_options[0].enabled == true && aws_ec2_client_vpn_endpoint.this.client_connect_options[0].lambda_function_arn == "arn:aws:lambda:eu-central-1:111122223333:function:AWSClientVPN-check"
    error_message = "Client connect function."
  }
}

run "rules_and_routes" {
  command = plan

  variables {
    authorization_rules = { eng = { cidr = "10.0.0.0/16", group_id = "engineers", description = "eng" }, dns = { cidr = "10.0.0.2/32", all_users = true } }
    routes              = { office = { cidr = "10.10.0.0/16", description = "office" }, internet = { cidr = "0.0.0.0/0" } }
  }

  assert {
    condition     = aws_ec2_client_vpn_authorization_rule.this["eng"].target_network_cidr == "10.0.0.0/16" && aws_ec2_client_vpn_authorization_rule.this["eng"].access_group_id == "engineers" && aws_ec2_client_vpn_authorization_rule.this["eng"].authorize_all_groups == null && aws_ec2_client_vpn_authorization_rule.this["eng"].description == "eng"
    error_message = "A group rule."
  }

  assert {
    condition     = aws_ec2_client_vpn_authorization_rule.this["dns"].authorize_all_groups == true && aws_ec2_client_vpn_authorization_rule.this["dns"].access_group_id == null
    error_message = "A rule for everybody only when asked."
  }

  assert {
    condition     = join(",", keys(aws_ec2_client_vpn_route.this)) == "internet/a,internet/b,office/a,office/b"
    error_message = "Every route must be on every subnet."
  }

  assert {
    condition     = aws_ec2_client_vpn_route.this["office/a"].destination_cidr_block == "10.10.0.0/16" && aws_ec2_client_vpn_route.this["office/a"].target_vpc_subnet_id == "subnet-0123456789abcdef0" && aws_ec2_client_vpn_route.this["office/b"].target_vpc_subnet_id == "subnet-0123456789abcdef1" && aws_ec2_client_vpn_route.this["office/a"].description == "office"
    error_message = "The route targets the subnet."
  }
}

run "certificate_alone" {
  command = plan

  variables {
    authentication      = { certificate = { root_certificate_chain_arn = "arn:aws:acm:eu-central-1:111122223333:certificate/1a2b3c4d-8f1a-4b2c-9d3e-5f6a7b8c9d0e" } }
    authorization_rules = { all = { cidr = "10.0.0.0/16", all_users = true } }
  }

  assert {
    condition     = length(aws_ec2_client_vpn_endpoint.this.authentication_options) == 1 && one(aws_ec2_client_vpn_endpoint.this.authentication_options).type == "certificate-authentication" && one(aws_ec2_client_vpn_endpoint.this.authentication_options).root_certificate_chain_arn == "arn:aws:acm:eu-central-1:111122223333:certificate/1a2b3c4d-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
    error_message = "Certificate authentication."
  }
}

run "active_directory_with_certificate" {
  command = plan

  variables {
    authentication      = { active_directory = { directory_id = "d-0123456789" }, certificate = { root_certificate_chain_arn = "arn:aws:acm:eu-central-1:111122223333:certificate/1a2b3c4d-8f1a-4b2c-9d3e-5f6a7b8c9d0e" } }
    authorization_rules = { admins = { cidr = "10.0.0.0/16", group_id = "S-1-5-21-1111111111-2222222222-3333333333-1104" } }
  }

  assert {
    condition     = length(aws_ec2_client_vpn_endpoint.this.authentication_options) == 2 && anytrue([for option in aws_ec2_client_vpn_endpoint.this.authentication_options : option.type == "directory-service-authentication" && option.active_directory_id == "d-0123456789"]) && anytrue([for option in aws_ec2_client_vpn_endpoint.this.authentication_options : option.type == "certificate-authentication"])
    error_message = "Both methods."
  }
}

run "saml_with_certificate" {
  command = plan

  variables {
    authentication = { saml = { provider_arn = "arn:aws:iam::111122223333:saml-provider/login" }, certificate = { root_certificate_chain_arn = "arn:aws:acm:eu-central-1:111122223333:certificate/1a2b3c4d-8f1a-4b2c-9d3e-5f6a7b8c9d0e" } }
  }

  assert {
    condition     = length(aws_ec2_client_vpn_endpoint.this.authentication_options) == 2
    error_message = "SAML and certificate together."
  }
}

run "ip_types" {
  command = plan

  variables {
    ip_types            = { endpoint = "dual-stack", traffic = "dual-stack" }
    authorization_rules = { vpc = { cidr = "2001:db8:1::/56", all_users = true } }
    routes              = { office = { cidr = "2001:db8:2::/56" }, internet = { cidr = "::/0" }, lab = { cidr = "10.9.0.0/16" } }
  }

  assert {
    condition     = aws_ec2_client_vpn_endpoint.this.endpoint_ip_address_type == "dual-stack" && aws_ec2_client_vpn_endpoint.this.traffic_ip_address_type == "dual-stack" && aws_ec2_client_vpn_endpoint.this.client_cidr_block == "172.16.0.0/22"
    error_message = "IPv6 must work next to IPv4."
  }

  assert {
    condition     = aws_ec2_client_vpn_authorization_rule.this["vpc"].target_network_cidr == "2001:db8:1::/56" && aws_ec2_client_vpn_route.this["office/a"].destination_cidr_block == "2001:db8:2::/56" && length(aws_ec2_client_vpn_route.this) == 6
    error_message = "Rules and routes must take IPv6 networks."
  }
}

run "ip_types_back_to_ipv4" {
  command = plan

  variables {
    ip_types = { endpoint = "ipv4", traffic = "ipv4" }
  }

  assert {
    condition     = aws_ec2_client_vpn_endpoint.this.endpoint_ip_address_type == "ipv4" && aws_ec2_client_vpn_endpoint.this.traffic_ip_address_type == "ipv4"
    error_message = "ipv4 must be sent to AWS, or dual-stack would stay."
  }
}

run "bad_ip_type" {
  command = plan

  variables {
    ip_types = { endpoint = "ipv6" }
  }

  expect_failures = [var.ip_types]
}

run "ipv6_rule_needs_dual_stack" {
  command = plan

  variables {
    authorization_rules = { a = { cidr = "2001:db8::/56", all_users = true } }
  }

  expect_failures = [var.authorization_rules]
}

run "transit_gateway" {
  command = plan

  variables {
    vpc             = null
    transit_gateway = { id = "tgw-0123456789abcdef0", availability_zones = ["eu-central-1a", "eu-central-1b"] }
    routes          = { main = { cidr = "10.0.0.0/16" } }
  }

  assert {
    condition     = aws_ec2_client_vpn_endpoint.this.transit_gateway_configuration[0].transit_gateway_id == "tgw-0123456789abcdef0" && aws_ec2_client_vpn_endpoint.this.transit_gateway_configuration[0].availability_zones == toset(["eu-central-1a", "eu-central-1b"])
    error_message = "The transit gateway and the zones."
  }

  assert {
    condition     = length(aws_ec2_client_vpn_network_association.this) == 0
    error_message = "No subnet associations with a transit gateway."
  }

  assert {
    condition     = join(",", keys(aws_ec2_client_vpn_route.this)) == "main" && aws_ec2_client_vpn_route.this["main"].target_vpc_subnet_id == null
    error_message = "One route without a subnet."
  }
}

run "logs_with_your_key" {
  command   = apply
  state_key = "logs"

  variables {
    connection_logs = { create = true }
    kms_key_arn     = "arn:aws:kms:eu-central-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
  }

  assert {
    condition     = aws_ec2_client_vpn_endpoint.this.connection_log_options[0].enabled == true && aws_ec2_client_vpn_endpoint.this.connection_log_options[0].cloudwatch_log_group == "/aws/client-vpn/platform-dev-remote/connections"
    error_message = "Logs go to the module log group."
  }

  assert {
    condition     = module.log_group[0].name == "/aws/client-vpn/platform-dev-remote/connections" && module.log_group[0].kms_key_arn == var.kms_key_arn && var.connection_logs.retention_in_days == 3
    error_message = "The log group uses your key and keeps 3 days."
  }
}

run "logs_with_aws_key" {
  command = plan

  variables {
    connection_logs = { create = true, retention_in_days = 3653 }
    encryption      = "aws_key"
  }

  assert {
    condition     = length(module.log_group) == 1
    error_message = "The key of AWS works without kms_key_arn."
  }
}

run "alarms_saml" {
  command = plan

  variables {
    alarms = { create = true, sns_topic_arn = "arn:aws:sns:eu-central-1:111122223333:alarms" }
  }

  assert {
    condition     = join(",", keys(output.alarm_arns)) == "idp_certificate_expiry"
    error_message = "Only the alarm with its own threshold."
  }

  assert {
    condition     = local.metric_alarms["idp_certificate_expiry"].metric_name == "IdpCertDaysToExpiry" && local.metric_alarms["idp_certificate_expiry"].threshold == 30 && local.metric_alarms["idp_certificate_expiry"].comparison_operator == "LessThanThreshold"
    error_message = "Metric and default threshold."
  }
}

run "alarms_every_key" {
  command = plan

  variables {
    authentication = { saml = { provider_arn = "arn:aws:iam::111122223333:saml-provider/login" }, certificate = { root_certificate_chain_arn = "arn:aws:acm:eu-central-1:111122223333:certificate/1a2b3c4d-8f1a-4b2c-9d3e-5f6a7b8c9d0e" } }
    client_connect = { lambda_arn = "arn:aws:lambda:eu-central-1:111122223333:function:AWSClientVPN-check" }
    alarms         = { create = true, thresholds = { authentication_failures = 20, active_connections = 200, crl_expiry = 7 } }
  }

  assert {
    condition     = join(",", keys(output.alarm_arns)) == "active_connections,authentication_failures,client_connect_errors,crl_expiry,idp_certificate_expiry"
    error_message = "Every alarm."
  }

  assert {
    condition     = local.metric_alarms["crl_expiry"].threshold == 7 && local.metric_alarms["authentication_failures"].threshold == 20 && local.metric_alarms["active_connections"].statistic == "Maximum"
    error_message = "Own thresholds."
  }

  assert {
    condition     = local.client_connect_alarms["client_connect_errors"].threshold == 1 && length(local.client_connect_alarms["client_connect_errors"].metric_queries) == 6
    error_message = "Five metrics and their sum."
  }
}

run "alarms_disabled" {
  command = plan

  variables {
    client_connect = { lambda_arn = "arn:aws:lambda:eu-central-1:111122223333:function:AWSClientVPN-check" }
    alarms         = { create = true, disabled = ["client_connect_errors", "active_connections"], thresholds = { active_connections = 5 } }
  }

  assert {
    condition     = join(",", keys(output.alarm_arns)) == "idp_certificate_expiry"
    error_message = "disabled wins over thresholds."
  }
}

run "outputs_in_a_vpc" {
  command   = apply
  state_key = "outputs"

  variables {
    self_service_portal = true
  }

  assert {
    condition     = output.id == "cvpn-endpoint-0123456789abcdef0" && output.arn == aws_ec2_client_vpn_endpoint.this.arn && output.dns_name == aws_ec2_client_vpn_endpoint.this.dns_name
    error_message = "id, arn and dns_name."
  }

  assert {
    condition     = output.self_service_portal_url == aws_ec2_client_vpn_endpoint.this.self_service_portal_url && output.transit_gateway_attachment_id == null
    error_message = "Portal address, and no attachment in a VPC."
  }
}

run "outputs_with_a_transit_gateway" {
  command   = apply
  state_key = "tgw"

  variables {
    vpc             = null
    transit_gateway = { id = "tgw-0123456789abcdef0", availability_zones = ["eu-central-1a", "eu-central-1b"] }
  }

  assert {
    condition     = output.transit_gateway_attachment_id == aws_ec2_client_vpn_endpoint.this.transit_gateway_configuration[0].transit_gateway_attachment_id && output.self_service_portal_url == null
    error_message = "The attachment for the hub."
  }
}

run "features_on" {
  command   = apply
  state_key = "toggle"

  variables {
    routes                   = { office = { cidr = "10.10.0.0/16" } }
    authorization_rules      = { eng = { cidr = "10.0.0.0/16", group_id = "engineers" } }
    connection_logs          = { create = true }
    kms_key_arn              = "arn:aws:kms:eu-central-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
    login_banner             = "Hello"
    client_route_enforcement = true
    client_connect           = { lambda_arn = "arn:aws:lambda:eu-central-1:111122223333:function:AWSClientVPN-check" }
    dns_servers              = ["10.0.0.2"]
    self_service_portal      = true
    alarms                   = { create = true }
  }

  assert {
    condition     = length(aws_ec2_client_vpn_route.this) == 2 && length(aws_ec2_client_vpn_authorization_rule.this) == 1 && length(module.log_group) == 1 && length(output.alarm_arns) == 2
    error_message = "Everything is there."
  }
}

run "features_off_again" {
  command   = apply
  state_key = "toggle"

  assert {
    condition     = length(aws_ec2_client_vpn_route.this) == 0 && length(aws_ec2_client_vpn_authorization_rule.this) == 0 && length(module.log_group) == 0 && length(output.alarm_arns) == 0
    error_message = "The extra resources are gone."
  }

  assert {
    condition     = aws_ec2_client_vpn_endpoint.this.id == "cvpn-endpoint-0123456789abcdef0" && aws_ec2_client_vpn_endpoint.this.connection_log_options[0].enabled == false && aws_ec2_client_vpn_endpoint.this.client_login_banner_options[0].enabled == false && aws_ec2_client_vpn_endpoint.this.client_connect_options[0].enabled == false && aws_ec2_client_vpn_endpoint.this.client_route_enforcement_options[0].enforced == false && aws_ec2_client_vpn_endpoint.this.self_service_portal == "disabled"
    error_message = "The endpoint stays, with the features off."
  }

  assert {
    condition     = length(aws_ec2_client_vpn_network_association.this) == 2
    error_message = "The associations stay."
  }
}

run "null_inputs" {
  command = plan

  variables {
    tags                          = null
    transit_gateway               = null
    split_tunnel                  = null
    session_timeout_hours         = null
    disconnect_on_session_timeout = null
    client_route_enforcement      = null
    login_banner                  = null
    dns_servers                   = null
    transport_protocol            = null
    vpn_port                      = null
    self_service_portal           = null
    client_connect                = null
    authentication                = { saml = { provider_arn = "arn:aws:iam::111122223333:saml-provider/login", self_service_provider_arn = null }, certificate = null, active_directory = null }
    authorization_rules           = { all = { cidr = "10.0.0.0/16", group_id = null, all_users = true, description = null }, eng = { cidr = "10.1.0.0/16", group_id = "eng", all_users = null } }
    routes                        = { office = { cidr = "10.10.0.0/16", description = null } }
    connection_logs               = { create = null, retention_in_days = null }
    encryption                    = null
    kms_key_arn                   = null
    alarms                        = { create = null, sns_topic_arn = null, disabled = null, thresholds = null }
  }

  assert {
    condition     = aws_ec2_client_vpn_endpoint.this.split_tunnel == true && aws_ec2_client_vpn_endpoint.this.session_timeout_hours == 12 && aws_ec2_client_vpn_endpoint.this.disconnect_on_session_timeout == true && aws_ec2_client_vpn_endpoint.this.vpn_port == 443 && aws_ec2_client_vpn_endpoint.this.transport_protocol == "udp" && aws_ec2_client_vpn_endpoint.this.connection_log_options[0].enabled == false && length(output.alarm_arns) == 0
    error_message = "null must mean the default."
  }
}

run "limits_low" {
  command = plan

  variables {
    client_cidr           = "172.16.0.0/22"
    session_timeout_hours = 8
    login_banner          = "a"
    vpc                   = { id = "vpc-01234567", subnet_ids = { a = "subnet-01234567", b = "subnet-01234568" }, security_group_ids = ["sg-01234567"] }
  }

  assert {
    condition     = length(aws_ec2_client_vpn_network_association.this) == 2
    error_message = "Lowest values."
  }
}

run "limits_high" {
  command = plan

  variables {
    name                  = format("%0187d", 0)
    client_cidr           = "172.16.0.0/12"
    session_timeout_hours = 24
    login_banner          = format("%01400d", 0)
    tags                  = { for index in range(46) : "key${index}" => "value" }
    vpc                   = { id = "vpc-0123456789abcdef0", subnet_ids = { a = "subnet-0123456789abcdef0", b = "subnet-0123456789abcdef1" }, security_group_ids = ["sg-00000001", "sg-00000002", "sg-00000003", "sg-00000004", "sg-00000005"] }
  }

  assert {
    condition     = length(aws_ec2_client_vpn_endpoint.this.security_group_ids) == 5
    error_message = "Highest values."
  }
}

run "limits_five_zones" {
  command = plan

  variables {
    vpc             = null
    transit_gateway = { id = "tgw-0123456789abcdef0", availability_zones = ["us-east-1a", "us-east-1b", "us-east-1c", "us-east-1d", "us-east-1e"] }
  }

  assert {
    condition     = length(aws_ec2_client_vpn_endpoint.this.transit_gateway_configuration[0].availability_zones) == 5
    error_message = "Five zones."
  }
}

run "bad_application" {
  command = plan

  variables {
    application = "plat form"
  }

  expect_failures = [var.application]
}

run "bad_environment" {
  command = plan

  variables {
    environment = "production"
  }

  expect_failures = [var.environment]
}

run "bad_name" {
  command = plan

  variables {
    name = "a:b"
  }

  expect_failures = [var.name]
}

run "name_too_long" {
  command = plan

  variables {
    name = format("%0188d", 0)
  }

  expect_failures = [var.name]
}

run "too_many_tags" {
  command = plan

  variables {
    tags = { for index in range(47) : "key${index}" => "value" }
  }

  expect_failures = [var.tags]
}

run "bad_tag_key" {
  command = plan

  variables {
    tags = { "a*b" = "v" }
  }

  expect_failures = [var.tags]
}

run "reserved_tag_key" {
  command = plan

  variables {
    tags = { "AWS:x" = "v" }
  }

  expect_failures = [var.tags]
}

run "bad_server_certificate" {
  command = plan

  variables {
    server_certificate_arn = "certificate"
  }

  expect_failures = [var.server_certificate_arn]
}

run "client_cidr_too_small" {
  command = plan

  variables {
    client_cidr = "172.16.0.0/23"
  }

  expect_failures = [var.client_cidr]
}

run "client_cidr_too_large" {
  command = plan

  variables {
    client_cidr = "10.0.0.0/11"
  }

  expect_failures = [var.client_cidr]
}

run "client_cidr_not_a_network" {
  command = plan

  variables {
    client_cidr = "172.16.0.1/22"
  }

  expect_failures = [var.client_cidr]
}

run "no_authentication" {
  command = plan

  variables {
    authentication = {}
  }

  expect_failures = [var.authentication]
}

run "saml_and_active_directory" {
  command = plan

  variables {
    authentication = { saml = { provider_arn = "arn:aws:iam::111122223333:saml-provider/login" }, active_directory = { directory_id = "d-0123456789" } }
  }

  expect_failures = [var.authentication]
}

run "bad_saml_provider" {
  command = plan

  variables {
    authentication = { saml = { provider_arn = "login" } }
  }

  expect_failures = [var.authentication]
}

run "bad_portal_provider" {
  command = plan

  variables {
    authentication      = { saml = { provider_arn = "arn:aws:iam::111122223333:saml-provider/login", self_service_provider_arn = "portal" } }
    self_service_portal = true
  }

  expect_failures = [var.authentication]
}

run "bad_client_certificate" {
  command = plan

  variables {
    authentication = { certificate = { root_certificate_chain_arn = "ca" } }
  }

  expect_failures = [var.authentication]
}

run "bad_directory" {
  command = plan

  variables {
    authentication = { active_directory = { directory_id = "corp" } }
  }

  expect_failures = [var.authentication]
}

run "no_target" {
  command = plan

  variables {
    vpc = null
  }

  expect_failures = [var.vpc]
}

run "two_targets" {
  command = plan

  variables {
    transit_gateway = { id = "tgw-0123456789abcdef0", availability_zones = ["eu-central-1a", "eu-central-1b"] }
  }

  expect_failures = [var.vpc]
}

run "bad_vpc_id" {
  command = plan

  variables {
    vpc = { id = "main", subnet_ids = { a = "subnet-0123456789abcdef0", b = "subnet-0123456789abcdef1" }, security_group_ids = ["sg-0123456789abcdef0"] }
  }

  expect_failures = [var.vpc]
}

run "one_subnet" {
  command = plan

  variables {
    vpc    = { id = "vpc-0123456789abcdef0", subnet_ids = { a = "subnet-0123456789abcdef0" }, security_group_ids = ["sg-0123456789abcdef0"] }
    routes = { offices = { cidr = "10.50.0.0/16" } }
  }

  assert {
    condition     = length(aws_ec2_client_vpn_network_association.this) == 1 && length(aws_ec2_client_vpn_route.this) == 1
    error_message = "One subnet in one zone is enough, with one route."
  }
}

run "no_subnet" {
  command = plan

  variables {
    vpc = { id = "vpc-0123456789abcdef0", subnet_ids = {}, security_group_ids = ["sg-0123456789abcdef0"] }
  }

  expect_failures = [var.vpc]
}

run "bad_subnet_label" {
  command = plan

  variables {
    vpc = { id = "vpc-0123456789abcdef0", subnet_ids = { "a/1" = "subnet-0123456789abcdef0", b = "subnet-0123456789abcdef1" }, security_group_ids = ["sg-0123456789abcdef0"] }
  }

  expect_failures = [var.vpc]
}

run "same_subnet_twice" {
  command = plan

  variables {
    vpc = { id = "vpc-0123456789abcdef0", subnet_ids = { a = "subnet-0123456789abcdef0", b = "subnet-0123456789abcdef0" }, security_group_ids = ["sg-0123456789abcdef0"] }
  }

  expect_failures = [var.vpc]
}

run "bad_subnet_id" {
  command = plan

  variables {
    vpc = { id = "vpc-0123456789abcdef0", subnet_ids = { a = "one", b = "two" }, security_group_ids = ["sg-0123456789abcdef0"] }
  }

  expect_failures = [var.vpc]
}

run "no_security_group" {
  command = plan

  variables {
    vpc = { id = "vpc-0123456789abcdef0", subnet_ids = { a = "subnet-0123456789abcdef0", b = "subnet-0123456789abcdef1" }, security_group_ids = [] }
  }

  expect_failures = [var.vpc]
}

run "six_security_groups" {
  command = plan

  variables {
    vpc = { id = "vpc-0123456789abcdef0", subnet_ids = { a = "subnet-0123456789abcdef0", b = "subnet-0123456789abcdef1" }, security_group_ids = ["sg-00000001", "sg-00000002", "sg-00000003", "sg-00000004", "sg-00000005", "sg-00000006"] }
  }

  expect_failures = [var.vpc]
}

run "bad_transit_gateway_id" {
  command = plan

  variables {
    vpc             = null
    transit_gateway = { id = "hub", availability_zones = ["eu-central-1a", "eu-central-1b"] }
  }

  expect_failures = [var.transit_gateway]
}

run "one_zone" {
  command = plan

  variables {
    vpc             = null
    transit_gateway = { id = "tgw-0123456789abcdef0", availability_zones = ["eu-central-1a"] }
  }

  assert {
    condition     = length(aws_ec2_client_vpn_endpoint.this.transit_gateway_configuration[0].availability_zones) == 1
    error_message = "One zone is enough on a transit gateway."
  }
}

run "no_zone" {
  command = plan

  variables {
    vpc             = null
    transit_gateway = { id = "tgw-0123456789abcdef0", availability_zones = [] }
  }

  expect_failures = [var.transit_gateway]
}

run "bad_zone_name" {
  command = plan

  variables {
    vpc             = null
    transit_gateway = { id = "tgw-0123456789abcdef0", availability_zones = ["euc1-az1", "euc1-az2"] }
  }

  expect_failures = [var.transit_gateway]
}

run "bad_rule_key" {
  command = plan

  variables {
    authorization_rules = { "a/b" = { cidr = "10.0.0.0/16", all_users = true } }
  }

  expect_failures = [var.authorization_rules]
}

run "null_rule" {
  command = plan

  variables {
    authorization_rules = { "one" = null }
  }

  expect_failures = [var.authorization_rules]
}

run "bad_rule_cidr" {
  command = plan

  variables {
    authorization_rules = { "one" = { cidr = "10.0.0.1/16", all_users = true } }
  }

  expect_failures = [var.authorization_rules]
}

run "rule_for_nobody" {
  command = plan

  variables {
    authorization_rules = { "one" = { cidr = "10.0.0.0/16" } }
  }

  expect_failures = [var.authorization_rules]
}

run "rule_for_group_and_everybody" {
  command = plan

  variables {
    authorization_rules = { "one" = { cidr = "10.0.0.0/16", group_id = "eng", all_users = true } }
  }

  expect_failures = [var.authorization_rules]
}

run "group_with_comma" {
  command = plan

  variables {
    authorization_rules = { "one" = { cidr = "10.0.0.0/16", group_id = "a,b" } }
  }

  expect_failures = [var.authorization_rules]
}

run "group_with_certificate_only" {
  command = plan

  variables {
    authentication      = { certificate = { root_certificate_chain_arn = "arn:aws:acm:eu-central-1:111122223333:certificate/1a2b3c4d-8f1a-4b2c-9d3e-5f6a7b8c9d0e" } }
    authorization_rules = { "one" = { cidr = "10.0.0.0/16", group_id = "eng" } }
  }

  expect_failures = [var.authorization_rules]
}

run "directory_group_by_name" {
  command = plan

  variables {
    authentication      = { active_directory = { directory_id = "d-0123456789" } }
    authorization_rules = { "one" = { cidr = "10.0.0.0/16", group_id = "Domain Admins" } }
  }

  expect_failures = [var.authorization_rules]
}

run "same_rule_twice" {
  command = plan

  variables {
    authorization_rules = { one = { cidr = "10.0.0.0/16", group_id = "eng" }, two = { cidr = "10.0.0.0/16", group_id = "eng" } }
  }

  expect_failures = [var.authorization_rules]
}

run "bad_route_key" {
  command = plan

  variables {
    routes = { "a/b" = { cidr = "10.10.0.0/16" } }
  }

  expect_failures = [var.routes]
}

run "null_route" {
  command = plan

  variables {
    routes = { one = null }
  }

  expect_failures = [var.routes]
}

run "bad_route_cidr" {
  command = plan

  variables {
    routes = { one = { cidr = "2001:db8::/32" } }
  }

  expect_failures = [var.routes]
}

run "same_route_twice" {
  command = plan

  variables {
    routes = { one = { cidr = "10.10.0.0/16" }, two = { cidr = "10.10.0.0/16" } }
  }

  expect_failures = [var.routes]
}

run "route_over_client_range" {
  command = plan

  variables {
    routes = { one = { cidr = "172.16.0.0/16" } }
  }

  expect_failures = [var.routes]
}

run "bad_session_timeout" {
  command = plan

  variables {
    session_timeout_hours = 11
  }

  expect_failures = [var.session_timeout_hours]
}

run "empty_banner" {
  command = plan

  variables {
    login_banner = ""
  }

  expect_failures = [var.login_banner]
}

run "banner_too_long" {
  command = plan

  variables {
    login_banner = format("%01401d", 0)
  }

  expect_failures = [var.login_banner]
}

run "three_dns_servers" {
  command = plan

  variables {
    dns_servers = ["10.0.0.2", "10.0.0.3", "10.0.0.4"]
  }

  expect_failures = [var.dns_servers]
}

run "bad_dns_server" {
  command = plan

  variables {
    dns_servers = ["resolver.example.com"]
  }

  expect_failures = [var.dns_servers]
}

run "bad_protocol" {
  command = plan

  variables {
    transport_protocol = "icmp"
  }

  expect_failures = [var.transport_protocol]
}

run "bad_port" {
  command = plan

  variables {
    vpn_port = 8443
  }

  expect_failures = [var.vpn_port]
}

run "portal_with_certificate" {
  command = plan

  variables {
    self_service_portal = true
    authentication      = { certificate = { root_certificate_chain_arn = "arn:aws:acm:eu-central-1:111122223333:certificate/1a2b3c4d-8f1a-4b2c-9d3e-5f6a7b8c9d0e" } }
  }

  expect_failures = [var.self_service_portal]
}

run "portal_provider_without_portal" {
  command = plan

  variables {
    authentication = { saml = { provider_arn = "arn:aws:iam::111122223333:saml-provider/login", self_service_provider_arn = "arn:aws:iam::111122223333:saml-provider/portal" } }
  }

  expect_failures = [var.self_service_portal]
}

run "bad_function_name" {
  command = plan

  variables {
    client_connect = { lambda_arn = "arn:aws:lambda:eu-central-1:111122223333:function:check" }
  }

  expect_failures = [var.client_connect]
}

run "bad_retention" {
  command = plan

  variables {
    connection_logs = { retention_in_days = 0 }
  }

  expect_failures = [var.connection_logs]
}

run "bad_encryption" {
  command = plan

  variables {
    encryption = "off"
  }

  expect_failures = [var.encryption]
}

run "bad_key" {
  command = plan

  variables {
    connection_logs = { create = true }
    kms_key_arn     = "alias/logs"
  }

  expect_failures = [var.kms_key_arn]
}

run "logs_without_key" {
  command = plan

  variables {
    connection_logs = { create = true }
  }

  expect_failures = [var.kms_key_arn]
}

run "unknown_alarm" {
  command = plan

  variables {
    alarms = { disabled = ["cpu"] }
  }

  expect_failures = [var.alarms]
}

run "negative_threshold" {
  command = plan

  variables {
    alarms = { thresholds = { authentication_failures = -1 } }
  }

  expect_failures = [var.alarms]
}

run "alarm_that_cannot_exist" {
  command = plan

  variables {
    alarms = { create = true, thresholds = { crl_expiry = 7 } }
  }

  expect_failures = [var.alarms]
}

run "no_alarm_to_create" {
  command = plan

  variables {
    authentication = { active_directory = { directory_id = "d-0123456789" } }
    alarms         = { create = true }
  }

  expect_failures = [var.alarms]
}

run "bad_alarm_topic" {
  command = plan

  variables {
    alarms = { sns_topic_arn = "alarms" }
  }

  expect_failures = [var.alarms]
}
