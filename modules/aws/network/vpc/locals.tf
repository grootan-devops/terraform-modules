locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  tiers         = [for tier in ["public", "private", "intra"] : tier if var.subnets[tier] != null]
  has_public    = var.subnets.public != null
  nat_enabled   = var.nat.mode != "none"
  create_igw    = local.has_public || local.nat_enabled
  regional_nat  = var.nat.mode == "regional"
  regional_auto = local.regional_nat && var.nat.address_mode == "auto"

  az_count = var.ha.az_count != null ? var.ha.az_count : (var.ha.availability_zone_names != null ? length(var.ha.availability_zone_names) : (var.ha.multi_az ? 3 : 1))

  # Pinned names keep the caller's order; otherwise the first az_count of the sorted list. Subnets
  # are keyed by AZ index, so the order is part of state.
  azs = var.ha.availability_zone_names != null ? var.ha.availability_zone_names : slice(sort(data.aws_availability_zones.this.names), 0, min(local.az_count, length(data.aws_availability_zones.this.names)))

  # IPv6. The VPC's Amazon-provided /56 is known only after apply, so which IPv6 resources exist
  # depends on var.ipv6 alone and stays known at plan.
  create_eigw     = var.ipv6.enabled && length(var.ipv6.egress_tiers) > 0
  ipv6_cidr_block = var.ipv6.enabled ? aws_vpc.this.ipv6_cidr_block : null

  # A subnet's /64 is cidrsubnet(<VPC /56>, 8, <tier offset> + <AZ index>). Each tier owns a block of
  # 64 /64s, so adding or removing a tier never renumbers another tier; 192 to 255 stay free.
  ipv6_tier_offset = { public = 0, private = 64, intra = 128 }

  subnets = merge([
    for tier in local.tiers : {
      for index, cidr in var.subnets[tier].cidrs : "${tier}-${index}" => {
        tier        = tier
        index       = index
        cidr_block  = cidr
        ipv6_netnum = local.ipv6_tier_offset[tier] + index
        az          = local.azs[index]
        tags        = var.subnets[tier].tags
      }
    }
  ]...)

  # One route table for public and intra; one per AZ for private, so each AZ can route to its own NAT.
  route_tables = merge(
    local.has_public ? { public = { tier = "public", suffix = "public" } } : {},
    var.subnets.private == null ? {} : { for index, az in local.azs : "private-${index}" => { tier = "private", suffix = "private-${az}" } },
    var.subnets.intra == null ? {} : { intra = { tier = "intra", suffix = "intra" } },
  )

  route_table_key = { for key, subnet in local.subnets : key => subnet.tier == "private" ? "private-${subnet.index}" : subnet.tier }

  # NAT gateways: one regional gateway, one zonal per AZ, or one zonal in AZ index 0.
  nat_indexes = var.nat.mode == "per_az" ? [for index, az in local.azs : tostring(index)] : (var.nat.mode == "single_az" ? ["0"] : [])
  nat_keys    = local.regional_nat ? ["regional"] : local.nat_indexes

  # AZ indexes that need an EIP: every zonal NAT AZ and, in regional manual mode, every AZ; minus
  # those the caller supplies in eip_allocation_ids.
  eip_indexes = local.regional_nat ? (local.regional_auto ? [] : [for index, az in local.azs : tostring(index)]) : local.nat_indexes
  eips_to_create = {
    for index in local.eip_indexes : index => local.azs[tonumber(index)]
    if !contains(keys(var.nat.eip_allocation_ids), local.azs[tonumber(index)])
  }
  eip_allocation_ids = {
    for index in local.eip_indexes : index => lookup(var.nat.eip_allocation_ids, local.azs[tonumber(index)], try(aws_eip.nat[index].allocation_id, null))
  }

  # Routes: caller routes per tier, fanned out to every private route table.
  custom_routes = merge([
    for rt_key, rt in local.route_tables : {
      for route_key, route in var.routes[rt.tier] : "${rt_key}:${route_key}" => merge(route, { route_table_key = rt_key })
    }
  ]...)

  # Default NACL rules. Numbers 32700 to 32766 are reserved for these; caller rules use 1 to 32699 and so
  # are evaluated first. IPv6 rules take the IPv4 number plus 1.
  ipv6_nacl_rules = {
    ingress-vpc-ipv6           = { rule_number = 32701, egress = false, protocol = "-1", cidr_block = null, ipv6_cidr_block = local.ipv6_cidr_block, from_port = 0, to_port = 0 }
    ingress-ephemeral-tcp-ipv6 = { rule_number = 32711, egress = false, protocol = "tcp", cidr_block = null, ipv6_cidr_block = "::/0", from_port = 1024, to_port = 65535 }
    ingress-ephemeral-udp-ipv6 = { rule_number = 32721, egress = false, protocol = "udp", cidr_block = null, ipv6_cidr_block = "::/0", from_port = 1024, to_port = 65535 }
    egress-all-ipv6            = { rule_number = 32701, egress = true, protocol = "-1", cidr_block = null, ipv6_cidr_block = "::/0", from_port = 0, to_port = 0 }
    egress-vpc-ipv6            = { rule_number = 32701, egress = true, protocol = "-1", cidr_block = null, ipv6_cidr_block = local.ipv6_cidr_block, from_port = 0, to_port = 0 }
  }

  # Public and private mirror their IPv4 defaults. Intra stays inside the VPC unless it is an IPv6
  # egress tier, which needs ::/0 egress and the return ports.
  ipv6_nacl_rules_internet = { for key, rule in local.ipv6_nacl_rules : key => rule if var.ipv6.enabled && key != "egress-vpc-ipv6" }
  ipv6_nacl_rules_vpc_only = { for key, rule in local.ipv6_nacl_rules : key => rule if var.ipv6.enabled && contains(["ingress-vpc-ipv6", "egress-vpc-ipv6"], key) }

  default_nacl_rules = {
    public = merge({
      ingress-vpc           = { rule_number = 32700, egress = false, protocol = "-1", cidr_block = var.cidr_block, ipv6_cidr_block = null, from_port = 0, to_port = 0 }
      ingress-ephemeral-tcp = { rule_number = 32710, egress = false, protocol = "tcp", cidr_block = "0.0.0.0/0", ipv6_cidr_block = null, from_port = 1024, to_port = 65535 }
      ingress-ephemeral-udp = { rule_number = 32720, egress = false, protocol = "udp", cidr_block = "0.0.0.0/0", ipv6_cidr_block = null, from_port = 1024, to_port = 65535 }
      egress-all            = { rule_number = 32700, egress = true, protocol = "-1", cidr_block = "0.0.0.0/0", ipv6_cidr_block = null, from_port = 0, to_port = 0 }
    }, local.ipv6_nacl_rules_internet)
    private = merge({
      ingress-vpc           = { rule_number = 32700, egress = false, protocol = "-1", cidr_block = var.cidr_block, ipv6_cidr_block = null, from_port = 0, to_port = 0 }
      ingress-ephemeral-tcp = { rule_number = 32710, egress = false, protocol = "tcp", cidr_block = "0.0.0.0/0", ipv6_cidr_block = null, from_port = 1024, to_port = 65535 }
      ingress-ephemeral-udp = { rule_number = 32720, egress = false, protocol = "udp", cidr_block = "0.0.0.0/0", ipv6_cidr_block = null, from_port = 1024, to_port = 65535 }
      egress-all            = { rule_number = 32700, egress = true, protocol = "-1", cidr_block = "0.0.0.0/0", ipv6_cidr_block = null, from_port = 0, to_port = 0 }
    }, local.ipv6_nacl_rules_internet)
    intra = merge({
      ingress-vpc = { rule_number = 32700, egress = false, protocol = "-1", cidr_block = var.cidr_block, ipv6_cidr_block = null, from_port = 0, to_port = 0 }
      egress-vpc  = { rule_number = 32700, egress = true, protocol = "-1", cidr_block = var.cidr_block, ipv6_cidr_block = null, from_port = 0, to_port = 0 }
    }, contains(var.ipv6.egress_tiers, "intra") ? local.ipv6_nacl_rules_internet : local.ipv6_nacl_rules_vpc_only)
  }

  nacl_default_rules = merge([
    for tier in local.tiers : { for key, rule in local.default_nacl_rules[tier] : "${tier}:${key}" => merge(rule, { tier = tier }) }
  ]...)

  nacl_custom_rules = merge([
    for tier in local.tiers : { for key, rule in var.nacl[tier] : "${tier}:${key}" => merge(rule, { tier = tier }) }
  ]...)

  # Endpoints, keyed gateway:<key> and interface:<service>.
  endpoint_services = merge(
    { for key, endpoint in var.endpoints.gateway : "gateway:${key}" => { service = key, type = "Gateway", policy = endpoint.policy, bucket_arns = endpoint.bucket_arns } },
    { for key, service in var.endpoints.interface.services : "interface:${key}" => { service = key, type = "Interface", policy = service.policy, bucket_arns = [] } },
  )

  create_endpoint_sg = length(var.endpoints.interface.services) > 0

  s3_bucket_policy = length(try(var.endpoints.gateway["s3"].bucket_arns, [])) == 0 ? null : jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid       = "AllowListedBuckets"
      Effect    = "Allow"
      Principal = "*"
      Action = [
        "s3:ListBucket",
        "s3:ListBucketMultipartUploads",
        "s3:GetBucketLocation",
        "s3:GetObject",
        "s3:PutObject",
        "s3:DeleteObject",
        "s3:AbortMultipartUpload",
        "s3:ListMultipartUploadParts",
      ]
      Resource = flatten([for arn in var.endpoints.gateway["s3"].bucket_arns : [arn, "${arn}/*"]])
    }]
  })

  # Flow logs. The log group ARN is built from plan-known values so the role policy does not wait on
  # the log group, and the log group does not wait on the role.
  flow_log_group_name = "/aws/vpc/${local.rendered_name}/flow-logs"
  flow_log_group_arn  = "arn:${data.aws_partition.current.partition}:logs:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:log-group:${local.flow_log_group_name}"

  # Flow log role trust: vpc-flow-logs.amazonaws.com only, with the confused-deputy conditions
  # aws:SourceAccount (StringEquals) and aws:SourceArn (ArnLike) that security/iam/role renders.
  flow_log_trusted_services = ["vpc-flow-logs.amazonaws.com"]
  flow_log_trust_conditions = {
    "vpc-flow-logs.amazonaws.com" = {
      source_accounts = [data.aws_caller_identity.current.account_id]
      source_arns     = ["arn:${data.aws_partition.current.partition}:ec2:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:vpc-flow-log/*"]
    }
  }

  flow_log_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid      = "LogGroup"
        Effect   = "Allow"
        Action   = ["logs:CreateLogGroup", "logs:DescribeLogStreams"]
        Resource = local.flow_log_group_arn
      },
      {
        Sid      = "LogStreams"
        Effect   = "Allow"
        Action   = ["logs:CreateLogStream", "logs:PutLogEvents"]
        Resource = "${local.flow_log_group_arn}:log-stream:*"
      },
      {
        # DescribeLogGroups does not support resource-level permissions.
        Sid      = "DescribeLogGroups"
        Effect   = "Allow"
        Action   = ["logs:DescribeLogGroups"]
        Resource = "*"
      },
    ]
  })

  # Alarms. Default thresholds; a caller overrides one by key in alarms.thresholds.
  nat_alarm_indexes = local.regional_nat ? [for index, az in local.azs : tostring(index)] : local.nat_indexes

  nat_alarm_dimensions = {
    for index in local.nat_alarm_indexes : index => {
      for key, value in {
        NatGatewayId     = local.regional_nat ? aws_nat_gateway.this["regional"].id : aws_nat_gateway.this[index].id
        AvailabilityZone = local.azs[tonumber(index)]
      } : key => value if key == "NatGatewayId" || local.regional_nat
    }
  }

  simple_alarms = merge(
    {
      network_address_usage = {
        description         = "Network Address Usage of VPC ${local.rendered_name} is above the threshold (AWS quota 64,000 per VPC). Free addresses (unused ENIs, endpoints, idle subnets) or split workloads into another VPC before new resources fail to launch."
        namespace           = "AWS/EC2"
        metric_name         = "NetworkAddressUsage"
        dimensions          = { "Per-VPC Metrics" = aws_vpc.this.id }
        statistic           = "Maximum"
        period              = 86400
        evaluation_periods  = 1
        datapoints_to_alarm = 1
        comparison_operator = "GreaterThanThreshold"
        threshold           = lookup(var.alarms.thresholds, "network_address_usage", 50000)
        treat_missing_data  = "notBreaching"
      }
    },
    {
      for index, dimensions in local.nat_alarm_dimensions : "nat_error_port_allocation_${index}" => {
        description         = "NAT gateway ${dimensions.NatGatewayId} could not allocate a source port in AZ ${local.azs[tonumber(index)]} (ErrorPortAllocation > threshold). Too many concurrent connections to one destination: spread destinations, add EIPs (secondary allocations or regional manual mode) or reduce connection reuse failures."
        namespace           = "AWS/NATGateway"
        metric_name         = "ErrorPortAllocation"
        dimensions          = dimensions
        statistic           = "Maximum"
        period              = 300
        evaluation_periods  = 3
        datapoints_to_alarm = 3
        comparison_operator = "GreaterThanThreshold"
        threshold           = lookup(var.alarms.thresholds, "nat_error_port_allocation_${index}", 0)
        treat_missing_data  = "notBreaching"
      }
    },
  )

  math_alarms = {
    for index, dimensions in local.nat_alarm_dimensions : "nat_packets_drop_${index}" => {
      description         = "NAT gateway ${dimensions.NatGatewayId} is dropping packets in AZ ${local.azs[tonumber(index)]} (drop rate in percent above threshold). Check the AWS Health Dashboard for NAT issues and the PacketsDropCount trend; open an AWS support case if it persists."
      evaluation_periods  = 3
      datapoints_to_alarm = 3
      comparison_operator = "GreaterThanThreshold"
      threshold           = lookup(var.alarms.thresholds, "nat_packets_drop_${index}", 0.01)
      treat_missing_data  = "notBreaching"
      metric_queries = {
        drop = {
          metric_name = "PacketsDropCount"
          namespace   = "AWS/NATGateway"
          dimensions  = dimensions
          stat        = "Sum"
          period      = 300
          return_data = false
        }
        from_source = {
          metric_name = "PacketsInFromSource"
          namespace   = "AWS/NATGateway"
          dimensions  = dimensions
          stat        = "Sum"
          period      = 300
          return_data = false
        }
        from_destination = {
          metric_name = "PacketsInFromDestination"
          namespace   = "AWS/NATGateway"
          dimensions  = dimensions
          stat        = "Sum"
          period      = 300
          return_data = false
        }
        drop_rate = {
          expression  = "drop / (from_source + from_destination) * 100"
          label       = "Packet drop rate (%)"
          return_data = true
        }
      }
    }
  }

  alarms = { for key, alarm in merge(local.simple_alarms, local.math_alarms) : key => alarm if !contains(var.alarms.disabled, key) }
}
