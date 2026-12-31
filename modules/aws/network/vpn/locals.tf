locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  connection_names = { for key in keys(var.connections) : key => "${local.rendered_name}-${key}" }

  connection_tags = {
    for key, connection in var.connections : key => merge(var.tags, connection.tags, local.governance_tags, { Name = local.connection_names[key] })
  }

  device_names = {
    for key, connection in var.connections : key => (
      connection.certificate_arn == null ? local.connection_names[key] : "${local.connection_names[key]}-${substr(md5(connection.certificate_arn), 0, 5)}"
    )
  }

  stack_names = {
    for key, name in { for label in keys(var.connections) : label => "${local.rendered_name}-vpn-${label}" } : key => (
      can(regex("^[A-Za-z][A-Za-z0-9-]{0,127}$", name)) ? name : "vpn-${substr(replace(name, "/[^A-Za-z0-9-]/", "-"), 0, 118)}-${substr(md5(name), 0, 5)}"
    )
  }

  connection_ids  = { for key, connection in terraform_data.connection : key => connection.output["Id"] }
  connection_arns = { for key, connection in terraform_data.connection : key => connection.output["Arn"] }

  office_cidr_blocks = {
    for key, connection in var.connections : key => coalesce(connection.office_cidr_block, connection.ip_version == "ipv6" ? "::/0" : "0.0.0.0/0")
  }

  aws_cidr_blocks = {
    for key, connection in var.connections : key => coalesce(connection.aws_cidr_block, connection.ip_version == "ipv6" ? "::/0" : "0.0.0.0/0")
  }

  preshared_keys = {
    for key, connection in var.connections : key => connection.preshared_key_secret == null ? [] : [
      for json_key in [connection.preshared_key_secret.tunnel1_key, connection.preshared_key_secret.tunnel2_key] :
      "{{resolve:secretsmanager:${connection.preshared_key_secret.arn}:SecretString:${json_key}${connection.preshared_key_secret.version_id == null ? "" : "::${connection.preshared_key_secret.version_id}"}}}"
    ]
  }

  log_options = {
    for key, connection in var.connections : key => merge(
      {
        LogEnabled    = contains(local.log_types, "tunnel")
        BgpLogEnabled = contains(local.log_types, "bgp") && connection.routing == "bgp"
      },
      contains(local.log_types, "tunnel") ? { LogGroupArn = module.log_group["tunnel"].arn, LogOutputFormat = "json" } : {},
      contains(local.log_types, "bgp") && connection.routing == "bgp" ? { BgpLogGroupArn = module.log_group["bgp"].arn, BgpLogOutputFormat = "json" } : {},
    )
  }

  tunnel_options = {
    for key, connection in var.connections : key => [
      for tunnel in [0, 1] : merge(
        {
          IKEVersions                  = [for value in connection.tunnel_options.ike_versions : { Value = value }]
          Phase1EncryptionAlgorithms   = [for value in connection.tunnel_options.encryption_algorithms : { Value = value }]
          Phase1IntegrityAlgorithms    = [for value in connection.tunnel_options.integrity_algorithms : { Value = value }]
          Phase1DHGroupNumbers         = [for value in connection.tunnel_options.dh_groups : { Value = value }]
          Phase1LifetimeSeconds        = connection.tunnel_options.phase1_lifetime_seconds
          Phase2EncryptionAlgorithms   = [for value in connection.tunnel_options.encryption_algorithms : { Value = value }]
          Phase2IntegrityAlgorithms    = [for value in connection.tunnel_options.integrity_algorithms : { Value = value }]
          Phase2DHGroupNumbers         = [for value in connection.tunnel_options.dh_groups : { Value = value }]
          Phase2LifetimeSeconds        = connection.tunnel_options.phase2_lifetime_seconds
          RekeyMarginTimeSeconds       = connection.tunnel_options.rekey_margin_seconds
          ReplayWindowSize             = connection.tunnel_options.replay_window_size
          StartupAction                = connection.tunnel_options.startup_action
          DPDTimeoutAction             = connection.tunnel_options.dpd_timeout_action
          DPDTimeoutSeconds            = connection.tunnel_options.dpd_timeout_seconds
          EnableTunnelLifecycleControl = connection.tunnel_options.maintenance_control
          LogOptions                   = { CloudwatchLogOptions = local.log_options[key] }
        },
        connection.preshared_key_secret == null ? {} : { PreSharedKey = local.preshared_keys[key][tunnel] },
        connection.tunnel_inside_cidr_blocks == null ? {} : { TunnelInsideCidr = connection.tunnel_inside_cidr_blocks[tunnel] },
        connection.tunnel_inside_ipv6_cidr_blocks == null ? {} : { TunnelInsideIpv6Cidr = connection.tunnel_inside_ipv6_cidr_blocks[tunnel] },
      )
    ]
  }

  target_properties = merge(
    var.target.type == "virtual_private_gateway" ? { VpnGatewayId = aws_vpn_gateway_attachment.this[0].vpn_gateway_id } : {},
    var.target.type == "transit_gateway" ? { TransitGatewayId = var.target.transit_gateway_id } : {},
    var.target.type == "vpn_concentrator" ? { VpnConcentratorId = aws_vpn_concentrator.this[0].vpn_concentrator_id } : {},
  )

  connection_properties = {
    for key, connection in var.connections : key => merge(
      {
        Type                           = "ipsec.1"
        CustomerGatewayId              = aws_customer_gateway.this[key].id
        StaticRoutesOnly               = connection.routing == "static"
        TunnelInsideIpVersion          = connection.ip_version
        VpnTunnelOptionsSpecifications = local.tunnel_options[key]
        Tags                           = [for name, value in local.connection_tags[key] : { Key = name, Value = value }]
      },
      local.target_properties,
      connection.ip_version == "ipv4" ? { LocalIpv4NetworkCidr = local.office_cidr_blocks[key], RemoteIpv4NetworkCidr = local.aws_cidr_blocks[key] } : {},
      connection.ip_version == "ipv6" ? { LocalIpv6NetworkCidr = local.office_cidr_blocks[key], RemoteIpv6NetworkCidr = local.aws_cidr_blocks[key] } : {},
      connection.acceleration ? { EnableAcceleration = true } : {},
      contains(["transit_gateway", "cloud_wan"], var.target.type) && !connection.acceleration ? { TunnelBandwidth = connection.bandwidth } : {},
      connection.direct_connect == null ? {} : { OutsideIpAddressType = "PrivateIpv4", TransportTransitGatewayAttachmentId = connection.direct_connect.attachment_id },
    )
  }

  static_routes = merge([
    for key, connection in var.connections : {
      for cidr in connection.static_routes : "${key}/${cidr}" => { connection = key, cidr = cidr }
    }
  ]...)

  fixed_routes = merge([
    for label, route_table_id in var.routes.route_table_ids : {
      for cidr in var.routes.destination_cidr_blocks : "${label}/${cidr}" => { route_table_id = route_table_id, cidr = cidr }
    }
  ]...)

  learning_route_tables = length(var.routes.destination_cidr_blocks) == 0 ? var.routes.route_table_ids : {}

  transit_gateway_attachments = merge(
    {
      for key, attachment in data.aws_ec2_transit_gateway_vpn_attachment.this : key => { id = attachment.id, name = local.connection_names[key] }
    },
    {
      for index, concentrator in aws_vpn_concentrator.this : "concentrator" => { id = concentrator.transit_gateway_attachment_id, name = local.rendered_name }
    },
  )

  log_types = compact([
    var.tunnel_logs.create && contains(var.tunnel_logs.types, "tunnel") ? "tunnel" : "",
    var.tunnel_logs.create && contains(var.tunnel_logs.types, "bgp") && anytrue([for connection in values(var.connections) : connection.routing == "bgp"]) ? "bgp" : "",
  ])

  alarm_settings = {
    tunnel_down = {
      problem    = "At least one tunnel is down, so the connection has no spare. Check the device in the office, and the tunnel status in the VPC console."
      metric     = "TunnelState"
      statistic  = "Minimum"
      operator   = "LessThanOrEqualToThreshold"
      threshold  = 0.5
      datapoints = 3
      missing    = "breaching"
    }
    both_tunnels_down = {
      problem    = "Both tunnels are down: the office is cut off. Check the internet line and the device in the office, then the tunnel logs."
      metric     = "TunnelState"
      statistic  = "Maximum"
      operator   = "LessThanOrEqualToThreshold"
      threshold  = 0
      datapoints = 1
      missing    = "breaching"
    }
    bytes_in = {
      problem    = "The office sends more than expected. Look for a large copy or an attack."
      metric     = "TunnelDataIn"
      statistic  = "Sum"
      operator   = "GreaterThanThreshold"
      threshold  = null
      datapoints = 3
      missing    = "notBreaching"
    }
    bytes_out = {
      problem    = "AWS sends more to the office than expected, and this traffic costs money. Look for a large copy."
      metric     = "TunnelDataOut"
      statistic  = "Sum"
      operator   = "GreaterThanThreshold"
      threshold  = null
      datapoints = 3
      missing    = "notBreaching"
    }
    bandwidth = {
      problem    = "The office uses more bandwidth on the concentrator than expected. A site gets at most 100 Mbps. Give it a connection of its own on the transit gateway."
      metric     = "ConcentratorBandwidthUsage"
      statistic  = "Average"
      operator   = "GreaterThanThreshold"
      threshold  = null
      datapoints = 3
      missing    = "notBreaching"
    }
  }

  possible_alarms = merge([
    for connection in keys(var.connections) : {
      for alarm, setting in local.alarm_settings : "${connection}_${alarm}" => merge(setting, { connection = connection })
      if alarm != "bandwidth" || var.target.type == "vpn_concentrator"
    }
  ]...)

  alarms = {
    for key, alarm in local.possible_alarms : key => {
      description         = "VPN ${local.connection_names[alarm.connection]}: ${alarm.problem}"
      namespace           = "AWS/VPN"
      metric_name         = alarm.metric
      dimensions          = { VpnId = local.connection_ids[alarm.connection] }
      statistic           = alarm.statistic
      period              = 300
      evaluation_periods  = alarm.datapoints
      datapoints_to_alarm = alarm.datapoints
      comparison_operator = alarm.operator
      threshold           = lookup(var.alarms.thresholds, key, alarm.threshold)
      treat_missing_data  = alarm.missing
    } if var.alarms.create && !contains(var.alarms.disabled, key) && (alarm.threshold != null || contains(keys(var.alarms.thresholds), key))
  }

  alert_event_codes = {
    tunnel_replaced  = "AWS_VPN_REDUNDANCY_LOSS"
    update_available = "AWS_VPN_TUNNEL_UPDATE_AVAILABLE"
  }
}
