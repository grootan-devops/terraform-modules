locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  # Endpoints keyed inbound and outbound, in one shape so both directions share one resource block.
  endpoint_settings = {
    inbound = {
      create                     = var.inbound.create
      direction                  = "INBOUND"
      subnet_ids                 = var.inbound.subnet_ids != null ? var.inbound.subnet_ids : var.network.subnet_ids
      ip_type                    = var.inbound.ip_type
      protocols                  = var.inbound.protocols
      ip_addresses               = var.inbound.ip_addresses
      rni_enhanced_metrics       = var.inbound.rni_enhanced_metrics
      target_name_server_metrics = null
    }
    outbound = {
      create                     = var.outbound.create
      direction                  = "OUTBOUND"
      subnet_ids                 = var.outbound.subnet_ids != null ? var.outbound.subnet_ids : var.network.subnet_ids
      ip_type                    = var.outbound.ip_type
      protocols                  = var.outbound.protocols
      ip_addresses               = var.outbound.ip_addresses
      rni_enhanced_metrics       = var.outbound.rni_enhanced_metrics
      target_name_server_metrics = var.outbound.target_name_server_metrics
    }
  }

  endpoints = { for direction, endpoint in local.endpoint_settings : direction => endpoint if endpoint.create }

  # Keyed <direction>-<index>, not by subnet ID, so the keys are known at plan even when the IDs come
  # from a VPC created in the same apply.
  endpoint_subnets = merge([
    for direction, endpoint in local.endpoints : {
      for index, subnet_id in endpoint.subnet_ids : "${direction}-${index}" => {
        direction = direction
        subnet_id = subnet_id
        ip_type   = endpoint.ip_type
        ip        = try(endpoint.ip_addresses[index].ip, null)
        ipv6      = try(endpoint.ip_addresses[index].ipv6, null)
      }
    }
  ]...)

  # Inbound security group: each allowed CIDR on TCP and UDP 53 (Do53) and TCP 443 (DoH, DoH-FIPS).
  inbound_ports = concat(
    contains(var.inbound.protocols, "Do53") ? [{ protocol = "tcp", port = 53 }, { protocol = "udp", port = 53 }] : [],
    contains(var.inbound.protocols, "DoH") || contains(var.inbound.protocols, "DoH-FIPS") ? [{ protocol = "tcp", port = 443 }] : [],
  )

  inbound_ingress = var.inbound.create ? merge([
    for cidr in var.inbound.allowed_cidr_blocks : {
      for port in local.inbound_ports : "${port.protocol}-${port.port}-${cidr}" => {
        cidr     = cidr
        ipv6     = can(regex(":", cidr))
        protocol = port.protocol
        port     = port.port
      }
    }
  ]...) : {}

  # Outbound security group: egress to each FORWARD target only, deduplicated across rules.
  forward_targets = distinct(flatten([
    for rule in values(var.rules) : [
      for target in rule.target_ips : {
        address  = target.ip != null ? target.ip : target.ipv6
        ipv6     = target.ip == null
        port     = coalesce(target.port, 53)
        protocol = target.protocol
      }
    ] if rule.type == "FORWARD"
  ]))

  outbound_egress = var.outbound.create ? merge([
    for target in local.forward_targets : {
      for protocol in(target.protocol == "Do53" ? ["tcp", "udp"] : ["tcp"]) : "${protocol}-${target.port}-${target.address}" => {
        cidr     = target.ipv6 ? "${target.address}/128" : "${target.address}/32"
        ipv6     = target.ipv6
        protocol = protocol
        port     = target.port
      }
    }
  ]...) : {}

  # Rule associations keyed <rule key>/<vpc key>, for module rules and shared rules alike.
  rule_associations = merge(
    merge([for rule_key, rule in var.rules : { for vpc_key, vpc_id in rule.vpc_ids : "${rule_key}/${vpc_key}" => { rule_key = rule_key, vpc_id = vpc_id, shared = false } }]...),
    merge([for rule_key, rule in var.shared_rules : { for vpc_key, vpc_id in rule.vpc_ids : "${rule_key}/${vpc_key}" => { rule_key = rule_key, vpc_id = vpc_id, shared = true } }]...),
  )

  # Query logging. The log group name is deterministic so the caller's key policy can name it.
  create_query_log_config = var.logging.create && var.logging.existing_config_id == null
  create_log_group        = local.create_query_log_config && var.logging.destination_arn == null
  query_log_group_name    = "/aws/route53resolver/${local.rendered_name}/query-logs"
  query_log_vpcs          = var.logging.create ? merge({ network = var.network.vpc_id }, var.logging.vpc_ids) : {}

  # Default thresholds; a caller overrides one by key in alarms.thresholds.
  alarm_definitions = merge([
    for direction, endpoint in local.endpoints : {
      "${direction}_unhealthy_eni_count" = {
        description         = "Route 53 Resolver ${direction} endpoint ${local.rendered_name}-${direction} reports an unhealthy network interface (EndpointUnhealthyENICount >= threshold). AWS is auto-recovering it and capacity is reduced meanwhile. Check the endpoint status in the Route 53 console and the AWS Health Dashboard; if it persists, check the subnet, security group and ENI limits, then open an AWS support case."
        namespace           = "AWS/Route53Resolver"
        metric_name         = "EndpointUnhealthyENICount"
        dimensions          = { EndpointId = aws_route53_resolver_endpoint.this[direction].id }
        statistic           = "Maximum"
        period              = 300
        evaluation_periods  = 2
        datapoints_to_alarm = 2
        comparison_operator = "GreaterThanOrEqualToThreshold"
        threshold           = lookup(var.alarms.thresholds, "${direction}_unhealthy_eni_count", 1)
        treat_missing_data  = "notBreaching"
      }
      "${direction}_healthy_eni_count" = {
        description         = "Route 53 Resolver ${direction} endpoint ${local.rendered_name}-${direction} has fewer healthy network interfaces than configured IP addresses (EndpointHealthyENICount < threshold, default ${length(endpoint.subnet_ids)}). DNS capacity and AZ redundancy are reduced. Check the endpoint's IP addresses and status in the Route 53 console; replace a failed address or subnet if AWS does not recover it."
        namespace           = "AWS/Route53Resolver"
        metric_name         = "EndpointHealthyENICount"
        dimensions          = { EndpointId = aws_route53_resolver_endpoint.this[direction].id }
        statistic           = "Minimum"
        period              = 300
        evaluation_periods  = 2
        datapoints_to_alarm = 2
        comparison_operator = "LessThanThreshold"
        threshold           = lookup(var.alarms.thresholds, "${direction}_healthy_eni_count", length(endpoint.subnet_ids))
        treat_missing_data  = "missing"
      }
      "${direction}_capacity_status" = {
        description         = "Route 53 Resolver ${direction} endpoint ${local.rendered_name}-${direction} has a network interface over 50% (1) or 75% (2) of its query capacity (ResolverEndpointCapacityStatus >= threshold). Add IP addresses (subnets) to the endpoint, spread clients, or loosen security group rules that force connection tracking."
        namespace           = "AWS/Route53Resolver"
        metric_name         = "ResolverEndpointCapacityStatus"
        dimensions          = { EndpointId = aws_route53_resolver_endpoint.this[direction].id }
        statistic           = "Maximum"
        period              = 300
        evaluation_periods  = 3
        datapoints_to_alarm = 3
        comparison_operator = "GreaterThanOrEqualToThreshold"
        threshold           = lookup(var.alarms.thresholds, "${direction}_capacity_status", 1)
        treat_missing_data  = "ignore"
      }
    }
  ]...)

  alarms = { for key, alarm in local.alarm_definitions : key => alarm if !contains(var.alarms.disabled, key) }
}
