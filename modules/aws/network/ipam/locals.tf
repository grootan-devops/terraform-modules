locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  operating_regions = length(var.operating_regions) > 0 ? var.operating_regions : toset([data.aws_region.current.region])

  scope_ids = merge(
    { for ipam in aws_vpc_ipam.this : "private" => ipam.private_default_scope_id },
    { for ipam in aws_vpc_ipam.this : "public" => ipam.public_default_scope_id },
    { for key, scope in aws_vpc_ipam_scope.this : key => scope.id },
  )

  pools = { for key, pool in var.pools : key => pool if pool != null }

  top_pools          = { for key, pool in local.pools : key => pool if pool.parent == null }
  second_level_pools = { for key, pool in local.pools : key => pool if pool.parent != null && contains(keys(local.top_pools), coalesce(pool.parent, "-")) }
  third_level_pools  = { for key, pool in local.pools : key => pool if pool.parent != null && contains(keys(local.second_level_pools), coalesce(pool.parent, "-")) }

  pool_roots = merge(
    { for key, pool in local.top_pools : key => key },
    { for key, pool in local.second_level_pools : key => pool.parent },
    { for key, pool in local.third_level_pools : key => local.second_level_pools[pool.parent].parent },
  )

  pool_locales = {
    for key in keys(local.pool_roots) : key => try(
      coalesce(local.pools[key].locale),
      coalesce(local.pools[local.pools[key].parent].locale),
      coalesce(local.pools[local.pools[local.pools[key].parent].parent].locale),
      null,
    )
  }

  pool_settings = {
    for key, root in local.pool_roots : key => {
      scope                 = coalesce(local.pools[root].scope, "private")
      address_family        = coalesce(local.pools[root].address_family, "ipv4")
      locale                = local.pool_locales[key]
      aws_service           = local.pools[root].scope == "public" && local.pool_locales[key] != null ? "ec2" : null
      publicly_advertisable = local.pools[root].publicly_advertisable ? true : null
    }
  }

  pool_ids = merge(
    { for key, pool in aws_vpc_ipam_pool.top : key => pool.id },
    { for key, pool in aws_vpc_ipam_pool.second : key => pool.id },
    { for key, pool in aws_vpc_ipam_pool.third : key => pool.id },
  )

  pool_arns = merge(
    { for key, pool in aws_vpc_ipam_pool.top : key => pool.arn },
    { for key, pool in aws_vpc_ipam_pool.second : key => pool.arn },
    { for key, pool in aws_vpc_ipam_pool.third : key => pool.arn },
  )

  provisioned_ranges = merge(
    { for range in local.pool_ranges : "${range.pool}/${range.cidr}" => { pool = range.pool, cidr = range.cidr, netmask_length = null } },
    { for key, pool in local.pools : "${key}/amazon" => { pool = key, cidr = null, netmask_length = pool.amazon_netmask_length } if pool.amazon_netmask_length != null },
  )

  pool_ranges = flatten([
    for key, pool in local.pools : [
      for cidr in pool.cidrs : {
        pool    = key
        label   = "${key} ${cidr}"
        inside  = coalesce(pool.parent, "scope/${coalesce(pool.scope, "private")}")
        cidr    = cidr
        address = split("/", cidr)[0]
        prefix  = try(tonumber(split("/", cidr)[1]), null)
      } if cidr != null
    ]
  ])

  reservation_ranges = [
    for key, reservation in var.reservations : {
      pool    = reservation.pool
      label   = "${key} ${reservation.cidr}"
      inside  = reservation.pool
      cidr    = reservation.cidr
      address = split("/", reservation.cidr)[0]
      prefix  = try(tonumber(split("/", reservation.cidr)[1]), null)
    } if try(reservation.pool != null && reservation.cidr != null, false)
  ]

  overlapping_pools = flatten([
    for index, first in local.pool_ranges : [
      for second in slice(local.pool_ranges, index + 1, length(local.pool_ranges)) : "${first.label} and ${second.label}"
      if first.inside == second.inside && try(cidrhost("${first.address}/${min(first.prefix, second.prefix)}", 0) == cidrhost("${second.address}/${min(first.prefix, second.prefix)}", 0), false)
    ]
  ])

  overlapping_reservations = flatten([
    for index, first in local.reservation_ranges : [
      for second in concat(slice(local.reservation_ranges, index + 1, length(local.reservation_ranges)), local.pool_ranges) : "${first.label} and ${second.label}"
      if first.inside == second.inside && try(cidrhost("${first.address}/${min(first.prefix, second.prefix)}", 0) == cidrhost("${second.address}/${min(first.prefix, second.prefix)}", 0), false)
    ]
  ])

  pools_outside_parent = [
    for range in local.pool_ranges : "${range.label} in ${range.inside}"
    if contains(keys(local.pools), range.inside) &&
    !(try(length(local.pools[range.inside].cidrs) == 0, false) && try(local.pool_settings[range.inside].scope == "public", false)) &&
    !anytrue([
      for cidr in try(local.pools[range.inside].cidrs, []) :
      try(tonumber(split("/", cidr)[1]) <= range.prefix && cidrhost("${range.address}/${split("/", cidr)[1]}", 0) == cidrhost(cidr, 0), false)
    ])
  ]

  reservations_outside_pool = [
    for range in local.reservation_ranges : "${range.label} in ${range.inside}"
    if contains(keys(local.pools), range.inside) &&
    !anytrue([
      for cidr in try(local.pools[range.inside].cidrs, []) :
      try(tonumber(split("/", cidr)[1]) <= range.prefix && cidrhost("${range.address}/${split("/", cidr)[1]}", 0) == cidrhost(cidr, 0), false)
    ])
  ]

  plan_errors = concat(
    [for key in setsubtract(keys(local.pools), keys(local.pool_roots)) : "pools[\"${key}\"] is deeper than three levels, or part of a circle."],
    [for key, pool in local.pools : "pools[\"${key}\"].locale must be ${local.pool_locales[pool.parent]}, the locale of its parent." if try(local.pool_locales[pool.parent] != null && local.pool_locales[key] != local.pool_locales[pool.parent], false)],
    [for range in local.pool_ranges : "pools[\"${range.pool}\"].cidrs has ${range.cidr}, which is not ${local.pool_settings[range.pool].address_family}, the address_family of its top pool." if try(strcontains(range.cidr, ":") != (local.pool_settings[range.pool].address_family == "ipv6"), false)],
    [for range in local.pool_ranges : "pools[\"${range.pool}\"].cidrs has ${range.cidr}. A private IPv6 range starts with fd, unless allow_private_ipv6_gua = true." if try(local.pool_settings[range.pool].scope != "public" && strcontains(range.cidr, ":") && !startswith(range.cidr, "fd") && !var.allow_private_ipv6_gua, false)],
    [for text in local.pools_outside_parent : "pools: ${text} is outside the cidrs of that parent."],
    [for text in local.overlapping_pools : "pools: ${text} overlap."],
    [for text in local.reservations_outside_pool : "reservations: ${text} is outside the cidrs of that pool."],
    [for text in local.overlapping_reservations : "reservations: ${text} overlap."],
    [for key, pool in local.pools : "pools[\"${key}\"].allocation_rules has a netmask length above 32, but the pool is ipv4." if try(local.pool_settings[key].address_family == "ipv4" && max(0, compact([pool.allocation_rules.min_netmask_length, pool.allocation_rules.default_netmask_length, pool.allocation_rules.max_netmask_length])...) > 32, false)],
    [for key, pool in local.pools : "pools[\"${key}\"].allocation_rules.auto_import needs a locale." if try(pool.allocation_rules.auto_import && local.pool_locales[key] == null, false)],
    [for key, settings in local.pool_settings : "pools[\"${key}\"] has private IPv4 addresses, which need tier = \"advanced\". That plan is paid." if var.tier != "advanced" && settings.scope != "public" && settings.address_family == "ipv4"],
  )

  watched_scopes = var.tier == "advanced" ? concat(["private"], keys(var.scopes)) : []

  alarm_keys = concat(
    ["unused_public_ips"],
    flatten([for key in local.watched_scopes : ["${key}_overlaps", "${key}_noncompliant", "${key}_subnet_usage"]]),
    [for key in keys(local.pools) : "${key}_space_low"],
  )

  possible_alarms = merge(
    {
      for ipam in aws_vpc_ipam.this : "unused_public_ips" => {
        problem   = "A Region has too many Elastic IP addresses that nothing uses, and AWS charges for each. Look at Public IP insights in the IPAM console and release them."
        query     = "SELECT MAX(UnassociatedAmazonOwnedElasticIPs) FROM \"AWS/IPAM\" WHERE IpamId = '${ipam.id}'"
        operator  = "GreaterThanOrEqualToThreshold"
        threshold = null
      }
    },
    {
      for key in local.watched_scopes : "${key}_overlaps" => {
        problem   = "Networks in scope ${key} use the same addresses, so they cannot be connected. Find them under Resources in the IPAM console, by overlap status, and move or delete one of them."
        query     = "SELECT MAX(OverlappingResourceCidrs) FROM \"AWS/IPAM\" WHERE ScopeID = '${local.scope_ids[key]}'"
        operator  = "GreaterThanOrEqualToThreshold"
        threshold = 1
      } if var.enabled
    },
    {
      for key in local.watched_scopes : "${key}_noncompliant" => {
        problem   = "A network in scope ${key} breaks the allocation_rules of its pool. Find it under Resources in the IPAM console, by compliance status, and fix its tags, size or Region."
        query     = "SELECT MAX(NoncompliantResourceCidrs) FROM \"AWS/IPAM\" WHERE ScopeID = '${local.scope_ids[key]}'"
        operator  = "GreaterThanOrEqualToThreshold"
        threshold = 1
      } if var.enabled
    },
    {
      for key in local.watched_scopes : "${key}_subnet_usage" => {
        problem   = "A subnet in scope ${key} is running out of addresses. Find it under Resources in the IPAM console, by IP usage, and add a subnet."
        query     = "SELECT MAX(SubnetIPUsage) FROM \"AWS/IPAM\" WHERE ScopeID = '${local.scope_ids[key]}'"
        operator  = "GreaterThanOrEqualToThreshold"
        threshold = 0.8
      } if var.enabled
    },
    {
      for key, id in local.pool_ids : "${key}_space_low" => {
        problem   = "Pool ${key} has little free space left. Add a range to its cidrs, or remove networks that nobody uses."
        query     = "SELECT MIN(PercentAvailable) FROM \"AWS/IPAM\" WHERE PoolID = '${id}'"
        operator  = "LessThanOrEqualToThreshold"
        threshold = contains([for pool in values(local.pools) : coalesce(pool.parent, "-")], key) ? null : 20
      }
    },
  )

  alarms = {
    for key, alarm in local.possible_alarms : key => {
      description         = "${alarm.problem} Threshold: ${lookup(var.alarms.thresholds, key, alarm.threshold)}."
      comparison_operator = alarm.operator
      threshold           = lookup(var.alarms.thresholds, key, alarm.threshold)
      evaluation_periods  = 1
      datapoints_to_alarm = 1
      treat_missing_data  = "ignore"
      metric_queries      = { q1 = { expression = alarm.query, period = 3600, return_data = true } }
    } if var.alarms.create && !contains(var.alarms.disabled, key) && (alarm.threshold != null || contains(keys(var.alarms.thresholds), key))
  }
}
