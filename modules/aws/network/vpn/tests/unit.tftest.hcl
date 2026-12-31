variables {
  application = "shop"
  environment = "dev"
  name        = "vpn"
  target      = { type = "transit_gateway", transit_gateway_id = "tgw-0123456789abcdef0" }
  connections = { berlin = { preshared_key_secret = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:vpn-AbCdEf" }, ip_address = "198.51.100.10", bgp_asn = 65010 } }
}

mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws" }
  }

  mock_data "aws_region" {
    defaults = { region = "eu-west-1" }
  }

  mock_data "aws_kms_key" {
    defaults = {
      arn            = "arn:aws:kms:eu-west-1:111122223333:key/1a2b3c4d-1a2b-4c3d-8e4f-1a2b3c4d5e6f"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  mock_resource "aws_customer_gateway" {
    defaults = { id = "cgw-0123456789abcdef0" }
  }

  mock_resource "aws_vpn_gateway" {
    defaults = { id = "vgw-0123456789abcdef0" }
  }

  mock_resource "aws_vpn_concentrator" {
    defaults = {
      vpn_concentrator_id           = "vcn-0123456789abcdef0"
      transit_gateway_attachment_id = "tgw-attach-0123456789abcdef1"
    }
  }

  mock_resource "aws_cloudformation_stack" {
    defaults = {
      id = "arn:aws:cloudformation:eu-west-1:111122223333:stack/mocked/1a2b3c4d-1a2b-4c3d-8e4f-1a2b3c4d5e6f"
      outputs = {
        Id  = "vpn-0123456789abcdef0"
        Arn = "arn:aws:ec2:eu-west-1:111122223333:vpn-connection/vpn-0123456789abcdef0"
      }
    }
  }

  mock_data "aws_ec2_transit_gateway_vpn_attachment" {
    defaults = { id = "tgw-attach-0123456789abcdef0" }
  }

  mock_resource "aws_networkmanager_site_to_site_vpn_attachment" {
    defaults = { id = "attachment-0123456789abcdef0" }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = { arn = "arn:aws:logs:eu-west-1:111122223333:log-group:mocked" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:eu-west-1:111122223333:alarm:mocked" }
  }

  mock_resource "aws_cloudwatch_event_rule" {
    defaults = { arn = "arn:aws:events:eu-west-1:111122223333:rule/mocked" }
  }
}

run "defaults" {
  command = apply

  assert {
    condition     = jsondecode(aws_cloudformation_stack.this["berlin"].template_body).Resources.Connection.Type == "AWS::EC2::VPNConnection" && jsondecode(aws_cloudformation_stack.this["berlin"].template_body).Resources.Connection.Properties.Type == "ipsec.1" && jsondecode(aws_cloudformation_stack.this["berlin"].template_body).Resources.Connection.Properties.CustomerGatewayId == "cgw-0123456789abcdef0" && jsondecode(aws_cloudformation_stack.this["berlin"].template_body).Resources.Connection.Properties.StaticRoutesOnly == false && jsondecode(aws_cloudformation_stack.this["berlin"].template_body).Resources.Connection.Properties.TransitGatewayId == "tgw-0123456789abcdef0" && jsondecode(aws_cloudformation_stack.this["berlin"].template_body).Resources.Connection.Properties.TunnelBandwidth == "standard" && jsondecode(aws_cloudformation_stack.this["berlin"].template_body).Resources.Connection.Properties.TunnelInsideIpVersion == "ipv4" && jsondecode(aws_cloudformation_stack.this["berlin"].template_body).Resources.Connection.Properties.LocalIpv4NetworkCidr == "0.0.0.0/0" && jsondecode(aws_cloudformation_stack.this["berlin"].template_body).Resources.Connection.Properties.RemoteIpv4NetworkCidr == "0.0.0.0/0"
    error_message = "The connection must use BGP and the standard bandwidth, on the transit gateway."
  }

  assert {
    condition     = length(setintersection(keys(jsondecode(aws_cloudformation_stack.this["berlin"].template_body).Resources.Connection.Properties), ["PreSharedKeyStorage", "EnableAcceleration", "OutsideIpAddressType", "TransportTransitGatewayAttachmentId", "VpnGatewayId", "VpnConcentratorId", "LocalIpv6NetworkCidr", "RemoteIpv6NetworkCidr"])) == 0
    error_message = "AWS must not make a secret, and nothing optional may be sent."
  }

  assert {
    condition     = jsondecode(aws_cloudformation_stack.this["berlin"].template_body).Resources.Connection.Properties.VpnTunnelOptionsSpecifications[0].PreSharedKey == "{{resolve:secretsmanager:arn:aws:secretsmanager:eu-west-1:111122223333:secret:vpn-AbCdEf:SecretString:tunnel1}}" && jsondecode(aws_cloudformation_stack.this["berlin"].template_body).Resources.Connection.Properties.VpnTunnelOptionsSpecifications[1].PreSharedKey == "{{resolve:secretsmanager:arn:aws:secretsmanager:eu-west-1:111122223333:secret:vpn-AbCdEf:SecretString:tunnel2}}"
    error_message = "The template must have only references to the two keys."
  }

  assert {
    condition     = length(jsondecode(aws_cloudformation_stack.this["berlin"].template_body).Resources.Connection.Properties.VpnTunnelOptionsSpecifications) == 2 && alltrue([for tunnel in jsondecode(aws_cloudformation_stack.this["berlin"].template_body).Resources.Connection.Properties.VpnTunnelOptionsSpecifications : jsonencode(tunnel.IKEVersions[*].Value) == jsonencode(["ikev2"]) && jsonencode(tunnel.Phase1EncryptionAlgorithms[*].Value) == jsonencode(["AES256-GCM-16"]) && jsonencode(tunnel.Phase1IntegrityAlgorithms[*].Value) == jsonencode(["SHA2-256", "SHA2-384", "SHA2-512"]) && jsonencode(tunnel.Phase1DHGroupNumbers[*].Value) == jsonencode([19, 20, 21]) && jsonencode(tunnel.Phase2EncryptionAlgorithms[*].Value) == jsonencode(["AES256-GCM-16"]) && jsonencode(tunnel.Phase2IntegrityAlgorithms[*].Value) == jsonencode(["SHA2-256", "SHA2-384", "SHA2-512"]) && jsonencode(tunnel.Phase2DHGroupNumbers[*].Value) == jsonencode([19, 20, 21])])
    error_message = "Both tunnels must take only IKEv2, AES-GCM, SHA2 and the groups 19, 20 and 21."
  }

  assert {
    condition     = length(jsondecode(aws_cloudformation_stack.this["berlin"].template_body).Resources.Connection.Properties.VpnTunnelOptionsSpecifications) == 2 && alltrue([for tunnel in jsondecode(aws_cloudformation_stack.this["berlin"].template_body).Resources.Connection.Properties.VpnTunnelOptionsSpecifications : tunnel.Phase1LifetimeSeconds == 28800 && tunnel.Phase2LifetimeSeconds == 3600 && tunnel.RekeyMarginTimeSeconds == 270 && tunnel.ReplayWindowSize == 1024 && tunnel.StartupAction == "add" && tunnel.DPDTimeoutAction == "clear" && tunnel.DPDTimeoutSeconds == 30 && tunnel.EnableTunnelLifecycleControl == false])
    error_message = "Both tunnels must get the AWS defaults for the other options."
  }

  assert {
    condition     = length(jsondecode(aws_cloudformation_stack.this["berlin"].template_body).Resources.Connection.Properties.VpnTunnelOptionsSpecifications) == 2 && alltrue([for tunnel in jsondecode(aws_cloudformation_stack.this["berlin"].template_body).Resources.Connection.Properties.VpnTunnelOptionsSpecifications : tunnel.LogOptions.CloudwatchLogOptions.LogEnabled == false && tunnel.LogOptions.CloudwatchLogOptions.BgpLogEnabled == false && length(tunnel.LogOptions.CloudwatchLogOptions) == 2 && length(setintersection(keys(tunnel), ["TunnelInsideCidr", "TunnelInsideIpv6Cidr"])) == 0])
    error_message = "Logs must be sent as off, so that turning them off works later."
  }

  assert {
    condition     = aws_customer_gateway.this["berlin"].ip_address == "198.51.100.10" && aws_customer_gateway.this["berlin"].bgp_asn == "65010" && aws_customer_gateway.this["berlin"].bgp_asn_extended == null && aws_customer_gateway.this["berlin"].device_name == "shop-dev-vpn-berlin" && aws_customer_gateway.this["berlin"].certificate_arn == null
    error_message = "The customer gateway must describe the device."
  }

  assert {
    condition     = aws_customer_gateway.this["berlin"].tags == tomap({ Application = "shop", Environment = "dev", Name = "shop-dev-vpn-berlin", ManagedBy = "Terraform" }) && aws_cloudformation_stack.this["berlin"].tags == tomap({ Application = "shop", Environment = "dev", Name = "shop-dev-vpn-berlin", ManagedBy = "Terraform" }) && tomap({ for tag in jsondecode(aws_cloudformation_stack.this["berlin"].template_body).Resources.Connection.Properties.Tags : tag.Key => tag.Value }) == tomap({ Application = "shop", Environment = "dev", Name = "shop-dev-vpn-berlin", ManagedBy = "Terraform" })
    error_message = "The governance tags must be on the customer gateway, the stack and the connection."
  }

  assert {
    condition     = aws_cloudformation_stack.this["berlin"].name == "shop-dev-vpn-vpn-berlin" && jsondecode(aws_cloudformation_stack.this["berlin"].policy_body).Statement[1].Effect == "Deny" && jsondecode(aws_cloudformation_stack.this["berlin"].policy_body).Statement[1].Action == "Update:Replace"
    error_message = "CloudFormation must never replace a connection by itself."
  }

  assert {
    condition     = length(aws_vpn_gateway.this) + length(aws_vpn_gateway_attachment.this) + length(aws_vpn_concentrator.this) + length(aws_networkmanager_site_to_site_vpn_attachment.this) + length(aws_vpn_gateway_route_propagation.this) + length(aws_route.this) + length(aws_vpn_connection_route.this) + length(module.log_group) + length(module.alarms.alarm_arns) + length(aws_cloudwatch_event_rule.alert) + length(aws_cloudwatch_event_target.alert) == 0
    error_message = "Nothing optional may exist by default."
  }
}

run "outputs_transit_gateway" {
  command = apply

  assert {
    condition     = output.ids["berlin"] == "vpn-0123456789abcdef0" && endswith(output.arns["berlin"], "vpn-connection/vpn-0123456789abcdef0")
    error_message = "ids and arns must have the connection."
  }

  assert {
    condition     = output.attachment_ids["berlin"] == "tgw-attach-0123456789abcdef0" && output.concentrator_attachment_id == null && output.vpn_gateway_id == null
    error_message = "Only the attachment of the connection may be set."
  }

  assert {
    condition     = data.aws_ec2_transit_gateway_vpn_attachment.this["berlin"].transit_gateway_id == "tgw-0123456789abcdef0" && data.aws_ec2_transit_gateway_vpn_attachment.this["berlin"].vpn_connection_id == "vpn-0123456789abcdef0"
    error_message = "The attachment must be looked up by the gateway and the connection."
  }

  assert {
    condition     = jsondecode(aws_cloudformation_stack.this["berlin"].template_body).Outputs.Id.Value.Ref == "Connection" && jsondecode(aws_cloudformation_stack.this["berlin"].template_body).Outputs.Arn.Value["Fn::Sub"] == "arn:$${AWS::Partition}:ec2:$${AWS::Region}:$${AWS::AccountId}:vpn-connection/$${Connection}" && length(jsondecode(aws_cloudformation_stack.this["berlin"].template_body).Outputs) == 2
    error_message = "The stack must return only the ID and the ARN."
  }

  assert {
    condition     = aws_ec2_tag.attachment_name["berlin"].resource_id == "tgw-attach-0123456789abcdef0" && aws_ec2_tag.attachment_name["berlin"].key == "Name" && aws_ec2_tag.attachment_name["berlin"].value == "shop-dev-vpn-berlin"
    error_message = "The attachment must get a name."
  }

  assert {
    condition     = length(output.alarm_arns) == 0
    error_message = "There must be no alarm."
  }
}

run "environment_prod" {
  command = plan

  variables {
    environment = "prod"
  }

  assert {
    condition     = aws_cloudformation_stack.this["berlin"].name == "shop-prod-vpn-vpn-berlin" && length(aws_vpn_gateway.this) + length(aws_vpn_gateway_attachment.this) + length(aws_vpn_concentrator.this) + length(aws_networkmanager_site_to_site_vpn_attachment.this) + length(aws_vpn_gateway_route_propagation.this) + length(aws_route.this) + length(aws_vpn_connection_route.this) + length(module.log_group) + length(module.alarms.alarm_arns) + length(aws_cloudwatch_event_rule.alert) + length(aws_cloudwatch_event_target.alert) == 0
    error_message = "The environment must only change the name."
  }
}

run "tags_merge" {
  command = apply

  variables {
    tags        = { Team = "net", Name = "x" }
    connections = { berlin = { preshared_key_secret = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:vpn-AbCdEf" }, ip_address = "198.51.100.10", bgp_asn = 65010, tags = { Office = "berlin", Team = "office" } } }
  }

  assert {
    condition     = tomap({ for tag in jsondecode(aws_cloudformation_stack.this["berlin"].template_body).Resources.Connection.Properties.Tags : tag.Key => tag.Value }) == tomap({ Application = "shop", Environment = "dev", Name = "shop-dev-vpn-berlin", ManagedBy = "Terraform", Team = "office", Office = "berlin" })
    error_message = "Tags of the connection win over tags, and governance tags win over both."
  }
}

run "tags_at_limit" {
  command = apply

  variables {
    tags = { for index in range(46) : "team-${index}" => "x" }
  }

  assert {
    condition     = length(jsondecode(aws_cloudformation_stack.this["berlin"].template_body).Resources.Connection.Properties.Tags) == 50
    error_message = "46 tags of the caller must be accepted."
  }
}

run "name_at_limit" {
  command = plan

  variables {
    name = replace(format("%182s", ""), " ", "x")
  }

  assert {
    condition     = length(local.rendered_name) == 191 && length(aws_cloudformation_stack.this["berlin"].name) == 128 && can(regex("^vpn-shop-dev-x+-[0-9a-f]{5}$", aws_cloudformation_stack.this["berlin"].name))
    error_message = "191 characters must be accepted, with a shorter name for the stack."
  }
}

run "null_fields" {
  command = apply

  variables {
    connections = { berlin = { preshared_key_secret = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:vpn-AbCdEf", version_id = null, tunnel1_key = null, tunnel2_key = null }, ip_address = "198.51.100.10", bgp_asn = 65010, certificate_arn = null, routing = null, static_routes = null, office_cidr_block = null, aws_cidr_block = null, ip_version = null, bandwidth = null, acceleration = null, direct_connect = null, tunnel_inside_cidr_blocks = null, tunnel_inside_ipv6_cidr_blocks = null, tunnel_options = null, tags = null } }
    routes      = { route_table_ids = null, destination_cidr_blocks = null }
    tunnel_logs = { create = null, types = null, retention_in_days = null }
    alarms      = { create = null, sns_topic_arn = null, disabled = null, thresholds = null }
    kms_key_arn = null
  }

  assert {
    condition     = jsondecode(aws_cloudformation_stack.this["berlin"].template_body).Resources.Connection.Properties.StaticRoutesOnly == false && jsondecode(aws_cloudformation_stack.this["berlin"].template_body).Resources.Connection.Properties.TunnelBandwidth == "standard" && jsondecode(aws_cloudformation_stack.this["berlin"].template_body).Resources.Connection.Properties.VpnTunnelOptionsSpecifications[1].PreSharedKey == "{{resolve:secretsmanager:arn:aws:secretsmanager:eu-west-1:111122223333:secret:vpn-AbCdEf:SecretString:tunnel2}}" && jsonencode(jsondecode(aws_cloudformation_stack.this["berlin"].template_body).Resources.Connection.Properties.VpnTunnelOptionsSpecifications[0].IKEVersions[*].Value) == jsonencode(["ikev2"]) && length(aws_vpn_gateway.this) + length(aws_vpn_gateway_attachment.this) + length(aws_vpn_concentrator.this) + length(aws_networkmanager_site_to_site_vpn_attachment.this) + length(aws_vpn_gateway_route_propagation.this) + length(aws_route.this) + length(aws_vpn_connection_route.this) + length(module.log_group) + length(module.alarms.alarm_arns) + length(aws_cloudwatch_event_rule.alert) + length(aws_cloudwatch_event_target.alert) == 0
    error_message = "Null must behave like a field that is not set."
  }
}

run "no_connections" {
  command = plan

  variables {
    connections = {}
  }

  assert {
    condition     = length(aws_cloudformation_stack.this) + length(aws_customer_gateway.this) + length(data.aws_ec2_transit_gateway_vpn_attachment.this) == 0
    error_message = "No connection may exist."
  }
}

run "asn_two_bytes_limit" {
  command = plan

  variables {
    connections = { berlin = { preshared_key_secret = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:vpn-AbCdEf" }, ip_address = "198.51.100.10", bgp_asn = 2147483647 } }
  }

  assert {
    condition     = aws_customer_gateway.this["berlin"].bgp_asn == "2147483647" && aws_customer_gateway.this["berlin"].bgp_asn_extended == null
    error_message = "The largest number for bgp_asn must stay there."
  }
}

run "asn_extended" {
  command = plan

  variables {
    connections = { berlin = { preshared_key_secret = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:vpn-AbCdEf" }, ip_address = "198.51.100.10", bgp_asn = 2147483648 } }
  }

  assert {
    condition     = aws_customer_gateway.this["berlin"].bgp_asn == null && aws_customer_gateway.this["berlin"].bgp_asn_extended == "2147483648"
    error_message = "A larger number must use bgp_asn_extended."
  }
}

run "asn_highest" {
  command = plan

  variables {
    connections = { berlin = { preshared_key_secret = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:vpn-AbCdEf" }, ip_address = "198.51.100.10", bgp_asn = 4294967295 } }
  }

  assert {
    condition     = aws_customer_gateway.this["berlin"].bgp_asn_extended == "4294967295"
    error_message = "The highest number must be accepted."
  }
}

run "certificate" {
  command = apply

  variables {
    connections = { munich = { bgp_asn = 65020, certificate_arn = "arn:aws:acm:eu-west-1:111122223333:certificate/x" } }
  }

  assert {
    condition     = aws_customer_gateway.this["munich"].certificate_arn == "arn:aws:acm:eu-west-1:111122223333:certificate/x" && aws_customer_gateway.this["munich"].ip_address == null
    error_message = "A certificate must work without an address."
  }

  assert {
    condition     = aws_customer_gateway.this["munich"].device_name == "shop-dev-vpn-munich-${substr(md5("arn:aws:acm:eu-west-1:111122223333:certificate/x"), 0, 5)}"
    error_message = "A new certificate must give a new device name, else AWS returns the old customer gateway."
  }

  assert {
    condition     = alltrue([for tunnel in jsondecode(aws_cloudformation_stack.this["munich"].template_body).Resources.Connection.Properties.VpnTunnelOptionsSpecifications : !can(tunnel.PreSharedKey)]) && length(setintersection(keys(jsondecode(aws_cloudformation_stack.this["munich"].template_body).Resources.Connection.Properties), ["PreSharedKeyStorage"])) == 0
    error_message = "There is no key with a certificate."
  }
}

run "preshared_key_version" {
  command = apply

  variables {
    connections = { berlin = { ip_address = "198.51.100.10", bgp_asn = 65010, preshared_key_secret = { arn = "arn:aws:secretsmanager:eu-west-1:444455556666:secret:offices/berlin-AbCdEf", version_id = "1a2b3c4d-1a2b-4c3d-8e4f-1a2b3c4d5e6f", tunnel1_key = "berlin.1", tunnel2_key = "berlin_2" } } }
  }

  assert {
    condition     = jsondecode(aws_cloudformation_stack.this["berlin"].template_body).Resources.Connection.Properties.VpnTunnelOptionsSpecifications[0].PreSharedKey == "{{resolve:secretsmanager:arn:aws:secretsmanager:eu-west-1:444455556666:secret:offices/berlin-AbCdEf:SecretString:berlin.1::1a2b3c4d-1a2b-4c3d-8e4f-1a2b3c4d5e6f}}" && jsondecode(aws_cloudformation_stack.this["berlin"].template_body).Resources.Connection.Properties.VpnTunnelOptionsSpecifications[1].PreSharedKey == "{{resolve:secretsmanager:arn:aws:secretsmanager:eu-west-1:444455556666:secret:offices/berlin-AbCdEf:SecretString:berlin_2::1a2b3c4d-1a2b-4c3d-8e4f-1a2b3c4d5e6f}}"
    error_message = "The references must name the version and the keys of the caller."
  }
}

run "replacement_inputs" {
  command = apply

  variables {
    target      = { type = "vpn_concentrator", transit_gateway_id = "tgw-0123456789abcdef0" }
    connections = { berlin = { ip_address = "198.51.100.10", bgp_asn = 65010, office_cidr_block = "192.168.0.0/16", aws_cidr_block = "10.0.0.0/8", preshared_key_secret = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:vpn-AbCdEf" } } }
  }

  assert {
    condition     = jsonencode(terraform_data.replace_connection["berlin"].input) == jsonencode({ acceleration = false, aws_cidr_block = "10.0.0.0/8", cloud_wan = false, direct_connect = null, ip_version = "ipv4", office_cidr_block = "192.168.0.0/16", preshared_key = true, routing = "bgp", vpn_concentrator_id = "vcn-0123456789abcdef0" })
    error_message = "Every setting that AWS cannot change must replace the stack, so that the plan shows it."
  }
}

run "stack_name_other_characters" {
  command = plan

  variables {
    name = "vpn_1.2"
  }

  assert {
    condition     = can(regex("^vpn-shop-dev-vpn-1-2-vpn-berlin-[0-9a-f]{5}$", aws_cloudformation_stack.this["berlin"].name)) && local.connection_tags["berlin"]["Name"] == "shop-dev-vpn_1.2-berlin"
    error_message = "CloudFormation takes only letters, digits and - in the name of a stack."
  }
}

run "two_devices" {
  command = plan

  variables {
    connections = { berlin = { preshared_key_secret = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:vpn-AbCdEf" }, ip_address = "198.51.100.10", bgp_asn = 65010 }, berlin-2 = { preshared_key_secret = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:vpn-AbCdEf" }, ip_address = "198.51.100.10", bgp_asn = 65010 } }
  }

  assert {
    condition     = aws_customer_gateway.this["berlin"].device_name != aws_customer_gateway.this["berlin-2"].device_name
    error_message = "Two connections to one device need two device names."
  }
}

run "tunnel_options" {
  command = apply

  variables {
    connections = { berlin = { preshared_key_secret = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:vpn-AbCdEf" }, ip_address = "198.51.100.10", bgp_asn = 65010, tunnel_inside_cidr_blocks = ["169.254.10.0/30", "169.254.10.4/30"], office_cidr_block = "192.168.0.0/16", aws_cidr_block = "10.0.0.0/8", tunnel_options = { ike_versions = ["ikev1"], encryption_algorithms = ["AES128"], integrity_algorithms = ["SHA1"], dh_groups = [2], phase1_lifetime_seconds = 901, phase2_lifetime_seconds = 900, rekey_margin_seconds = 450, replay_window_size = 64, dpd_timeout_action = "none", dpd_timeout_seconds = 31, maintenance_control = true } } }
  }

  assert {
    condition     = length(jsondecode(aws_cloudformation_stack.this["berlin"].template_body).Resources.Connection.Properties.VpnTunnelOptionsSpecifications) == 2 && alltrue([for tunnel in jsondecode(aws_cloudformation_stack.this["berlin"].template_body).Resources.Connection.Properties.VpnTunnelOptionsSpecifications : jsonencode(tunnel.IKEVersions[*].Value) == jsonencode(["ikev1"]) && jsonencode(tunnel.Phase1EncryptionAlgorithms[*].Value) == jsonencode(["AES128"]) && jsonencode(tunnel.Phase1IntegrityAlgorithms[*].Value) == jsonencode(["SHA1"]) && jsonencode(tunnel.Phase1DHGroupNumbers[*].Value) == jsonencode([2]) && jsonencode(tunnel.Phase2EncryptionAlgorithms[*].Value) == jsonencode(["AES128"]) && jsonencode(tunnel.Phase2IntegrityAlgorithms[*].Value) == jsonencode(["SHA1"]) && jsonencode(tunnel.Phase2DHGroupNumbers[*].Value) == jsonencode([2])])
    error_message = "An old device must get its algorithms in both phases and tunnels."
  }

  assert {
    condition     = length(jsondecode(aws_cloudformation_stack.this["berlin"].template_body).Resources.Connection.Properties.VpnTunnelOptionsSpecifications) == 2 && alltrue([for tunnel in jsondecode(aws_cloudformation_stack.this["berlin"].template_body).Resources.Connection.Properties.VpnTunnelOptionsSpecifications : tunnel.Phase1LifetimeSeconds == 901 && tunnel.Phase2LifetimeSeconds == 900 && tunnel.RekeyMarginTimeSeconds == 450 && tunnel.ReplayWindowSize == 64 && tunnel.StartupAction == "add" && tunnel.DPDTimeoutAction == "none" && tunnel.DPDTimeoutSeconds == 31 && tunnel.EnableTunnelLifecycleControl == true])
    error_message = "Every other option must reach both tunnels."
  }

  assert {
    condition     = jsondecode(aws_cloudformation_stack.this["berlin"].template_body).Resources.Connection.Properties.VpnTunnelOptionsSpecifications[0].TunnelInsideCidr == "169.254.10.0/30" && jsondecode(aws_cloudformation_stack.this["berlin"].template_body).Resources.Connection.Properties.VpnTunnelOptionsSpecifications[1].TunnelInsideCidr == "169.254.10.4/30" && jsondecode(aws_cloudformation_stack.this["berlin"].template_body).Resources.Connection.Properties.LocalIpv4NetworkCidr == "192.168.0.0/16" && jsondecode(aws_cloudformation_stack.this["berlin"].template_body).Resources.Connection.Properties.RemoteIpv4NetworkCidr == "10.0.0.0/8"
    error_message = "The ranges must reach the connection."
  }
}

run "tunnel_options_upper_limits" {
  command = apply

  variables {
    connections = { berlin = { preshared_key_secret = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:vpn-AbCdEf" }, ip_address = "198.51.100.10", bgp_asn = 65010, tunnel_options = { phase1_lifetime_seconds = 28800, phase2_lifetime_seconds = 3600, rekey_margin_seconds = 1800, replay_window_size = 2048, startup_action = "start", dpd_timeout_action = "restart" } } }
  }

  assert {
    condition     = length(jsondecode(aws_cloudformation_stack.this["berlin"].template_body).Resources.Connection.Properties.VpnTunnelOptionsSpecifications) == 2 && alltrue([for tunnel in jsondecode(aws_cloudformation_stack.this["berlin"].template_body).Resources.Connection.Properties.VpnTunnelOptionsSpecifications : tunnel.Phase1LifetimeSeconds == 28800 && tunnel.Phase2LifetimeSeconds == 3600 && tunnel.RekeyMarginTimeSeconds == 1800 && tunnel.ReplayWindowSize == 2048 && tunnel.StartupAction == "start" && tunnel.DPDTimeoutAction == "restart" && tunnel.DPDTimeoutSeconds == 30 && tunnel.EnableTunnelLifecycleControl == false])
    error_message = "The highest values must be accepted."
  }
}

run "tunnel_options_lowest_margin" {
  command = apply

  variables {
    connections = { berlin = { preshared_key_secret = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:vpn-AbCdEf" }, ip_address = "198.51.100.10", bgp_asn = 65010, tunnel_options = { rekey_margin_seconds = 60 } } }
  }

  assert {
    condition     = length(jsondecode(aws_cloudformation_stack.this["berlin"].template_body).Resources.Connection.Properties.VpnTunnelOptionsSpecifications) == 2 && alltrue([for tunnel in jsondecode(aws_cloudformation_stack.this["berlin"].template_body).Resources.Connection.Properties.VpnTunnelOptionsSpecifications : tunnel.RekeyMarginTimeSeconds == 60])
    error_message = "60 seconds must be accepted."
  }
}

run "ipv6" {
  command = apply

  variables {
    connections = { berlin = { preshared_key_secret = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:vpn-AbCdEf" }, ip_address = "198.51.100.10", bgp_asn = 65010, ip_version = "ipv6", office_cidr_block = "2001:db8:10::/48", tunnel_inside_ipv6_cidr_blocks = ["fd12:3456:789a::/126", "fd12:3456:789a::4/126"] } }
  }

  assert {
    condition     = jsondecode(aws_cloudformation_stack.this["berlin"].template_body).Resources.Connection.Properties.TunnelInsideIpVersion == "ipv6" && jsondecode(aws_cloudformation_stack.this["berlin"].template_body).Resources.Connection.Properties.LocalIpv6NetworkCidr == "2001:db8:10::/48" && jsondecode(aws_cloudformation_stack.this["berlin"].template_body).Resources.Connection.Properties.RemoteIpv6NetworkCidr == "::/0" && jsondecode(aws_cloudformation_stack.this["berlin"].template_body).Resources.Connection.Properties.VpnTunnelOptionsSpecifications[0].TunnelInsideIpv6Cidr == "fd12:3456:789a::/126" && jsondecode(aws_cloudformation_stack.this["berlin"].template_body).Resources.Connection.Properties.VpnTunnelOptionsSpecifications[1].TunnelInsideIpv6Cidr == "fd12:3456:789a::4/126" && length(setintersection(keys(jsondecode(aws_cloudformation_stack.this["berlin"].template_body).Resources.Connection.Properties), ["LocalIpv4NetworkCidr", "RemoteIpv4NetworkCidr"])) == 0
    error_message = "IPv6 must reach the connection."
  }
}

run "large" {
  command = apply

  variables {
    connections = { berlin = { preshared_key_secret = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:vpn-AbCdEf" }, ip_address = "198.51.100.10", bgp_asn = 65010, bandwidth = "large" } }
  }

  assert {
    condition     = jsondecode(aws_cloudformation_stack.this["berlin"].template_body).Resources.Connection.Properties.TunnelBandwidth == "large"
    error_message = "The large bandwidth must reach the connection."
  }
}

run "acceleration" {
  command = apply

  variables {
    connections = { berlin = { preshared_key_secret = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:vpn-AbCdEf" }, ip_address = "198.51.100.10", bgp_asn = 65010, acceleration = true } }
  }

  assert {
    condition     = jsondecode(aws_cloudformation_stack.this["berlin"].template_body).Resources.Connection.Properties.EnableAcceleration == true && length(setintersection(keys(jsondecode(aws_cloudformation_stack.this["berlin"].template_body).Resources.Connection.Properties), ["TunnelBandwidth"])) == 0
    error_message = "Acceleration must be on, without a bandwidth, which AWS does not take with it."
  }
}

run "direct_connect" {
  command = apply

  variables {
    connections = { berlin = { preshared_key_secret = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:vpn-AbCdEf" }, ip_address = "10.250.0.10", bgp_asn = 65010, direct_connect = { attachment_id = "tgw-attach-0123456789abcdef0" } } }
  }

  assert {
    condition     = jsondecode(aws_cloudformation_stack.this["berlin"].template_body).Resources.Connection.Properties.OutsideIpAddressType == "PrivateIpv4" && jsondecode(aws_cloudformation_stack.this["berlin"].template_body).Resources.Connection.Properties.TransportTransitGatewayAttachmentId == "tgw-attach-0123456789abcdef0" && terraform_data.replace_connection["berlin"].input.direct_connect == "tgw-attach-0123456789abcdef0"
    error_message = "The private VPN must use the Direct Connect attachment."
  }
}

run "direct_connect_shared_address_range" {
  command = apply

  variables {
    connections = { berlin = { preshared_key_secret = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:vpn-AbCdEf" }, ip_address = "100.64.0.10", bgp_asn = 65010, direct_connect = { attachment_id = "tgw-attach-0123456789abcdef0" } } }
  }

  assert {
    condition     = jsondecode(aws_cloudformation_stack.this["berlin"].template_body).Resources.Connection.Properties.OutsideIpAddressType == "PrivateIpv4"
    error_message = "RFC 6598 addresses must be accepted."
  }
}

run "static_on_transit_gateway" {
  command = apply

  variables {
    connections = { berlin = { preshared_key_secret = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:vpn-AbCdEf" }, ip_address = "198.51.100.10", routing = "static" } }
  }

  assert {
    condition     = jsondecode(aws_cloudformation_stack.this["berlin"].template_body).Resources.Connection.Properties.StaticRoutesOnly == true && aws_customer_gateway.this["berlin"].bgp_asn == "65000" && length(aws_vpn_connection_route.this) == 0
    error_message = "The routes of a static connection belong to the hub."
  }
}

run "virtual_private_gateway" {
  command = apply

  variables {
    target      = { type = "virtual_private_gateway", vpc_id = "vpc-0123456789abcdef0" }
    routes      = { route_table_ids = { app = "rtb-0123456789abcdef0" } }
    connections = { berlin = { preshared_key_secret = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:vpn-AbCdEf" }, ip_address = "198.51.100.10", bgp_asn = 65010 }, madrid = { preshared_key_secret = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:vpn-AbCdEf" }, ip_address = "198.51.100.60", routing = "static", static_routes = ["192.168.60.0/24", "192.168.61.0/24"] } }
  }

  assert {
    condition     = length(aws_vpn_gateway.this) == 1 && aws_vpn_gateway.this[0].amazon_side_asn == "64512" && aws_vpn_gateway_attachment.this[0].vpc_id == "vpc-0123456789abcdef0"
    error_message = "Two offices must share one gateway on the VPC."
  }

  assert {
    condition     = alltrue([for properties in [for stack in aws_cloudformation_stack.this : jsondecode(stack.template_body).Resources.Connection.Properties] : properties.VpnGatewayId == "vgw-0123456789abcdef0" && length(setintersection(keys(properties), ["TransitGatewayId", "TunnelBandwidth"])) == 0])
    error_message = "Both connections must end on the gateway."
  }

  assert {
    condition     = join(",", keys(aws_vpn_connection_route.this)) == "madrid/192.168.60.0/24,madrid/192.168.61.0/24" && aws_vpn_connection_route.this["madrid/192.168.60.0/24"].vpn_connection_id == "vpn-0123456789abcdef0" && jsondecode(aws_cloudformation_stack.this["madrid"].template_body).Resources.Connection.Properties.StaticRoutesOnly && !jsondecode(aws_cloudformation_stack.this["berlin"].template_body).Resources.Connection.Properties.StaticRoutesOnly
    error_message = "Only the static connection may have static routes."
  }

  assert {
    condition     = aws_vpn_gateway_route_propagation.this["app"].route_table_id == "rtb-0123456789abcdef0" && length(aws_route.this) == 0
    error_message = "The route table must learn the routes."
  }

  assert {
    condition     = output.vpn_gateway_id == "vgw-0123456789abcdef0" && length(output.attachment_ids) == 0 && length(aws_ec2_tag.attachment_name) == 0
    error_message = "There is no attachment to a transit gateway."
  }
}

run "virtual_private_gateway_fixed_routes" {
  command = apply

  variables {
    target = { type = "virtual_private_gateway", vpc_id = "vpc-0123456789abcdef0", amazon_side_asn = 4200000000 }
    routes = { route_table_ids = { app = "rtb-0123456789abcdef0" }, destination_cidr_blocks = ["192.168.0.0/16"] }
  }

  assert {
    condition     = aws_route.this["app/192.168.0.0/16"].route_table_id == "rtb-0123456789abcdef0" && aws_route.this["app/192.168.0.0/16"].destination_cidr_block == "192.168.0.0/16" && aws_route.this["app/192.168.0.0/16"].gateway_id == "vgw-0123456789abcdef0" && length(aws_vpn_gateway_route_propagation.this) == 0
    error_message = "Fixed routes must replace the learned ones."
  }

  assert {
    condition     = aws_vpn_gateway.this[0].amazon_side_asn == "4200000000"
    error_message = "The BGP number must reach the gateway."
  }
}

run "concentrator" {
  command = apply

  variables {
    target      = { type = "vpn_concentrator", transit_gateway_id = "tgw-0123456789abcdef0" }
    connections = { paris = { preshared_key_secret = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:vpn-AbCdEf" }, ip_address = "203.0.113.51", bgp_asn = 65051 }, rome = { preshared_key_secret = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:vpn-AbCdEf" }, ip_address = "203.0.113.52", bgp_asn = 65052 } }
  }

  assert {
    condition     = aws_vpn_concentrator.this[0].transit_gateway_id == "tgw-0123456789abcdef0" && alltrue([for properties in [for stack in aws_cloudformation_stack.this : jsondecode(stack.template_body).Resources.Connection.Properties] : properties.VpnConcentratorId == "vcn-0123456789abcdef0" && length(setintersection(keys(properties), ["TransitGatewayId", "TunnelBandwidth"])) == 0])
    error_message = "Both offices must end on the concentrator."
  }

  assert {
    condition     = output.concentrator_attachment_id == "tgw-attach-0123456789abcdef1" && length(output.attachment_ids) == 0 && aws_ec2_tag.attachment_name["concentrator"].value == "shop-dev-vpn"
    error_message = "All offices share one attachment."
  }
}

run "cloud_wan" {
  command = apply

  variables {
    target      = { type = "cloud_wan", core_network_id = "core-network-0123456789abcdef0" }
    connections = { berlin = { preshared_key_secret = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:vpn-AbCdEf" }, ip_address = "198.51.100.10", bgp_asn = 65010, tags = { segment = "offices" } } }
  }

  assert {
    condition     = aws_networkmanager_site_to_site_vpn_attachment.this["berlin"].core_network_id == "core-network-0123456789abcdef0" && endswith(aws_networkmanager_site_to_site_vpn_attachment.this["berlin"].vpn_connection_arn, "vpn-0123456789abcdef0") && aws_networkmanager_site_to_site_vpn_attachment.this["berlin"].tags["segment"] == "offices"
    error_message = "The connection must be attached to the core network with its tags."
  }

  assert {
    condition     = length(setintersection(keys(jsondecode(aws_cloudformation_stack.this["berlin"].template_body).Resources.Connection.Properties), ["TransitGatewayId", "VpnGatewayId", "VpnConcentratorId"])) == 0 && jsondecode(aws_cloudformation_stack.this["berlin"].template_body).Resources.Connection.Properties.TunnelBandwidth == "standard" && terraform_data.replace_connection["berlin"].input.cloud_wan && output.attachment_ids["berlin"] == "attachment-0123456789abcdef0"
    error_message = "The connection must have no other target."
  }
}

run "logs_customer_key" {
  command = apply

  variables {
    tunnel_logs = { create = true }
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/1a2b3c4d-1a2b-4c3d-8e4f-1a2b3c4d5e6f"
  }

  assert {
    condition     = join(",", keys(module.log_group)) == "bgp,tunnel" && module.log_group["tunnel"].name == "/aws/vendedlogs/vpn/shop-dev-vpn/tunnel" && module.log_group["bgp"].name == "/aws/vendedlogs/vpn/shop-dev-vpn/bgp" && module.log_group["tunnel"].kms_key_arn == "arn:aws:kms:eu-west-1:111122223333:key/1a2b3c4d-1a2b-4c3d-8e4f-1a2b3c4d5e6f"
    error_message = "Both log groups must exist with the key."
  }

  assert {
    condition     = length(jsondecode(aws_cloudformation_stack.this["berlin"].template_body).Resources.Connection.Properties.VpnTunnelOptionsSpecifications) == 2 && alltrue([for tunnel in jsondecode(aws_cloudformation_stack.this["berlin"].template_body).Resources.Connection.Properties.VpnTunnelOptionsSpecifications : tunnel.LogOptions.CloudwatchLogOptions.LogEnabled && tunnel.LogOptions.CloudwatchLogOptions.BgpLogEnabled && tunnel.LogOptions.CloudwatchLogOptions.LogOutputFormat == "json" && tunnel.LogOptions.CloudwatchLogOptions.BgpLogOutputFormat == "json" && endswith(tunnel.LogOptions.CloudwatchLogOptions.LogGroupArn, "log-group:mocked") && endswith(tunnel.LogOptions.CloudwatchLogOptions.BgpLogGroupArn, "log-group:mocked")])
    error_message = "Both tunnels must log to them."
  }
}

run "logs_static_only" {
  command = apply

  variables {
    tunnel_logs = { create = true, retention_in_days = 0 }
    encryption  = "aws_key"
    connections = { berlin = { preshared_key_secret = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:vpn-AbCdEf" }, ip_address = "198.51.100.10", routing = "static" } }
  }

  assert {
    condition     = join(",", keys(module.log_group)) == "tunnel" && module.log_group["tunnel"].kms_key_arn == null && length(jsondecode(aws_cloudformation_stack.this["berlin"].template_body).Resources.Connection.Properties.VpnTunnelOptionsSpecifications) == 2 && alltrue([for tunnel in jsondecode(aws_cloudformation_stack.this["berlin"].template_body).Resources.Connection.Properties.VpnTunnelOptionsSpecifications : tunnel.LogOptions.CloudwatchLogOptions.LogEnabled && !tunnel.LogOptions.CloudwatchLogOptions.BgpLogEnabled && !can(tunnel.LogOptions.CloudwatchLogOptions.BgpLogGroupArn)])
    error_message = "Without BGP there are no BGP logs."
  }
}

run "alarms" {
  command = apply

  variables {
    alarms = { create = true, sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:t" }
  }

  assert {
    condition     = module.alarms.alarm_names["berlin_tunnel_down"] == "shop-dev-vpn-vpn-berlin_tunnel_down"
    error_message = "The name of an alarm must have the service in it."
  }

  assert {
    condition     = join(",", keys(output.alarm_arns)) == "berlin_both_tunnels_down,berlin_tunnel_down"
    error_message = "Only the alarms with a default may exist."
  }

  assert {
    condition     = local.alarms["berlin_tunnel_down"].statistic == "Minimum" && local.alarms["berlin_tunnel_down"].threshold == 0.5 && local.alarms["berlin_tunnel_down"].evaluation_periods == 3 && local.alarms["berlin_both_tunnels_down"].statistic == "Maximum" && local.alarms["berlin_both_tunnels_down"].threshold == 0 && local.alarms["berlin_both_tunnels_down"].evaluation_periods == 1
    error_message = "The thresholds must be those of the AWS guide."
  }

  assert {
    condition     = alltrue([for alarm in local.alarms : alarm.namespace == "AWS/VPN" && alarm.metric_name == "TunnelState" && alarm.dimensions.VpnId == "vpn-0123456789abcdef0" && alarm.comparison_operator == "LessThanOrEqualToThreshold" && alarm.treat_missing_data == "breaching"])
    error_message = "The alarms must watch only this connection."
  }
}

run "alarms_thresholds" {
  command = apply

  variables {
    target = { type = "vpn_concentrator", transit_gateway_id = "tgw-0123456789abcdef0" }
    alarms = { create = true, disabled = ["berlin_tunnel_down", "berlin_bytes_out"], thresholds = { berlin_bytes_in = 1000, berlin_bytes_out = 1000, berlin_bandwidth = 80000000 } }
  }

  assert {
    condition     = join(",", keys(output.alarm_arns)) == "berlin_bandwidth,berlin_both_tunnels_down,berlin_bytes_in"
    error_message = "disabled must win over thresholds."
  }

  assert {
    condition     = local.alarms["berlin_bytes_in"].metric_name == "TunnelDataIn" && local.alarms["berlin_bytes_in"].threshold == 1000 && local.alarms["berlin_bytes_in"].statistic == "Sum" && local.alarms["berlin_bandwidth"].metric_name == "ConcentratorBandwidthUsage" && local.alarms["berlin_bandwidth"].threshold == 80000000 && local.alarms["berlin_bandwidth"].statistic == "Average"
    error_message = "The thresholds of the caller must be used."
  }
}

run "alarms_bytes_out" {
  command = apply

  variables {
    alarms = { create = true, thresholds = { berlin_bytes_out = 5 } }
  }

  assert {
    condition     = local.alarms["berlin_bytes_out"].metric_name == "TunnelDataOut" && local.alarms["berlin_bytes_out"].threshold == 5
    error_message = "The alarm for sent traffic must exist."
  }
}

run "alarms_not_created" {
  command = plan

  variables {
    alarms = { create = false, thresholds = { berlin_bytes_in = 1 } }
  }

  assert {
    condition     = length(output.alarm_arns) == 0
    error_message = "A threshold alone creates no alarm."
  }
}

run "alerts" {
  command = apply

  variables {
    alerts = { all = { sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:t" }, updates = { sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:t", events = ["update_available"], enabled = false } }
  }

  assert {
    condition     = jsondecode(aws_cloudwatch_event_rule.alert["all"].event_pattern) == jsondecode(jsonencode({ source = ["aws.health"], "detail-type" = ["AWS Health Event"], resources = [{ suffix = "vpn-0123456789abcdef0" }], detail = { service = ["VPN"], eventTypeCode = ["AWS_VPN_REDUNDANCY_LOSS", "AWS_VPN_TUNNEL_UPDATE_AVAILABLE"] } }))
    error_message = "The rule must name only the connections of this call."
  }

  assert {
    condition     = jsondecode(aws_cloudwatch_event_rule.alert["updates"].event_pattern).detail.eventTypeCode[0] == "AWS_VPN_TUNNEL_UPDATE_AVAILABLE" && length(jsondecode(aws_cloudwatch_event_rule.alert["updates"].event_pattern).detail.eventTypeCode) == 1
    error_message = "events must choose the event."
  }

  assert {
    condition     = aws_cloudwatch_event_rule.alert["all"].state == "ENABLED" && aws_cloudwatch_event_rule.alert["updates"].state == "DISABLED" && aws_cloudwatch_event_rule.alert["all"].name == "shop-dev-vpn-vpn-all" && aws_cloudwatch_event_rule.alert["all"].tags["Name"] == "shop-dev-vpn-vpn-all" && aws_cloudwatch_event_rule.alert["all"].event_bus_name == "default" && aws_cloudwatch_event_target.alert["all"].arn == "arn:aws:sns:eu-west-1:111122223333:t"
    error_message = "The rule must send to the topic."
  }
}

run "features_on" {
  state_key = "toggle"
  command   = apply

  variables {
    target      = { type = "virtual_private_gateway", vpc_id = "vpc-0123456789abcdef0" }
    routes      = { route_table_ids = { app = "rtb-0123456789abcdef0" } }
    tunnel_logs = { create = true }
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/1a2b3c4d-1a2b-4c3d-8e4f-1a2b3c4d5e6f"
    alarms      = { create = true }
    alerts      = { all = { sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:t" } }
  }

  assert {
    condition     = length(module.log_group) == 2 && length(output.alarm_arns) == 2 && length(aws_cloudwatch_event_rule.alert) == 1 && length(aws_vpn_gateway_route_propagation.this) == 1
    error_message = "Every optional part must exist."
  }
}

run "features_off" {
  state_key = "toggle"
  command   = apply

  variables {
    target = { type = "virtual_private_gateway", vpc_id = "vpc-0123456789abcdef0" }
  }

  assert {
    condition     = length(module.log_group) + length(output.alarm_arns) + length(aws_cloudwatch_event_rule.alert) + length(aws_cloudwatch_event_target.alert) + length(aws_vpn_gateway_route_propagation.this) == 0 && length(aws_cloudformation_stack.this) == 1 && !jsondecode(aws_cloudformation_stack.this["berlin"].template_body).Resources.Connection.Properties.VpnTunnelOptionsSpecifications[0].LogOptions.CloudwatchLogOptions.LogEnabled
    error_message = "Every optional part must go, and the connection must stay."
  }
}

run "target_type_unknown" {
  command = plan

  variables {
    target = { type = "x" }
  }

  expect_failures = [var.target]
}

run "target_vpc_missing" {
  command = plan

  variables {
    target = { type = "virtual_private_gateway" }
  }

  expect_failures = [var.target]
}

run "target_transit_gateway_missing" {
  command = plan

  variables {
    target = { type = "transit_gateway" }
  }

  expect_failures = [var.target]
}

run "target_core_network_missing" {
  command = plan

  variables {
    target = { type = "cloud_wan" }
  }

  expect_failures = [var.target]
}

run "target_vpc_with_transit_gateway" {
  command = plan

  variables {
    target = { type = "transit_gateway", transit_gateway_id = "tgw-0123456789abcdef0", vpc_id = "vpc-0123456789abcdef0" }
  }

  expect_failures = [var.target]
}

run "target_vpc_malformed" {
  command = plan

  variables {
    target = { type = "virtual_private_gateway", vpc_id = "x" }
  }

  expect_failures = [var.target]
}

run "target_transit_gateway_malformed" {
  command = plan

  variables {
    target = { type = "transit_gateway", transit_gateway_id = "x" }
  }

  expect_failures = [var.target]
}

run "target_core_network_malformed" {
  command = plan

  variables {
    target = { type = "cloud_wan", core_network_id = "x" }
  }

  expect_failures = [var.target]
}

run "target_asn_with_transit_gateway" {
  command = plan

  variables {
    target = { type = "transit_gateway", transit_gateway_id = "tgw-0123456789abcdef0", amazon_side_asn = 64512 }
  }

  expect_failures = [var.target]
}

run "target_asn_out_of_range" {
  command = plan

  variables {
    target = { type = "virtual_private_gateway", vpc_id = "vpc-0123456789abcdef0", amazon_side_asn = 65535 }
  }

  expect_failures = [var.target]
}

run "connection_key_uppercase" {
  command = plan

  variables {
    connections = { Berlin = { preshared_key_secret = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:vpn-AbCdEf" }, ip_address = "198.51.100.10", bgp_asn = 1 } }
  }

  expect_failures = [var.connections]
}

run "connection_key_too_long" {
  command = plan

  variables {
    connections = { aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa = { preshared_key_secret = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:vpn-AbCdEf" }, ip_address = "198.51.100.10", bgp_asn = 1 } }
  }

  expect_failures = [var.connections]
}

run "connection_null" {
  command = plan

  variables {
    connections = { a = null }
  }

  expect_failures = [var.connections]
}

run "ip_address_malformed" {
  command = plan

  variables {
    connections = { berlin = { preshared_key_secret = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:vpn-AbCdEf" }, ip_address = "198.51.100", bgp_asn = 65010 } }
  }

  expect_failures = [var.connections]
}

run "ip_address_missing" {
  command = plan

  variables {
    connections = { a = { preshared_key_secret = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:vpn-AbCdEf" }, bgp_asn = 1 } }
  }

  expect_failures = [var.connections]
}

run "certificate_large_without_address" {
  command = plan

  variables {
    connections = { a = { bgp_asn = 1, certificate_arn = "arn:aws:acm:eu-west-1:111122223333:certificate/x", bandwidth = "large" } }
  }

  expect_failures = [var.connections]
}

run "certificate_start_without_address" {
  command = plan

  variables {
    connections = { a = { bgp_asn = 1, certificate_arn = "arn:aws:acm:eu-west-1:111122223333:certificate/x", tunnel_options = { startup_action = "start" } } }
  }

  expect_failures = [var.connections]
}

run "ip_address_private" {
  command = plan

  variables {
    connections = { berlin = { preshared_key_secret = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:vpn-AbCdEf" }, ip_address = "10.0.0.1", bgp_asn = 65010 } }
  }

  expect_failures = [var.connections]
}

run "ip_address_private_172" {
  command = plan

  variables {
    connections = { berlin = { preshared_key_secret = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:vpn-AbCdEf" }, ip_address = "172.31.0.1", bgp_asn = 65010 } }
  }

  expect_failures = [var.connections]
}

run "direct_connect_public_address" {
  command = plan

  variables {
    connections = { berlin = { preshared_key_secret = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:vpn-AbCdEf" }, ip_address = "198.51.100.10", bgp_asn = 65010, direct_connect = { attachment_id = "tgw-attach-0123456789abcdef0" } } }
  }

  expect_failures = [var.connections]
}

run "bgp_asn_missing" {
  command = plan

  variables {
    connections = { a = { preshared_key_secret = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:vpn-AbCdEf" }, ip_address = "198.51.100.10" } }
  }

  expect_failures = [var.connections]
}

run "bgp_asn_reserved" {
  command = plan

  variables {
    connections = { berlin = { preshared_key_secret = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:vpn-AbCdEf" }, ip_address = "198.51.100.10", bgp_asn = 7224 } }
  }

  expect_failures = [var.connections]
}

run "bgp_asn_zero" {
  command = plan

  variables {
    connections = { berlin = { preshared_key_secret = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:vpn-AbCdEf" }, ip_address = "198.51.100.10", bgp_asn = 0 } }
  }

  expect_failures = [var.connections]
}

run "bgp_asn_too_large" {
  command = plan

  variables {
    connections = { berlin = { preshared_key_secret = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:vpn-AbCdEf" }, ip_address = "198.51.100.10", bgp_asn = 4294967296 } }
  }

  expect_failures = [var.connections]
}

run "bgp_asn_fraction" {
  command = plan

  variables {
    connections = { berlin = { preshared_key_secret = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:vpn-AbCdEf" }, ip_address = "198.51.100.10", bgp_asn = 1.5 } }
  }

  expect_failures = [var.connections]
}

run "certificate_malformed" {
  command = plan

  variables {
    connections = { berlin = { ip_address = "198.51.100.10", bgp_asn = 65010, certificate_arn = "x" } }
  }

  expect_failures = [var.connections]
}

run "preshared_key_secret_missing" {
  command = plan

  variables {
    connections = { berlin = { ip_address = "198.51.100.10", bgp_asn = 65010 } }
  }

  expect_failures = [var.connections]
}

run "preshared_key_secret_with_certificate" {
  command = plan

  variables {
    connections = { berlin = { ip_address = "198.51.100.10", bgp_asn = 65010, certificate_arn = "arn:aws:acm:eu-west-1:111122223333:certificate/x", preshared_key_secret = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:vpn-AbCdEf" } } }
  }

  expect_failures = [var.connections]
}

run "preshared_key_secret_name" {
  command = plan

  variables {
    connections = { berlin = { ip_address = "198.51.100.10", bgp_asn = 65010, preshared_key_secret = { arn = "vpn" } } }
  }

  expect_failures = [var.connections]
}

run "preshared_key_secret_of_aws" {
  command = plan

  variables {
    connections = { berlin = { ip_address = "198.51.100.10", bgp_asn = 65010, preshared_key_secret = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:s2svpn!vpn-0123456789abcdef0-AbCdEf" } } }
  }

  expect_failures = [var.connections]
}

run "preshared_key_version_label" {
  command = plan

  variables {
    connections = { berlin = { ip_address = "198.51.100.10", bgp_asn = 65010, preshared_key_secret = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:vpn-AbCdEf", version_id = "AWSCURRENT" } } }
  }

  expect_failures = [var.connections]
}

run "preshared_key_json_key_with_colon" {
  command = plan

  variables {
    connections = { berlin = { ip_address = "198.51.100.10", bgp_asn = 65010, preshared_key_secret = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:vpn-AbCdEf", tunnel1_key = "a:b" } } }
  }

  expect_failures = [var.connections]
}

run "preshared_key_json_key_empty" {
  command = plan

  variables {
    connections = { berlin = { ip_address = "198.51.100.10", bgp_asn = 65010, preshared_key_secret = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:vpn-AbCdEf", tunnel2_key = "" } } }
  }

  expect_failures = [var.connections]
}

run "connection_tag_empty" {
  command = plan

  variables {
    connections = { berlin = { ip_address = "198.51.100.10", bgp_asn = 65010, tags = { Office = "" }, preshared_key_secret = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:vpn-AbCdEf" } } }
  }

  expect_failures = [var.connections]
}

run "tag_empty" {
  command = plan

  variables {
    tags = { Team = "" }
  }

  expect_failures = [var.tags]
}

run "routing_unknown" {
  command = plan

  variables {
    connections = { berlin = { preshared_key_secret = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:vpn-AbCdEf" }, ip_address = "198.51.100.10", bgp_asn = 65010, routing = "ospf" } }
  }

  expect_failures = [var.connections]
}

run "static_routes_on_transit_gateway" {
  command = plan

  variables {
    connections = { berlin = { preshared_key_secret = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:vpn-AbCdEf" }, ip_address = "198.51.100.10", bgp_asn = 65010, routing = "static", static_routes = ["192.168.0.0/16"] } }
  }

  expect_failures = [var.connections]
}

run "static_routes_with_bgp" {
  command = plan

  variables {
    connections = { berlin = { preshared_key_secret = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:vpn-AbCdEf" }, ip_address = "198.51.100.10", bgp_asn = 65010, static_routes = ["192.168.0.0/16"] } }
  }

  expect_failures = [var.connections]
}

run "ip_version_unknown" {
  command = plan

  variables {
    connections = { berlin = { preshared_key_secret = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:vpn-AbCdEf" }, ip_address = "198.51.100.10", bgp_asn = 65010, ip_version = "6" } }
  }

  expect_failures = [var.connections]
}

run "cidr_block_other_ip_version" {
  command = plan

  variables {
    connections = { berlin = { preshared_key_secret = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:vpn-AbCdEf" }, ip_address = "198.51.100.10", bgp_asn = 65010, office_cidr_block = "2001:db8::/32" } }
  }

  expect_failures = [var.connections]
}

run "cidr_block_not_network" {
  command = plan

  variables {
    connections = { berlin = { preshared_key_secret = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:vpn-AbCdEf" }, ip_address = "198.51.100.10", bgp_asn = 65010, aws_cidr_block = "10.0.0.1/8" } }
  }

  expect_failures = [var.connections]
}

run "bandwidth_unknown" {
  command = plan

  variables {
    connections = { berlin = { preshared_key_secret = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:vpn-AbCdEf" }, ip_address = "198.51.100.10", bgp_asn = 65010, bandwidth = "huge" } }
  }

  expect_failures = [var.connections]
}

run "large_with_acceleration" {
  command = plan

  variables {
    connections = { berlin = { preshared_key_secret = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:vpn-AbCdEf" }, ip_address = "198.51.100.10", bgp_asn = 65010, bandwidth = "large", acceleration = true } }
  }

  expect_failures = [var.connections]
}

run "acceleration_with_start" {
  command = plan

  variables {
    connections = { berlin = { preshared_key_secret = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:vpn-AbCdEf" }, ip_address = "198.51.100.10", bgp_asn = 65010, acceleration = true, tunnel_options = { startup_action = "start" } } }
  }

  expect_failures = [var.connections]
}

run "acceleration_with_restart" {
  command = plan

  variables {
    connections = { berlin = { preshared_key_secret = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:vpn-AbCdEf" }, ip_address = "198.51.100.10", bgp_asn = 65010, acceleration = true, tunnel_options = { dpd_timeout_action = "restart" } } }
  }

  expect_failures = [var.connections]
}

run "acceleration_with_direct_connect" {
  command = plan

  variables {
    connections = { berlin = { preshared_key_secret = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:vpn-AbCdEf" }, ip_address = "10.0.0.1", bgp_asn = 65010, acceleration = true, direct_connect = { attachment_id = "tgw-attach-0123456789abcdef0" } } }
  }

  expect_failures = [var.connections]
}

run "direct_connect_malformed" {
  command = plan

  variables {
    connections = { berlin = { preshared_key_secret = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:vpn-AbCdEf" }, ip_address = "10.0.0.1", bgp_asn = 65010, direct_connect = { attachment_id = "x" } } }
  }

  expect_failures = [var.connections]
}

run "inside_cidr_only_one" {
  command = plan

  variables {
    connections = { berlin = { preshared_key_secret = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:vpn-AbCdEf" }, ip_address = "198.51.100.10", bgp_asn = 65010, tunnel_inside_cidr_blocks = ["169.254.10.0/30"] } }
  }

  expect_failures = [var.connections]
}

run "inside_cidr_reserved" {
  command = plan

  variables {
    connections = { berlin = { preshared_key_secret = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:vpn-AbCdEf" }, ip_address = "198.51.100.10", bgp_asn = 65010, tunnel_inside_cidr_blocks = ["169.254.0.0/30", "169.254.10.0/30"] } }
  }

  expect_failures = [var.connections]
}

run "inside_cidr_wrong_size" {
  command = plan

  variables {
    connections = { berlin = { preshared_key_secret = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:vpn-AbCdEf" }, ip_address = "198.51.100.10", bgp_asn = 65010, tunnel_inside_cidr_blocks = ["169.254.10.0/29", "169.254.11.0/30"] } }
  }

  expect_failures = [var.connections]
}

run "inside_cidr_twice" {
  command = plan

  variables {
    connections = { berlin = { preshared_key_secret = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:vpn-AbCdEf" }, ip_address = "198.51.100.10", bgp_asn = 65010, tunnel_inside_cidr_blocks = ["169.254.10.0/30", "169.254.10.0/30"] } }
  }

  expect_failures = [var.connections]
}

run "inside_ipv6_cidr_with_ipv4" {
  command = plan

  variables {
    connections = { berlin = { preshared_key_secret = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:vpn-AbCdEf" }, ip_address = "198.51.100.10", bgp_asn = 65010, tunnel_inside_ipv6_cidr_blocks = ["fd12::/126", "fd12::4/126"] } }
  }

  expect_failures = [var.connections]
}

run "inside_ipv6_cidr_twice" {
  command = plan

  variables {
    connections = { berlin = { preshared_key_secret = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:vpn-AbCdEf" }, ip_address = "198.51.100.10", bgp_asn = 65010, ip_version = "ipv6", tunnel_inside_ipv6_cidr_blocks = ["fd12::/126", "fd12::/126"] } }
  }

  expect_failures = [var.connections]
}

run "ike_version_unknown" {
  command = plan

  variables {
    connections = { berlin = { preshared_key_secret = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:vpn-AbCdEf" }, ip_address = "198.51.100.10", bgp_asn = 65010, tunnel_options = { ike_versions = ["ikev3"] } } }
  }

  expect_failures = [var.connections]
}

run "ike_versions_empty" {
  command = plan

  variables {
    connections = { berlin = { preshared_key_secret = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:vpn-AbCdEf" }, ip_address = "198.51.100.10", bgp_asn = 65010, tunnel_options = { ike_versions = [] } } }
  }

  expect_failures = [var.connections]
}

run "encryption_algorithm_unknown" {
  command = plan

  variables {
    connections = { berlin = { preshared_key_secret = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:vpn-AbCdEf" }, ip_address = "198.51.100.10", bgp_asn = 65010, tunnel_options = { encryption_algorithms = ["3DES"] } } }
  }

  expect_failures = [var.connections]
}

run "integrity_unknown" {
  command = plan

  variables {
    connections = { berlin = { preshared_key_secret = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:vpn-AbCdEf" }, ip_address = "198.51.100.10", bgp_asn = 65010, tunnel_options = { integrity_algorithms = ["MD5"] } } }
  }

  expect_failures = [var.connections]
}

run "dh_group_5" {
  command = plan

  variables {
    connections = { berlin = { preshared_key_secret = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:vpn-AbCdEf" }, ip_address = "198.51.100.10", bgp_asn = 65010, tunnel_options = { dh_groups = [5] } } }
  }

  expect_failures = [var.connections]
}

run "phase1_lifetime_too_long" {
  command = plan

  variables {
    connections = { berlin = { preshared_key_secret = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:vpn-AbCdEf" }, ip_address = "198.51.100.10", bgp_asn = 65010, tunnel_options = { phase1_lifetime_seconds = 28801 } } }
  }

  expect_failures = [var.connections]
}

run "phase2_lifetime_too_short" {
  command = plan

  variables {
    connections = { berlin = { preshared_key_secret = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:vpn-AbCdEf" }, ip_address = "198.51.100.10", bgp_asn = 65010, tunnel_options = { phase2_lifetime_seconds = 899 } } }
  }

  expect_failures = [var.connections]
}

run "phase2_lifetime_not_less" {
  command = plan

  variables {
    connections = { berlin = { preshared_key_secret = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:vpn-AbCdEf" }, ip_address = "198.51.100.10", bgp_asn = 65010, tunnel_options = { phase1_lifetime_seconds = 900, phase2_lifetime_seconds = 900 } } }
  }

  expect_failures = [var.connections]
}

run "rekey_margin_too_long" {
  command = plan

  variables {
    connections = { berlin = { preshared_key_secret = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:vpn-AbCdEf" }, ip_address = "198.51.100.10", bgp_asn = 65010, tunnel_options = { rekey_margin_seconds = 1801 } } }
  }

  expect_failures = [var.connections]
}

run "rekey_margin_too_short" {
  command = plan

  variables {
    connections = { berlin = { preshared_key_secret = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:vpn-AbCdEf" }, ip_address = "198.51.100.10", bgp_asn = 65010, tunnel_options = { rekey_margin_seconds = 59 } } }
  }

  expect_failures = [var.connections]
}

run "replay_window_too_large" {
  command = plan

  variables {
    connections = { berlin = { preshared_key_secret = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:vpn-AbCdEf" }, ip_address = "198.51.100.10", bgp_asn = 65010, tunnel_options = { replay_window_size = 2049 } } }
  }

  expect_failures = [var.connections]
}

run "dpd_timeout_too_short" {
  command = plan

  variables {
    connections = { berlin = { preshared_key_secret = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:vpn-AbCdEf" }, ip_address = "198.51.100.10", bgp_asn = 65010, tunnel_options = { dpd_timeout_seconds = 29 } } }
  }

  expect_failures = [var.connections]
}

run "startup_action_unknown" {
  command = plan

  variables {
    connections = { berlin = { preshared_key_secret = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:vpn-AbCdEf" }, ip_address = "198.51.100.10", bgp_asn = 65010, tunnel_options = { startup_action = "go" } } }
  }

  expect_failures = [var.connections]
}

run "dpd_action_unknown" {
  command = plan

  variables {
    connections = { berlin = { preshared_key_secret = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:vpn-AbCdEf" }, ip_address = "198.51.100.10", bgp_asn = 65010, tunnel_options = { dpd_timeout_action = "x" } } }
  }

  expect_failures = [var.connections]
}

run "start_with_ikev1" {
  command = plan

  variables {
    connections = { berlin = { preshared_key_secret = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:vpn-AbCdEf" }, ip_address = "198.51.100.10", bgp_asn = 65010, tunnel_options = { startup_action = "start", ike_versions = ["ikev1", "ikev2"] } } }
  }

  expect_failures = [var.connections]
}

run "connection_tags_reserved" {
  command = plan

  variables {
    connections = { berlin = { preshared_key_secret = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:vpn-AbCdEf" }, ip_address = "198.51.100.10", bgp_asn = 65010, tags = { "aws:x" = "1" } } }
  }

  expect_failures = [var.connections]
}

run "connection_tags_too_many" {
  command = plan

  variables {
    connections = { berlin = { preshared_key_secret = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:vpn-AbCdEf" }, ip_address = "198.51.100.10", bgp_asn = 65010, tags = { for index in range(47) : "team-${index}" => "x" } } }
  }

  expect_failures = [var.connections]
}

run "static_routes_missing" {
  command = plan

  variables {
    target      = { type = "virtual_private_gateway", vpc_id = "vpc-0123456789abcdef0" }
    connections = { berlin = { preshared_key_secret = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:vpn-AbCdEf" }, ip_address = "198.51.100.10", bgp_asn = 65010, routing = "static" } }
  }

  expect_failures = [var.connections]
}

run "static_routes_not_network" {
  command = plan

  variables {
    target      = { type = "virtual_private_gateway", vpc_id = "vpc-0123456789abcdef0" }
    connections = { berlin = { preshared_key_secret = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:vpn-AbCdEf" }, ip_address = "198.51.100.10", bgp_asn = 65010, routing = "static", static_routes = ["192.168.0.1/16"] } }
  }

  expect_failures = [var.connections]
}

run "static_on_concentrator" {
  command = plan

  variables {
    target      = { type = "vpn_concentrator", transit_gateway_id = "tgw-0123456789abcdef0" }
    connections = { berlin = { preshared_key_secret = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:vpn-AbCdEf" }, ip_address = "198.51.100.10", bgp_asn = 65010, routing = "static" } }
  }

  expect_failures = [var.connections]
}

run "ipv6_on_virtual_private_gateway" {
  command = plan

  variables {
    target      = { type = "virtual_private_gateway", vpc_id = "vpc-0123456789abcdef0" }
    connections = { berlin = { preshared_key_secret = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:vpn-AbCdEf" }, ip_address = "198.51.100.10", bgp_asn = 65010, ip_version = "ipv6" } }
  }

  expect_failures = [var.connections]
}

run "large_on_virtual_private_gateway" {
  command = plan

  variables {
    target      = { type = "virtual_private_gateway", vpc_id = "vpc-0123456789abcdef0" }
    connections = { berlin = { preshared_key_secret = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:vpn-AbCdEf" }, ip_address = "198.51.100.10", bgp_asn = 65010, bandwidth = "large" } }
  }

  expect_failures = [var.connections]
}

run "acceleration_on_virtual_private_gateway" {
  command = plan

  variables {
    target      = { type = "virtual_private_gateway", vpc_id = "vpc-0123456789abcdef0" }
    connections = { berlin = { preshared_key_secret = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:vpn-AbCdEf" }, ip_address = "198.51.100.10", bgp_asn = 65010, acceleration = true } }
  }

  expect_failures = [var.connections]
}

run "direct_connect_on_virtual_private_gateway" {
  command = plan

  variables {
    target      = { type = "virtual_private_gateway", vpc_id = "vpc-0123456789abcdef0" }
    connections = { berlin = { preshared_key_secret = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:vpn-AbCdEf" }, ip_address = "10.0.0.1", bgp_asn = 65010, direct_connect = { attachment_id = "tgw-attach-0123456789abcdef0" } } }
  }

  expect_failures = [var.connections]
}

run "concentrator_same_address" {
  command = plan

  variables {
    target      = { type = "vpn_concentrator", transit_gateway_id = "tgw-0123456789abcdef0" }
    connections = { a = { preshared_key_secret = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:vpn-AbCdEf" }, ip_address = "198.51.100.10", bgp_asn = 1 }, b = { preshared_key_secret = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:vpn-AbCdEf" }, ip_address = "198.51.100.10", bgp_asn = 1 } }
  }

  expect_failures = [var.connections]
}

run "routes_with_transit_gateway" {
  command = plan

  variables {
    routes = { route_table_ids = { app = "rtb-0123456789abcdef0" } }
  }

  expect_failures = [var.routes]
}

run "routes_without_table" {
  command = plan

  variables {
    target = { type = "virtual_private_gateway", vpc_id = "vpc-0123456789abcdef0" }
    routes = { destination_cidr_blocks = ["10.0.0.0/8"] }
  }

  expect_failures = [var.routes]
}

run "routes_label_malformed" {
  command = plan

  variables {
    target = { type = "virtual_private_gateway", vpc_id = "vpc-0123456789abcdef0" }
    routes = { route_table_ids = { "a b" = "rtb-0123456789abcdef0" } }
  }

  expect_failures = [var.routes]
}

run "routes_id_malformed" {
  command = plan

  variables {
    target = { type = "virtual_private_gateway", vpc_id = "vpc-0123456789abcdef0" }
    routes = { route_table_ids = { a = "x" } }
  }

  expect_failures = [var.routes]
}

run "routes_ipv6" {
  command = plan

  variables {
    target = { type = "virtual_private_gateway", vpc_id = "vpc-0123456789abcdef0" }
    routes = { route_table_ids = { app = "rtb-0123456789abcdef0" }, destination_cidr_blocks = ["2001:db8::/32"] }
  }

  expect_failures = [var.routes]
}

run "retention_unknown" {
  command = plan

  variables {
    tunnel_logs = { retention_in_days = 2 }
  }

  expect_failures = [var.tunnel_logs]
}

run "encryption_unknown" {
  command = plan

  variables {
    encryption = "off"
  }

  expect_failures = [var.encryption]
}

run "kms_key_missing" {
  command = plan

  variables {
    tunnel_logs = { create = true }
  }

  expect_failures = [var.kms_key_arn]
}

run "kms_key_with_aws_key" {
  command = plan

  variables {
    encryption  = "aws_key"
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/1a2b3c4d-1a2b-4c3d-8e4f-1a2b3c4d5e6f"
  }

  expect_failures = [var.kms_key_arn]
}

run "kms_key_alias" {
  command = plan

  variables {
    kms_key_arn = "alias/x"
  }

  expect_failures = [var.kms_key_arn]
}

run "alarm_key_unknown" {
  command = plan

  variables {
    alarms = { disabled = ["x"] }
  }

  expect_failures = [var.alarms]
}

run "alarm_bandwidth_without_concentrator" {
  command = plan

  variables {
    alarms = { thresholds = { berlin_bandwidth = 1 } }
  }

  expect_failures = [var.alarms]
}

run "alarm_threshold_negative" {
  command = plan

  variables {
    alarms = { thresholds = { berlin_bytes_in = -1 } }
  }

  expect_failures = [var.alarms]
}

run "alarm_topic_malformed" {
  command = plan

  variables {
    alarms = { sns_topic_arn = "x" }
  }

  expect_failures = [var.alarms]
}

run "alert_key_malformed" {
  command = plan

  variables {
    alerts = { A = { sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:t" } }
  }

  expect_failures = [var.alerts]
}

run "alert_name_at_limit" {
  command = plan

  variables {
    alerts = { aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa = { sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:t" } }
  }

  assert {
    condition     = alltrue([for rule in aws_cloudwatch_event_rule.alert : length(rule.name) == 64])
    error_message = "64 characters must be accepted."
  }
}

run "alert_name_too_long" {
  command = plan

  variables {
    alerts = { aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa = { sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:t" } }
  }

  expect_failures = [var.alerts]
}

run "alert_topic_fifo" {
  command = plan

  variables {
    alerts = { a = { sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:t.fifo" } }
  }

  expect_failures = [var.alerts]
}

run "alert_event_unknown" {
  command = plan

  variables {
    alerts = { a = { sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:t", events = ["x"] } }
  }

  expect_failures = [var.alerts]
}

run "alert_without_connections" {
  command = plan

  variables {
    connections = {}
    alerts      = { a = { sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:t" } }
  }

  expect_failures = [var.alerts]
}

run "alert_too_many_connections" {
  command = plan

  variables {
    connections = { for index in range(46) : "c${index}" => { preshared_key_secret = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:vpn-AbCdEf" }, ip_address = "198.51.100.${index}", bgp_asn = 65010 } }
    alerts      = { a = { sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:t" } }
  }

  expect_failures = [var.alerts]
}

run "name_space" {
  command = plan

  variables {
    name = "a b"
  }

  expect_failures = [var.name]
}

run "application_empty" {
  command = plan

  variables {
    application = ""
  }

  expect_failures = [var.application]
}

run "environment_unknown" {
  command = plan

  variables {
    environment = "production"
  }

  expect_failures = [var.environment]
}

run "tags_reserved" {
  command = plan

  variables {
    tags = { "aws:x" = "1" }
  }

  expect_failures = [var.tags]
}

run "name_too_long" {
  command = plan

  variables {
    name = replace(format("%183s", ""), " ", "x")
  }

  expect_failures = [var.name]
}

run "application_space" {
  command = plan

  variables {
    application = "my shop"
  }

  expect_failures = [var.application]
}

run "name_empty" {
  command = plan

  variables {
    name = ""
  }

  expect_failures = [var.name]
}

run "tags_too_many" {
  command = plan

  variables {
    tags = { for index in range(47) : "team-${index}" => "x" }
  }

  expect_failures = [var.tags]
}

run "concentrator_large" {
  command = plan

  variables {
    target      = { type = "vpn_concentrator", transit_gateway_id = "tgw-0123456789abcdef0" }
    connections = { berlin = { preshared_key_secret = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:vpn-AbCdEf" }, ip_address = "198.51.100.10", bgp_asn = 65010, bandwidth = "large" } }
  }

  expect_failures = [var.connections]
}

run "cloud_wan_static" {
  command = plan

  variables {
    target      = { type = "cloud_wan", core_network_id = "core-network-0123456789abcdef0" }
    connections = { berlin = { preshared_key_secret = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:vpn-AbCdEf" }, ip_address = "198.51.100.10", bgp_asn = 65010, routing = "static" } }
  }

  expect_failures = [var.connections]
}

run "tunnel_logs_one_type" {
  command = apply

  variables {
    tunnel_logs = { create = true, types = ["tunnel"] }
    encryption  = "aws_key"
  }

  assert {
    condition     = join(",", keys(module.log_group)) == "tunnel" && length(jsondecode(aws_cloudformation_stack.this["berlin"].template_body).Resources.Connection.Properties.VpnTunnelOptionsSpecifications) == 2 && alltrue([for tunnel in jsondecode(aws_cloudformation_stack.this["berlin"].template_body).Resources.Connection.Properties.VpnTunnelOptionsSpecifications : tunnel.LogOptions.CloudwatchLogOptions.LogEnabled && !tunnel.LogOptions.CloudwatchLogOptions.BgpLogEnabled])
    error_message = "Each log must be able to stay off."
  }
}

run "tunnel_logs_unknown_type" {
  command = plan

  variables {
    tunnel_logs = { create = true, types = ["dns"] }
  }

  expect_failures = [var.tunnel_logs]
}
