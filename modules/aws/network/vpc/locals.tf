locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  account_id = data.aws_caller_identity.current.account_id
  partition  = data.aws_partition.current.partition
  region     = data.aws_region.current.region

  availability_zones = sort(distinct(flatten([for subnet in values(var.subnets) : keys(subnet.cidr_blocks)])))

  subnets = merge([
    for tier, subnet in var.subnets : {
      for zone, cidr_block in subnet.cidr_blocks : "${tier}/${zone}" => {
        tier               = tier
        zone               = zone
        cidr_block         = cidr_block
        ipv6_subnet_number = lookup(subnet.ipv6_subnet_numbers, zone, null)
        assign_public_ipv4 = subnet.assign_public_ipv4
        assign_ipv6        = subnet.assign_ipv6
        resource_name_dns  = subnet.resource_name_dns
        route_table        = subnet.route_table_per_zone ? "${tier}-${zone}" : tier
        tags               = subnet.tags
      }
    }
  ]...)

  cidr_reservations = merge([
    for tier, subnet in var.subnets : {
      for key, reservation in subnet.cidr_reservations : "${tier}/${key}" => merge(reservation, { subnet = "${tier}/${reservation.zone}" })
    }
  ]...)

  route_tables = merge([
    for tier, subnet in var.subnets : {
      for key in subnet.route_table_per_zone ? [for zone in keys(subnet.cidr_blocks) : "${tier}-${zone}"] : [tier] : key => {
        type = subnet.type
        ipv6 = length(subnet.ipv6_subnet_numbers) > 0
      }
    }
  ]...)

  public_route_tables       = toset([for key, table in local.route_tables : key if table.type == "public"])
  public_ipv6_route_tables  = toset([for key, table in local.route_tables : key if table.type == "public" && table.ipv6])
  nat_route_tables          = toset([for key, table in local.route_tables : key if table.type == "private" && var.nat.mode != "none"])
  private_ipv6_route_tables = toset([for key, table in local.route_tables : key if table.type == "private" && table.ipv6 && var.ipv6.egress_only_gateway])

  create_internet_gateway = length(local.public_route_tables) > 0 || var.nat.mode != "none"

  ipv6_prefix_length = var.ipv6.cidr_block == null ? 56 : tonumber(split("/", var.ipv6.cidr_block)[1])

  nat_zones = {
    none        = []
    single_zone = [for zone in [var.nat.zone] : zone if zone != null]
    regional    = sort(distinct(flatten([for subnet in values(var.subnets) : keys(subnet.cidr_blocks) if subnet.type == "private"])))
  }[var.nat.mode]

  nat_public_tier = var.nat.mode != "single_zone" ? null : var.nat.public_tier != null ? var.nat.public_tier : [
    for tier, subnet in var.subnets : tier if subnet.type == "public" && contains(keys(subnet.cidr_blocks), var.nat.zone)
  ][0]

  nat_created_addresses = merge([
    for zone in local.nat_zones : {
      for number in range(1, var.nat.elastic_ips_per_zone + 1) : "${zone}-${number}" => zone
    } if length(var.nat.allocation_ids) == 0
  ]...)

  nat_caller_addresses = merge([
    for zone, ids in var.nat.allocation_ids : { for index, id in ids : "${zone}-${index + 1}" => id }
  ]...)

  nat_allocation_ids = {
    for zone in local.nat_zones : zone => length(var.nat.allocation_ids) > 0 ? var.nat.allocation_ids[zone] : [
      for number in range(1, var.nat.elastic_ips_per_zone + 1) : aws_eip.nat["${zone}-${number}"].id
    ]
  }

  nat_public_ips = length(var.nat.allocation_ids) > 0 ? {
    for key, address in data.aws_eip.nat : key => address.public_ip
    } : {
    for key, address in aws_eip.nat : key => address.public_ip
  }

  network_acl_protocols = { all = "-1", icmp = "1", tcp = "6", udp = "17", icmpv6 = "58" }

  network_acl_open_rules = concat(
    [{ rule_no = 100, action = "allow", protocol = "-1", cidr_block = "0.0.0.0/0", ipv6_cidr_block = null, from_port = 0, to_port = 0, icmp_type = 0, icmp_code = 0 }],
    [for cidr in var.ipv6.enabled ? ["::/0"] : [] : { rule_no = 101, action = "allow", protocol = "-1", cidr_block = null, ipv6_cidr_block = cidr, from_port = 0, to_port = 0, icmp_type = 0, icmp_code = 0 }],
  )

  network_acl_rules = {
    for tier in keys(var.subnets) : tier => {
      for direction, rules in { ingress = try(var.network_acls[tier].ingress, null), egress = try(var.network_acls[tier].egress, null) } : direction => rules == null ? local.network_acl_open_rules : [
        for rule in values(rules) : {
          rule_no         = rule.rule_number
          action          = rule.action
          protocol        = local.network_acl_protocols[rule.protocol]
          cidr_block      = rule.cidr_block
          ipv6_cidr_block = rule.ipv6_cidr_block
          from_port       = rule.from_port == null ? 0 : rule.from_port
          to_port         = rule.to_port != null ? rule.to_port : rule.from_port != null ? rule.from_port : 0
          icmp_type       = rule.icmp_type != null ? rule.icmp_type : startswith(rule.protocol, "icmp") ? -1 : 0
          icmp_code       = rule.icmp_code != null ? rule.icmp_code : startswith(rule.protocol, "icmp") ? -1 : 0
        }
      ]
    }
  }

  gateway_endpoints = { for service, endpoint in var.gateway_endpoints : service => endpoint if endpoint.enabled }

  log_regional_nat_gateway = var.flow_logs.include_regional_nat_gateway && var.nat.mode == "regional"

  create_flow_log_role    = var.flow_logs.cloudwatch.enabled && var.flow_logs.cloudwatch.role == null
  create_firehose_role    = var.flow_logs.firehose == null ? false : var.flow_logs.firehose.cross_account == null ? false : var.flow_logs.firehose.cross_account.role == null
  firehose_role_full_name = "${local.rendered_name}-vpc-flow-logs-firehose-${local.region}"
  firehose_role_name      = length(local.firehose_role_full_name) > 64 ? "${substr(local.firehose_role_full_name, 0, 58)}-${substr(md5(local.firehose_role_full_name), 0, 5)}" : local.firehose_role_full_name
  flow_log_destinations   = toset([for key, on in { cloudwatch = var.flow_logs.cloudwatch.enabled, s3 = var.flow_logs.s3 != null, firehose = var.flow_logs.firehose != null } : key if on])
  flow_log_group_name     = "/aws/vpc/${local.rendered_name}/flow-logs"
  flow_log_destination_types = {
    cloudwatch = "cloud-watch-logs"
    s3         = "s3"
    firehose   = "kinesis-data-firehose"
  }

  flow_log_destination_arns = {
    cloudwatch = one(module.flow_log_group[*].arn)
    s3         = try(var.flow_logs.s3.bucket_arn, null)
    firehose   = try(var.flow_logs.firehose.stream_arn, null)
  }

  flow_log_role_arns = {
    cloudwatch = var.flow_logs.cloudwatch.role != null ? var.flow_logs.cloudwatch.role.arn : one(module.flow_log_role[*].arn)
    s3         = null
    firehose   = try(var.flow_logs.firehose.cross_account.role == null, true) ? one(module.flow_log_firehose_role[*].arn) : var.flow_logs.firehose.cross_account.role.arn
  }

  flow_log_role_trust = {
    "vpc-flow-logs.amazonaws.com" = {
      source_accounts = [local.account_id]
      source_arns     = ["arn:${local.partition}:ec2:${local.region}:${local.account_id}:vpc-flow-log/*"]
    }
  }

  flow_log_role_statements = {
    WriteLogs = {
      actions   = ["logs:CreateLogStream", "logs:DescribeLogStreams", "logs:PutLogEvents"]
      resources = flatten([for arn in module.flow_log_group[*].arn : [arn, "${arn}:*"]])
    }
    FindLogGroup = {
      actions   = ["logs:DescribeLogGroups"]
      resources = ["arn:${local.partition}:logs:${local.region}:${local.account_id}:log-group:*"]
    }
  }

  firehose_role_statements = {
    PassThisRole = {
      actions   = ["iam:PassRole"]
      resources = ["arn:${local.partition}:iam::${local.account_id}:role/${local.firehose_role_name}"]
      conditions = [
        { test = "StringEquals", variable = "iam:PassedToService", values = ["delivery.logs.amazonaws.com"] },
        { test = "StringLike", variable = "iam:AssociatedResourceARN", values = concat([aws_vpc.this.arn], [
          for id in aws_nat_gateway.this[*].id : "arn:${local.partition}:ec2:${local.region}:${local.account_id}:natgateway/${id}" if local.log_regional_nat_gateway
        ]) },
      ]
    }
    ManageDelivery = {
      actions   = ["logs:CreateLogDelivery", "logs:DeleteLogDelivery", "logs:GetLogDelivery", "logs:ListLogDeliveries"]
      resources = ["*"]
    }
    AssumeRoleOfStreamAccount = {
      actions   = ["sts:AssumeRole"]
      resources = [for role in [try(var.flow_logs.firehose.cross_account, null)] : role.role_arn if role != null]
    }
  }

  block_public_access_excluded_subnets = toset([
    for key, subnet in local.subnets : key if contains(try(var.block_public_access_exclusion.tiers, []), subnet.tier)
  ])

  nat_alarm_dimensions = {
    for zone in local.nat_zones : zone => merge(
      { NatGatewayId = aws_nat_gateway.this[0].id },
      var.nat.mode == "regional" ? { AvailabilityZone = zone } : {},
    )
  }

  possible_alarms = merge(concat(
    [
      for zone, dimensions in local.nat_alarm_dimensions : {
        "nat_port_errors_${zone}" = {
          kind    = "nat_port_errors"
          default = 1
          problem = "The NAT gateway of ${local.rendered_name} has no free port for new connections from ${zone}, so they fail. Raise nat.elastic_ips_per_zone, or reuse connections in the app."
          settings = {
            namespace           = "AWS/NATGateway"
            metric_name         = "ErrorPortAllocation"
            dimensions          = dimensions
            statistic           = "Sum"
            period              = 300
            comparison_operator = "GreaterThanOrEqualToThreshold"
            evaluation_periods  = 1
            treat_missing_data  = "notBreaching"
          }
        }

        "nat_packet_drops_${zone}" = {
          kind    = "nat_packet_drops"
          default = 0.01
          problem = "The NAT gateway of ${local.rendered_name} drops more packets from ${zone} than normal, in percent. Look at the AWS Health Dashboard, and for packets above 8500 bytes."
          settings = {
            comparison_operator = "GreaterThanThreshold"
            evaluation_periods  = 3
            treat_missing_data  = "notBreaching"
            metric_queries = merge(
              { percent = { expression = "100 * dropped / (from_source + from_destination)", label = "Dropped packets in percent", return_data = true } },
              {
                for id, metric in { dropped = "PacketsDropCount", from_source = "PacketsInFromSource", from_destination = "PacketsInFromDestination" } : id => {
                  namespace                 = "AWS/NATGateway"
                  metric_name               = metric
                  dimensions                = dimensions
                  stat                      = "Sum"
                  period                    = 300
                }
              },
            )
          }
        }

        "nat_connections_${zone}" = {
          kind    = "nat_connections"
          default = null
          problem = "The NAT gateway of ${local.rendered_name} has more open connections from ${zone} than expected. One Elastic IP carries 55,000 to the same destination. Raise nat.elastic_ips_per_zone in time."
          settings = {
            namespace           = "AWS/NATGateway"
            metric_name         = "ActiveConnectionCount"
            dimensions          = dimensions
            statistic           = "Maximum"
            period              = 300
            comparison_operator = "GreaterThanOrEqualToThreshold"
            evaluation_periods  = 3
            treat_missing_data  = "notBreaching"
          }
        }

        "nat_bytes_out_${zone}" = {
          kind    = "nat_bytes_out"
          default = null
          problem = "The NAT gateway of ${local.rendered_name} sends more bytes to the internet from ${zone} in an hour than expected, and AWS charges for each GB. Look for the source in the flow logs."
          settings = {
            namespace           = "AWS/NATGateway"
            metric_name         = "BytesOutToDestination"
            dimensions          = dimensions
            statistic           = "Sum"
            period              = 3600
            comparison_operator = "GreaterThanOrEqualToThreshold"
            evaluation_periods  = 1
            treat_missing_data  = "notBreaching"
          }
        }
      }
    ],
    [
      {
        for kind, usage in {
          address_usage        = { metric = "NetworkAddressUsage", default = 51200, scope = "the VPC ${local.rendered_name}", quota = "64,000" }
          peered_address_usage = { metric = "NetworkAddressUsagePeered", default = 102400, scope = "the VPC ${local.rendered_name} and its peers", quota = "128,000" }
          } : kind => {
          kind    = kind
          default = usage.default
          problem = "The network address units of ${usage.scope} come close to the quota of ${usage.quota}. At the quota no instance, load balancer or endpoint can start. Ask AWS for a higher quota."
          settings = {
            namespace           = "AWS/EC2"
            metric_name         = usage.metric
            dimensions          = { "Per-VPC Metrics" = aws_vpc.this.id }
            statistic           = "Maximum"
            period              = 86400
            comparison_operator = "GreaterThanOrEqualToThreshold"
            evaluation_periods  = 1
            treat_missing_data  = "ignore"
          }
        }
      },
      {
        for kind in var.flow_logs.cloudwatch.enabled ? ["flow_log_bytes"] : [] : kind => {
          kind    = kind
          default = null
          problem = "The flow logs of ${local.rendered_name} write more bytes in an hour than expected, and AWS charges for each GB. Look for unusual traffic, or log only REJECT."
          settings = {
            namespace           = "AWS/Logs"
            metric_name         = "IncomingBytes"
            dimensions          = { LogGroupName = local.flow_log_group_name }
            statistic           = "Sum"
            period              = 3600
            comparison_operator = "GreaterThanOrEqualToThreshold"
            evaluation_periods  = 1
            treat_missing_data  = "notBreaching"
          }
        }
      },
    ],
  )...)

  alarms = {
    for key, alarm in local.possible_alarms : key => merge(alarm.settings, {
      description = "${alarm.problem} Threshold: ${lookup(var.alarms.thresholds, alarm.kind, alarm.default)}."
      threshold   = lookup(var.alarms.thresholds, alarm.kind, alarm.default)
    }) if var.alarms.create && !contains(var.alarms.disabled, alarm.kind) && (alarm.default != null || contains(keys(var.alarms.thresholds), alarm.kind))
  }
}
