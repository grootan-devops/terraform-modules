variable "application" {
  description = "First part of the name <application>-<environment>-<name>."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_.-]+$", var.application))
    error_message = "application must be non-empty and contain only letters, digits and _ . -. Got \"${var.application}\"."
  }
}

variable "environment" {
  description = "Environment label: sandbox, dev, test, qa, uat, staging, preprod or prod. No default depends on it."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["sandbox", "dev", "test", "qa", "uat", "staging", "preprod", "prod"], var.environment)
    error_message = "environment must be sandbox, dev, test, qa, uat, staging, preprod or prod. Got \"${var.environment}\"."
  }
}

variable "name" {
  description = "Last part of the name <application>-<environment>-<name>. The VPC, the subnets and everything else in the module start with it."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_.-]+$", var.name))
    error_message = "name must be non-empty and contain only letters, digits and _ . -. Got \"${var.name}\"."
  }

  validation {
    condition     = length(var.application) + length(var.environment) + length(var.name) + 2 <= 191
    error_message = "The rendered name <application>-<environment>-<name> must be at most 191 characters, which leaves room for the tier and the zone in the Name tag. Got ${length(var.application) + length(var.environment) + length(var.name) + 2}."
  }
}

variable "tags" {
  description = "Additional tags. At most 46. The governance tags Application, Environment, Name and ManagedBy always win."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(var.tags) <= 46
    error_message = "tags allows at most 46 entries (AWS takes 50 tags and the 4 governance tags use the rest). Got ${length(var.tags)}."
  }

  validation {
    condition     = alltrue([for key, value in var.tags : can(regex("^[a-zA-Z0-9 +=._:/@-]{1,128}$", key)) && try(length(value) <= 256, false)])
    error_message = "tags keys must be 1 to 128 letters, digits, spaces and + = . _ : / @ -, and values at most 256 characters. Invalid keys: ${join(", ", [for key, value in var.tags : key if !(can(regex("^[a-zA-Z0-9 +=._:/@-]{1,128}$", key)) && try(length(value) <= 256, false))])}."
  }

  validation {
    condition     = alltrue([for key in keys(var.tags) : !startswith(lower(key), "aws:")])
    error_message = "tags keys must not start with aws: in any case (reserved by AWS). Invalid: ${join(", ", [for key in keys(var.tags) : key if startswith(lower(key), "aws:")])}."
  }
}

variable "cidr_block" {
  description = "Main IPv4 range of the VPC, /16 to /28, such as 10.20.0.0/16. Changing it replaces the VPC and everything in it."
  type        = string
  nullable    = false

  validation {
    condition     = try(can(cidrnetmask(var.cidr_block)) && cidrhost(var.cidr_block, 0) == split("/", var.cidr_block)[0] && tonumber(split("/", var.cidr_block)[1]) >= 16 && tonumber(split("/", var.cidr_block)[1]) <= 28, false)
    error_message = "cidr_block must be an IPv4 range from /16 to /28 that starts at its first address, such as 10.20.0.0/16. Got \"${var.cidr_block}\"."
  }

  validation {
    condition     = !can(regex("^(0|127|22[4-9]|2[3-5][0-9])\\.|^169\\.254\\.", var.cidr_block))
    error_message = "cidr_block must not be in 0.0.0.0/8, 127.0.0.0/8, 169.254.0.0/16 or 224.0.0.0 and above, which AWS refuses. Got \"${var.cidr_block}\"."
  }
}

variable "secondary_cidr_blocks" {
  description = "More IPv4 ranges for the VPC, /16 to /28, such as 100.64.0.0/16 when the main range is full. AWS refuses 172.31.0.0/16, and 10.0.0.0/16 next to a cidr_block in 10.0.0.0/15. A range can be added later without a replacement. AWS allows 5 ranges for each VPC, and up to 50 on request."
  type        = list(string)
  default     = []
  nullable    = false

  validation {
    condition     = alltrue([for cidr in var.secondary_cidr_blocks : try(can(cidrnetmask(cidr)) && cidrhost(cidr, 0) == split("/", cidr)[0] && tonumber(split("/", cidr)[1]) >= 16 && tonumber(split("/", cidr)[1]) <= 28 && !can(regex("^(0|127|22[4-9]|2[3-5][0-9])\\.|^169\\.254\\.", cidr)), false)])
    error_message = "secondary_cidr_blocks must be IPv4 ranges from /16 to /28 that start at their first address, and not in 0.0.0.0/8, 127.0.0.0/8, 169.254.0.0/16 or 224.0.0.0 and above. Got: ${join(", ", [for cidr in var.secondary_cidr_blocks : coalesce(cidr, "null")])}."
  }

  validation {
    condition = alltrue(flatten([
      for ranges in [concat([var.cidr_block], var.secondary_cidr_blocks)] : [
        for index, first in ranges : [
          for second in slice(ranges, index + 1, length(ranges)) :
          try(cidrhost("${split("/", first)[0]}/${min(split("/", first)[1], split("/", second)[1])}", 0) != cidrhost("${split("/", second)[0]}/${min(split("/", first)[1], split("/", second)[1])}", 0), true)
        ]
      ]
    ]))
    error_message = "cidr_block and secondary_cidr_blocks must not overlap. Got: ${join(", ", [for cidr in concat([var.cidr_block], var.secondary_cidr_blocks) : coalesce(cidr, "null")])}."
  }

  validation {
    condition = alltrue(flatten([
      for cidr in var.secondary_cidr_blocks : [
        for family in ["10.0.0.0/8", "172.16.0.0/12", "192.168.0.0/16", "198.19.0.0/16"] :
        try(cidrhost("${split("/", cidr)[0]}/${split("/", family)[1]}", 0) != split("/", family)[0] || cidrhost("${split("/", var.cidr_block)[0]}/${split("/", family)[1]}", 0) == split("/", family)[0], true)
      ]
    ]))
    error_message = "secondary_cidr_blocks from 10.0.0.0/8, 172.16.0.0/12, 192.168.0.0/16 or 198.19.0.0/16 need a cidr_block from the same one. 100.64.0.0/10 always works. Got cidr_block ${var.cidr_block} and: ${join(", ", [for cidr in var.secondary_cidr_blocks : coalesce(cidr, "null")])}."
  }

  validation {
    condition     = !anytrue([for cidr in var.secondary_cidr_blocks : can(regex("^172\\.31\\.", cidr))])
    error_message = "secondary_cidr_blocks must not be in 172.31.0.0/16, which AWS refuses. Take another range of 172.16.0.0/12, or 100.64.0.0/16. Got: ${join(", ", [for cidr in var.secondary_cidr_blocks : coalesce(cidr, "null")])}."
  }

  validation {
    condition     = length([for cidr in var.secondary_cidr_blocks : cidr if can(regex("^10\\.0\\.", cidr))]) <= (can(regex("^10\\.[01]\\.", var.cidr_block)) ? 0 : 1)
    error_message = "secondary_cidr_blocks must not be in 10.0.0.0/16 when cidr_block is in 10.0.0.0/15, and only one of them can be in it. AWS refuses it. Take another range of 10.0.0.0/8, or 100.64.0.0/16. Got cidr_block ${var.cidr_block} and: ${join(", ", [for cidr in var.secondary_cidr_blocks : coalesce(cidr, "null")])}."
  }
}

variable "ipam" {
  description = "Takes the IPv4 ranges out of IPAM pools, so that IPAM records them and refuses a range that is in use. You still write the ranges by hand. pool_id is for cidr_block; changing it replaces the VPC. secondary_pool_id is for secondary_cidr_blocks. A pool of another account must be shared with security/ram."
  type = object({
    pool_id           = string
    secondary_pool_id = optional(string, null)
  })
  default = null

  validation {
    condition     = var.ipam == null || try(can(regex("^ipam-pool-[0-9a-f]+$", var.ipam.pool_id)) && (var.ipam.secondary_pool_id == null || can(regex("^ipam-pool-[0-9a-f]+$", var.ipam.secondary_pool_id))), false)
    error_message = "ipam.pool_id and ipam.secondary_pool_id must look like ipam-pool-0123456789abcdef0. Got \"${try(coalesce(var.ipam.pool_id, "null"), "null")}\" and \"${try(coalesce(var.ipam.secondary_pool_id, "null"), "null")}\"."
  }
}

variable "ipv6" {
  description = "IPv6 for the VPC, off by default. enabled = true takes a /56 from Amazon. For an own range, set ipam_pool_id and cidr_block. Each tier then needs ipv6_subnet_numbers. egress_only_gateway = false leaves out the free gateway that gives private tiers outbound IPv6."
  type = object({
    enabled             = optional(bool, false)
    ipam_pool_id        = optional(string, null)
    cidr_block          = optional(string, null)
    egress_only_gateway = optional(bool, true)
  })
  default  = {}
  nullable = false

  validation {
    condition     = (var.ipv6.ipam_pool_id == null) == (var.ipv6.cidr_block == null)
    error_message = "ipv6.ipam_pool_id and ipv6.cidr_block belong together. Set both for an own range, or none for a range from Amazon. Got \"${coalesce(var.ipv6.ipam_pool_id, "null")}\" and \"${coalesce(var.ipv6.cidr_block, "null")}\"."
  }

  validation {
    condition     = var.ipv6.enabled || (var.ipv6.ipam_pool_id == null && var.ipv6.cidr_block == null)
    error_message = "ipv6.ipam_pool_id and ipv6.cidr_block need ipv6.enabled = true."
  }

  validation {
    condition     = var.ipv6.ipam_pool_id == null || can(regex("^ipam-pool-[0-9a-f]+$", var.ipv6.ipam_pool_id))
    error_message = "ipv6.ipam_pool_id must look like ipam-pool-0123456789abcdef0. Got \"${coalesce(var.ipv6.ipam_pool_id, "null")}\"."
  }

  validation {
    condition     = var.ipv6.cidr_block == null || try(strcontains(var.ipv6.cidr_block, ":") && can(cidrhost(var.ipv6.cidr_block, 0)) && contains(["44", "48", "52", "56", "60"], split("/", var.ipv6.cidr_block)[1]), false)
    error_message = "ipv6.cidr_block must be an IPv6 range with /44, /48, /52, /56 or /60. Got \"${coalesce(var.ipv6.cidr_block, "null")}\"."
  }
}

variable "subnets" {
  description = "The tiers of the VPC, by a name that you choose. type: public has a route to the internet gateway, private goes out through nat, isolated has no internet. cidr_blocks: zone name to IPv4 range, every range by hand. ipv6_subnet_numbers: zone name to the number of the /64 inside the IPv6 range. assign_public_ipv4 and assign_ipv6 give new instances an address by themselves. resource_name_dns = true gives new instances a private DNS name from their ID instead of their IPv4 address, with an AAAA record too when the tier has IPv6. route_table_per_zone makes one route table for each zone, for a firewall. cidr_reservations keeps addresses free. tags go on the subnets. Changing a tier name, a zone or a range replaces that subnet and no other."
  type = map(object({
    type                 = string
    cidr_blocks          = map(string)
    ipv6_subnet_numbers  = optional(map(number), {})
    assign_public_ipv4   = optional(bool, false)
    assign_ipv6          = optional(bool, false)
    resource_name_dns    = optional(bool, false)
    route_table_per_zone = optional(bool, false)
    cidr_reservations = optional(map(object({
      zone        = string
      cidr_block  = string
      type        = optional(string, "prefix")
      description = optional(string, null)
    })), {})
    tags = optional(map(string), {})
  }))
  nullable = false

  validation {
    condition     = length(var.subnets) > 0 && alltrue([for tier in keys(var.subnets) : can(regex("^[a-z][a-z0-9-]{0,31}$", tier))])
    error_message = "subnets needs at least one tier. A tier name starts with a lowercase letter and has only lowercase letters, digits and -, at most 32. Invalid: ${join(", ", [for tier in keys(var.subnets) : tier if !can(regex("^[a-z][a-z0-9-]{0,31}$", tier))])}."
  }

  validation {
    condition     = alltrue([for subnet in values(var.subnets) : try(length(subnet.cidr_blocks) > 0 && alltrue([for cidr in values(subnet.cidr_blocks) : cidr != null]), false)])
    error_message = "subnets[*].cidr_blocks needs at least one zone, and no null values. Invalid tiers: ${join(", ", [for tier, subnet in var.subnets : tier if !try(length(subnet.cidr_blocks) > 0 && alltrue([for cidr in values(subnet.cidr_blocks) : cidr != null]), false)])}."
  }

  validation {
    condition     = alltrue([for subnet in values(var.subnets) : try(contains(["public", "private", "isolated"], subnet.type), false)])
    error_message = "subnets[*].type must be public, private or isolated. Invalid tiers: ${join(", ", [for tier, subnet in var.subnets : tier if !try(contains(["public", "private", "isolated"], subnet.type), false)])}."
  }

  validation {
    condition = alltrue(flatten([
      for subnet in values(var.subnets) : [
        for cidr in try(values(subnet.cidr_blocks), []) :
        try(can(cidrnetmask(cidr)) && cidrhost(cidr, 0) == split("/", cidr)[0] && tonumber(split("/", cidr)[1]) >= 16 && tonumber(split("/", cidr)[1]) <= 28, false)
      ]
    ]))
    error_message = "subnets[*].cidr_blocks must be IPv4 ranges from /16 to /28 that start at their first address. Invalid: ${join(", ", flatten([
      for tier, subnet in var.subnets : [
        for zone, cidr in try(subnet.cidr_blocks, {}) : "${tier}/${zone} ${coalesce(cidr, "null")}"
        if !try(can(cidrnetmask(cidr)) && cidrhost(cidr, 0) == split("/", cidr)[0] && tonumber(split("/", cidr)[1]) >= 16 && tonumber(split("/", cidr)[1]) <= 28, false)
      ]
    ]))}."
  }

  validation {
    condition = alltrue(flatten([
      for subnet in values(var.subnets) : [
        for cidr in try(values(subnet.cidr_blocks), []) : try(anytrue([
          for range in concat([var.cidr_block], var.secondary_cidr_blocks) :
          tonumber(split("/", cidr)[1]) >= tonumber(split("/", range)[1]) && cidrhost("${split("/", cidr)[0]}/${split("/", range)[1]}", 0) == cidrhost(range, 0)
        ]), true)
      ]
    ]))
    error_message = "subnets[*].cidr_blocks must be inside cidr_block or one of secondary_cidr_blocks (${join(", ", [for cidr in concat([var.cidr_block], var.secondary_cidr_blocks) : coalesce(cidr, "null")])}). Outside: ${join(", ", flatten([
      for tier, subnet in var.subnets : [
        for zone, cidr in try(subnet.cidr_blocks, {}) : "${tier}/${zone} ${coalesce(cidr, "null")}"
        if !try(anytrue([
          for range in concat([var.cidr_block], var.secondary_cidr_blocks) :
          tonumber(split("/", cidr)[1]) >= tonumber(split("/", range)[1]) && cidrhost("${split("/", cidr)[0]}/${split("/", range)[1]}", 0) == cidrhost(range, 0)
        ]), true)
      ]
    ]))}."
  }

  validation {
    condition = alltrue(flatten([
      for ranges in [flatten([for subnet in values(var.subnets) : try(values(subnet.cidr_blocks), [])])] : [
        for index, first in ranges : [
          for second in slice(ranges, index + 1, length(ranges)) :
          try(cidrhost("${split("/", first)[0]}/${min(split("/", first)[1], split("/", second)[1])}", 0) != cidrhost("${split("/", second)[0]}/${min(split("/", first)[1], split("/", second)[1])}", 0), true)
        ]
      ]
    ]))
    error_message = "subnets[*].cidr_blocks must not overlap. Overlaps: ${join("; ", flatten([
      for ranges in [flatten([for tier, subnet in var.subnets : [for zone, cidr in try(subnet.cidr_blocks, {}) : { name = "${tier}/${zone}", cidr = cidr }]])] : [
        for index, first in ranges : [
          for second in slice(ranges, index + 1, length(ranges)) : "${first.name} ${first.cidr} and ${second.name} ${second.cidr}"
          if !try(cidrhost("${split("/", first.cidr)[0]}/${min(split("/", first.cidr)[1], split("/", second.cidr)[1])}", 0) != cidrhost("${split("/", second.cidr)[0]}/${min(split("/", first.cidr)[1], split("/", second.cidr)[1])}", 0), true)
        ]
      ]
    ]))}."
  }

  validation {
    condition     = alltrue([for subnet in values(var.subnets) : try(length(subnet.ipv6_subnet_numbers) == 0 || (var.ipv6.enabled && keys(subnet.ipv6_subnet_numbers) == keys(subnet.cidr_blocks)), true)])
    error_message = "subnets[*].ipv6_subnet_numbers needs ipv6.enabled = true and the same zones as cidr_blocks. Invalid tiers: ${join(", ", [for tier, subnet in var.subnets : tier if !try(length(subnet.ipv6_subnet_numbers) == 0 || (var.ipv6.enabled && keys(subnet.ipv6_subnet_numbers) == keys(subnet.cidr_blocks)), true)])}."
  }

  validation {
    condition = alltrue([
      for numbers in [flatten([for subnet in values(var.subnets) : try(values(subnet.ipv6_subnet_numbers), [])])] :
      length(distinct(numbers)) == length(numbers) && alltrue([
        for number in numbers : try(number >= 0 && floor(number) == number && number < pow(2, 64 - try(tonumber(split("/", var.ipv6.cidr_block)[1]), 56)), false)
      ])
    ])
    error_message = "subnets[*].ipv6_subnet_numbers must be whole numbers from 0 to ${pow(2, 64 - try(tonumber(split("/", var.ipv6.cidr_block)[1]), 56)) - 1}, each used once in the VPC. Got: ${join(", ", flatten([for tier, subnet in var.subnets : [for zone, number in try(subnet.ipv6_subnet_numbers, {}) : "${tier}/${zone} ${try(coalesce(tostring(number), "null"), "null")}"]]))}."
  }

  validation {
    condition     = alltrue([for subnet in values(var.subnets) : try((!subnet.assign_public_ipv4 || subnet.type == "public") && (!subnet.assign_ipv6 || length(subnet.ipv6_subnet_numbers) > 0), true)])
    error_message = "subnets[*].assign_public_ipv4 needs type public, and assign_ipv6 needs ipv6_subnet_numbers. Invalid tiers: ${join(", ", [for tier, subnet in var.subnets : tier if !try((!subnet.assign_public_ipv4 || subnet.type == "public") && (!subnet.assign_ipv6 || length(subnet.ipv6_subnet_numbers) > 0), true)])}."
  }

  validation {
    condition = alltrue([
      for names in [flatten([for tier, subnet in var.subnets : try(subnet.route_table_per_zone ? [for zone in keys(subnet.cidr_blocks) : "${tier}-${zone}"] : [tier], [])])] :
      length(distinct(names)) == length(names)
    ])
    error_message = "Two route tables would get the same key. Rename the tier that is named like <tier>-<zone> of a tier with route_table_per_zone = true."
  }

  validation {
    condition = alltrue(flatten([
      for subnet in values(var.subnets) : [
        for key, reservation in try(subnet.cidr_reservations, {}) : try(
          can(regex("^[a-z][a-z0-9-]{0,31}$", key))
          && contains(["prefix", "explicit"], reservation.type)
          && can(cidrnetmask(reservation.cidr_block))
          && cidrhost(reservation.cidr_block, 0) == split("/", reservation.cidr_block)[0]
          && tonumber(split("/", reservation.cidr_block)[1]) >= tonumber(split("/", subnet.cidr_blocks[reservation.zone])[1])
          && cidrhost("${split("/", reservation.cidr_block)[0]}/${split("/", subnet.cidr_blocks[reservation.zone])[1]}", 0) == cidrhost(subnet.cidr_blocks[reservation.zone], 0),
          false,
        )
      ]
    ]))
    error_message = "subnets[*].cidr_reservations need a zone of the tier, an IPv4 cidr_block inside the subnet of that zone, and type prefix or explicit. Keys have lowercase letters, digits and -, at most 32. Got: ${join(", ", flatten([for tier, subnet in var.subnets : [for key, reservation in try(subnet.cidr_reservations, {}) : "${tier}/${key} ${try(coalesce(reservation.cidr_block, "null"), "null")}"]]))}."
  }

  validation {
    condition = alltrue(flatten([
      for ranges in [flatten([for subnet in values(var.subnets) : try(values(subnet.cidr_reservations)[*].cidr_block, [])])] : [
        for index, first in ranges : [
          for second in slice(ranges, index + 1, length(ranges)) :
          try(cidrhost("${split("/", first)[0]}/${min(split("/", first)[1], split("/", second)[1])}", 0) != cidrhost("${split("/", second)[0]}/${min(split("/", first)[1], split("/", second)[1])}", 0), true)
        ]
      ]
    ]))
    error_message = "subnets[*].cidr_reservations must not overlap. Got: ${join(", ", flatten([for tier, subnet in var.subnets : [for key, reservation in try(subnet.cidr_reservations, {}) : "${tier}/${key} ${try(coalesce(reservation.cidr_block, "null"), "null")}"]]))}."
  }

  validation {
    condition     = alltrue([for subnet in values(var.subnets) : try(length(merge(var.tags, subnet.tags)) <= 46 && alltrue([for key in keys(subnet.tags) : !startswith(lower(key), "aws:")]), true)])
    error_message = "subnets[*].tags and tags together allow at most 46 entries, and keys must not start with aws:. Invalid tiers: ${join(", ", [for tier, subnet in var.subnets : tier if !try(length(merge(var.tags, subnet.tags)) <= 46 && alltrue([for key in keys(subnet.tags) : !startswith(lower(key), "aws:")]), true)])}."
  }
}

variable "nat" {
  description = "Internet access for private tiers, off by default, always with fixed Elastic IPs. mode: none; regional, one gateway with addresses in every zone that has a private tier; single_zone, one gateway in zone, cheap, for dev. elastic_ips_per_zone: how many addresses the module creates in each zone. allocation_ids: zone name to the allocation IDs of your own addresses, and the module then creates none. zone is only for single_zone. public_tier is needed only when zone has more than one public tier. Changing mode replaces the gateway."
  type = object({
    mode                 = optional(string, "none")
    elastic_ips_per_zone = optional(number, 1)
    allocation_ids       = optional(map(list(string)), {})
    zone                 = optional(string, null)
    public_tier          = optional(string, null)
  })
  default  = {}
  nullable = false

  validation {
    condition     = contains(["none", "regional", "single_zone"], var.nat.mode)
    error_message = "nat.mode must be none, regional or single_zone. Got \"${var.nat.mode}\"."
  }

  validation {
    condition     = var.nat.mode == "none" || anytrue([for subnet in values(var.subnets) : try(subnet.type == "private", false)])
    error_message = "nat.mode ${var.nat.mode} needs at least one tier of type private in subnets. No other type uses the NAT gateway."
  }

  validation {
    condition     = (var.nat.mode == "single_zone") == (var.nat.zone != null) && (var.nat.mode == "single_zone" || var.nat.public_tier == null)
    error_message = "nat.zone is needed exactly when nat.mode is single_zone, and nat.public_tier works only there. Got mode \"${var.nat.mode}\", zone \"${coalesce(var.nat.zone, "null")}\" and public_tier \"${coalesce(var.nat.public_tier, "null")}\"."
  }

  validation {
    condition = var.nat.zone == null ? true : alltrue([
      for tiers in [[for tier, subnet in var.subnets : tier if try(subnet.type == "public" && contains(keys(subnet.cidr_blocks), var.nat.zone), false)]] :
      var.nat.public_tier == null ? length(tiers) == 1 : contains(tiers, var.nat.public_tier)
    ])
    error_message = "nat.zone must be a zone with a public tier, because the NAT gateway stands in a public subnet. With more than one public tier there, choose one with nat.public_tier. Got zone \"${coalesce(var.nat.zone, "null")}\", public_tier \"${coalesce(var.nat.public_tier, "null")}\", public tiers in the zone: ${var.nat.zone == null ? "none" : join(", ", [for tier, subnet in var.subnets : tier if try(subnet.type == "public" && contains(keys(subnet.cidr_blocks), var.nat.zone), false)])}."
  }

  validation {
    condition     = floor(var.nat.elastic_ips_per_zone) == var.nat.elastic_ips_per_zone && var.nat.elastic_ips_per_zone >= 1 && var.nat.elastic_ips_per_zone <= (var.nat.mode == "single_zone" ? 8 : 32)
    error_message = "nat.elastic_ips_per_zone must be a whole number from 1 to 32, or to 8 with single_zone. Got ${var.nat.elastic_ips_per_zone}."
  }

  validation {
    condition = length(var.nat.allocation_ids) == 0 ? true : (
      var.nat.elastic_ips_per_zone == 1 && toset(keys(var.nat.allocation_ids)) == toset(
        var.nat.mode == "none" ? [] : var.nat.mode == "single_zone" ? [coalesce(var.nat.zone, "null")] : flatten([for subnet in values(var.subnets) : try(subnet.type == "private" ? keys(subnet.cidr_blocks) : [], [])])
      )
    )
    error_message = "nat.allocation_ids must have exactly the zones of the NAT gateway: with regional every zone of a private tier, with single_zone only nat.zone. Leave elastic_ips_per_zone out. Got zones: ${join(", ", keys(var.nat.allocation_ids))}."
  }

  validation {
    condition = alltrue([
      for ids in values(var.nat.allocation_ids) : try(length(ids) >= 1 && length(ids) <= (var.nat.mode == "single_zone" ? 8 : 32) && alltrue([for id in ids : can(regex("^eipalloc-[0-9a-f]+$", id))]), false)
    ]) && length(distinct(flatten(values(var.nat.allocation_ids)))) == length(flatten(values(var.nat.allocation_ids)))
    error_message = "nat.allocation_ids needs 1 to 32 IDs for each zone (single_zone: 8) that look like eipalloc-0123456789abcdef0, each used once. Got: ${jsonencode(var.nat.allocation_ids)}."
  }
}

variable "network_acls" {
  description = "Your own firewall rules for the subnets of a tier, by tier name. A tier without an entry allows everything in and out, like AWS. ingress or egress holds exactly the rules of that direction; {} blocks everything; a direction that you leave out stays open. Rules have no memory: allow the answers too, mostly ports 1024 to 65535. protocol: tcp, udp, icmp, icmpv6 or all. to_port is from_port when left out."
  type = map(object({
    ingress = optional(map(object({
      rule_number     = number
      action          = optional(string, "allow")
      protocol        = optional(string, "tcp")
      cidr_block      = optional(string, null)
      ipv6_cidr_block = optional(string, null)
      from_port       = optional(number, null)
      to_port         = optional(number, null)
      icmp_type       = optional(number, null)
      icmp_code       = optional(number, null)
    })), null)
    egress = optional(map(object({
      rule_number     = number
      action          = optional(string, "allow")
      protocol        = optional(string, "tcp")
      cidr_block      = optional(string, null)
      ipv6_cidr_block = optional(string, null)
      from_port       = optional(number, null)
      to_port         = optional(number, null)
      icmp_type       = optional(number, null)
      icmp_code       = optional(number, null)
    })), null)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for tier, acl in var.network_acls : acl != null && contains(keys(var.subnets), tier)])
    error_message = "network_acls keys must be tiers of subnets (${join(", ", keys(var.subnets))}), and entries must not be null. Invalid: ${join(", ", [for tier, acl in var.network_acls : tier if !(acl != null && contains(keys(var.subnets), tier))])}."
  }

  validation {
    condition = alltrue(flatten([
      for acl in values(var.network_acls) : [
        for rules in [try(values(acl.ingress), []), try(values(acl.egress), [])] : [
          length(distinct(rules[*].rule_number)) == length(rules),
          [for rule in rules : try(rule.rule_number >= 1 && rule.rule_number <= 32766 && floor(rule.rule_number) == rule.rule_number, false)],
        ]
      ]
    ]))
    error_message = "network_acls rule_number must be a whole number from 1 to 32766, and different for each rule of a direction. Got: ${join(", ", flatten([for tier, acl in var.network_acls : [for direction, rules in { ingress = try(acl.ingress, null), egress = try(acl.egress, null) } : [for key, rule in rules == null ? {} : rules : "${tier}/${direction}/${key} ${try(coalesce(tostring(rule.rule_number), "null"), "null")}"]]]))}."
  }

  validation {
    condition = alltrue(flatten([
      for acl in values(var.network_acls) : [
        for rule in concat(try(values(acl.ingress), []), try(values(acl.egress), [])) : try(
          contains(["allow", "deny"], rule.action)
          && (rule.cidr_block == null) != (rule.ipv6_cidr_block == null)
          && (rule.cidr_block == null ? true : can(cidrnetmask(rule.cidr_block)) && cidrhost(rule.cidr_block, 0) == split("/", rule.cidr_block)[0])
          && (rule.ipv6_cidr_block == null ? true : strcontains(rule.ipv6_cidr_block, ":") && can(cidrhost(rule.ipv6_cidr_block, 0))),
          false,
        )
      ]
    ]))
    error_message = "network_acls rules need action allow or deny, and exactly one of cidr_block (IPv4) and ipv6_cidr_block, which starts at its first address. Got: ${join(", ", flatten([for tier, acl in var.network_acls : [for direction, rules in { ingress = try(acl.ingress, null), egress = try(acl.egress, null) } : [for key, rule in rules == null ? {} : rules : "${tier}/${direction}/${key} ${try(coalesce(rule.action, "null"), "null")} ${try(coalesce(rule.cidr_block, rule.ipv6_cidr_block), "null")}"]]]))}."
  }

  validation {
    condition = alltrue(flatten([
      for acl in values(var.network_acls) : [
        for rule in concat(try(values(acl.ingress), []), try(values(acl.egress), [])) : try(
          contains(["tcp", "udp"], rule.protocol)
          ? rule.from_port >= 0 && coalesce(rule.to_port, rule.from_port) >= rule.from_port && coalesce(rule.to_port, rule.from_port) <= 65535 && rule.icmp_type == null && rule.icmp_code == null
          : contains(["icmp", "icmpv6", "all"], rule.protocol) && rule.from_port == null && rule.to_port == null && (rule.protocol != "all" || (rule.icmp_type == null && rule.icmp_code == null)) && (rule.icmp_code == null || rule.icmp_type != null) && (rule.protocol != "icmpv6" || rule.ipv6_cidr_block != null) && (rule.protocol != "icmp" || rule.cidr_block != null),
          false,
        )
      ]
    ]))
    error_message = "network_acls rules: tcp and udp need from_port from 0 to 65535, and to_port is not below it. icmp (with cidr_block) and icmpv6 (with ipv6_cidr_block) take icmp_type and icmp_code and no ports. all takes neither. Got: ${join(", ", flatten([for tier, acl in var.network_acls : [for direction, rules in { ingress = try(acl.ingress, null), egress = try(acl.egress, null) } : [for key, rule in rules == null ? {} : rules : "${tier}/${direction}/${key} ${try(coalesce(rule.protocol, "null"), "null")} ${try(coalesce(tostring(rule.from_port), "-"), "-")}:${try(coalesce(tostring(rule.to_port), "-"), "-")}"]]]))}."
  }
}

variable "gateway_endpoints" {
  description = "Free direct paths to S3, S3 Express (s3express, for storage/s3/express) and DynamoDB for every tier, off by default. They save NAT cost and also work for isolated tiers. policy is a JSON policy that limits what can be reached; its Principal must be \"*\", with a condition on aws:PrincipalArn. ip_address_type dualstack adds IPv6 and needs IPv6 in every tier. Switching one on or off can cut open connections to the service."
  type = object({
    s3 = optional(object({
      enabled         = optional(bool, false)
      policy          = optional(string, null)
      ip_address_type = optional(string, "ipv4")
    }), {})
    s3express = optional(object({
      enabled         = optional(bool, false)
      policy          = optional(string, null)
      ip_address_type = optional(string, "ipv4")
    }), {})
    dynamodb = optional(object({
      enabled         = optional(bool, false)
      policy          = optional(string, null)
      ip_address_type = optional(string, "ipv4")
    }), {})
  })
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for endpoint in values(var.gateway_endpoints) : endpoint.enabled || (endpoint.policy == null && endpoint.ip_address_type == "ipv4")])
    error_message = "gateway_endpoints policy and ip_address_type need enabled = true. Invalid: ${join(", ", [for service, endpoint in var.gateway_endpoints : service if !(endpoint.enabled || (endpoint.policy == null && endpoint.ip_address_type == "ipv4"))])}."
  }

  validation {
    condition = alltrue([
      for endpoint in values(var.gateway_endpoints) : endpoint.policy == null ? true :
      try(length(endpoint.policy) <= 20480 && length(flatten([jsondecode(endpoint.policy).Statement])) > 0 && alltrue([for statement in flatten([jsondecode(endpoint.policy).Statement]) : statement.Principal == "*"]), false)
    ])
    error_message = "gateway_endpoints policy must be a JSON policy of at most 20480 characters with Principal \"*\" in every statement. Name roles with a condition on aws:PrincipalArn. Invalid: ${join(", ", [for service, endpoint in var.gateway_endpoints : service if !(endpoint.policy == null ? true : try(length(endpoint.policy) <= 20480 && length(flatten([jsondecode(endpoint.policy).Statement])) > 0 && alltrue([for statement in flatten([jsondecode(endpoint.policy).Statement]) : statement.Principal == "*"]), false))])}."
  }

  validation {
    condition     = alltrue([for endpoint in values(var.gateway_endpoints) : endpoint.ip_address_type == "ipv4" || (endpoint.ip_address_type == "dualstack" && alltrue([for subnet in values(var.subnets) : try(length(subnet.ipv6_subnet_numbers) > 0, true)]))])
    error_message = "gateway_endpoints ip_address_type must be ipv4, or dualstack when every tier has ipv6_subnet_numbers. Got ${jsonencode({ for service, endpoint in var.gateway_endpoints : service => endpoint.ip_address_type })}."
  }
}

variable "flow_logs" {
  description = "Records of the traffic in the VPC. On by default, to a log group of this module that keeps them for 3 days. s3 and firehose are more destinations, also in another account; cloudwatch.enabled = false turns the log group off. s3.bucket_arn can end in a folder. firehose.cross_account.role_arn is the role in the account of the stream. log_format null is the AWS format. include_regional_nat_gateway adds a log of the regional NAT gateway itself. The module creates the roles unless you set cloudwatch.role. Every change replaces the flow log, with a short gap."
  type = object({
    traffic_type                 = optional(string, "ALL")
    max_aggregation_interval     = optional(number, 600)
    log_format                   = optional(string, null)
    include_regional_nat_gateway = optional(bool, true)
    cloudwatch = optional(object({
      enabled                  = optional(bool, true)
      retention_in_days        = optional(number, 3)
      role                     = optional(object({ arn = string }), null)
      managed_policy_arns      = optional(list(string), [])
      permissions_boundary_arn = optional(string, null)
    }), {})
    s3 = optional(object({
      bucket_arn                 = string
      file_format                = optional(string, "plain-text")
      hive_compatible_partitions = optional(bool, false)
      per_hour_partition         = optional(bool, false)
    }), null)
    firehose = optional(object({
      stream_arn = string
      cross_account = optional(object({
        role_arn = string
        role = optional(object({
          arn = string
        }), null)
        managed_policy_arns      = optional(list(string), [])
        permissions_boundary_arn = optional(string, null)
      }), null)
    }), null)
  })
  default  = {}
  nullable = false

  validation {
    condition     = contains(["ALL", "ACCEPT", "REJECT"], var.flow_logs.traffic_type)
    error_message = "flow_logs.traffic_type must be ALL, ACCEPT or REJECT. Got \"${var.flow_logs.traffic_type}\"."
  }

  validation {
    condition     = contains([60, 600], var.flow_logs.max_aggregation_interval)
    error_message = "flow_logs.max_aggregation_interval must be 60 or 600 seconds. Got ${var.flow_logs.max_aggregation_interval}."
  }

  validation {
    condition     = var.flow_logs.log_format == null || can(regex("^\\$\\{[a-z0-9-]+\\}( \\$\\{[a-z0-9-]+\\})*$", var.flow_logs.log_format))
    error_message = "flow_logs.log_format must be flow log field names in $ and braces with one space between them; the README has an example. Got \"${coalesce(var.flow_logs.log_format, "null")}\"."
  }

  validation {
    condition     = contains([0, 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, 3653], var.flow_logs.cloudwatch.retention_in_days)
    error_message = "flow_logs.cloudwatch.retention_in_days must be one of 0 (never expire), 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, 3653. Got ${var.flow_logs.cloudwatch.retention_in_days}."
  }

  validation {
    condition     = var.flow_logs.cloudwatch.role == null ? true : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/.+$", var.flow_logs.cloudwatch.role.arn)) && length(var.flow_logs.cloudwatch.managed_policy_arns) == 0 && var.flow_logs.cloudwatch.permissions_boundary_arn == null
    error_message = "flow_logs.cloudwatch.role.arn must be the ARN of an IAM role. managed_policy_arns and permissions_boundary_arn work only for the role that the module creates, so leave them out."
  }

  validation {
    condition     = var.flow_logs.s3 == null ? true : can(regex("^arn:aws[a-z-]*:s3:::[a-z0-9.-]{3,63}(/.*)?$", var.flow_logs.s3.bucket_arn)) && !can(regex("/AWSLogs(/|$)", var.flow_logs.s3.bucket_arn))
    error_message = "flow_logs.s3.bucket_arn must be the ARN of a bucket, with or without a folder. AWS reserves the folder name AWSLogs. Got \"${try(coalesce(var.flow_logs.s3.bucket_arn, "null"), "null")}\"."
  }

  validation {
    condition     = var.flow_logs.s3 == null ? true : contains(["plain-text", "parquet"], var.flow_logs.s3.file_format)
    error_message = "flow_logs.s3.file_format must be plain-text or parquet. Got \"${try(coalesce(var.flow_logs.s3.file_format, "null"), "null")}\"."
  }

  validation {
    condition     = var.flow_logs.firehose == null ? true : can(regex("^arn:aws[a-z-]*:firehose:[a-z0-9-]+:[0-9]{12}:deliverystream/.+$", var.flow_logs.firehose.stream_arn))
    error_message = "flow_logs.firehose.stream_arn must be the ARN of a Firehose stream. Got \"${try(coalesce(var.flow_logs.firehose.stream_arn, "null"), "null")}\"."
  }

  validation {
    condition     = try(var.flow_logs.firehose.cross_account.role == null, true) ? true : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/.+$", var.flow_logs.firehose.cross_account.role.arn)) && length(var.flow_logs.firehose.cross_account.managed_policy_arns) == 0 && var.flow_logs.firehose.cross_account.permissions_boundary_arn == null
    error_message = "flow_logs.firehose.cross_account.role.arn must be the ARN of an IAM role in this account, without managed_policy_arns and permissions_boundary_arn, which are for the role of the module. Got \"${try(var.flow_logs.firehose.cross_account.role.arn, "null")}\"."
  }

  validation {
    condition     = try(var.flow_logs.firehose.cross_account, null) == null ? true : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/(.+/)?AWSLogDeliveryFirehoseCrossAccountRole[^/]*$", var.flow_logs.firehose.cross_account.role_arn))
    error_message = "flow_logs.firehose.cross_account.role_arn must be the role in the account of the stream. AWS wants a name that starts with AWSLogDeliveryFirehoseCrossAccountRole. Got \"${try(coalesce(var.flow_logs.firehose.cross_account.role_arn, "null"), "null")}\"."
  }
}

variable "encryption" {
  description = "Encryption of the flow log group: customer_key uses kms_key_arn, aws_key uses a key that AWS owns. CloudWatch Logs always encrypts."
  type        = string
  default     = "customer_key"
  nullable    = false

  validation {
    condition     = contains(["customer_key", "aws_key"], var.encryption)
    error_message = "encryption must be customer_key or aws_key. Got \"${var.encryption}\"."
  }
}

variable "kms_key_arn" {
  description = "ARN of the KMS key for the flow log group. Needed while encryption is customer_key and flow_logs.cloudwatch is on. The key policy must allow CloudWatch Logs; see the README. Create it with security/kms."
  type        = string
  default     = null

  validation {
    condition     = var.kms_key_arn == null || can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/([0-9a-f-]{36}|mrk-[0-9a-f]{32})$", var.kms_key_arn))
    error_message = "kms_key_arn must be a KMS key ARN. Key IDs and aliases are not accepted. Got \"${coalesce(var.kms_key_arn, "null")}\"."
  }

  validation {
    condition     = var.kms_key_arn == null ? var.encryption == "aws_key" || !var.flow_logs.cloudwatch.enabled : var.encryption == "customer_key"
    error_message = "kms_key_arn is needed when encryption is customer_key and flow_logs.cloudwatch.enabled is true, and must be left out with aws_key. Got encryption \"${var.encryption}\", flow_logs.cloudwatch.enabled ${var.flow_logs.cloudwatch.enabled} and kms_key_arn \"${coalesce(var.kms_key_arn, "null")}\"."
  }
}

variable "dhcp_options" {
  description = "Own DNS and time settings for instances, off by default. domain_name is the search domain. domain_name_servers and ntp_servers take at most 4 addresses each. ipv6_address_preferred_lease_time is in seconds. Running instances take a change at their next renewal."
  type = object({
    domain_name                       = optional(string, null)
    domain_name_servers               = optional(list(string), ["AmazonProvidedDNS"])
    ntp_servers                       = optional(list(string), [])
    ipv6_address_preferred_lease_time = optional(number, null)
  })
  default = null

  validation {
    condition     = var.dhcp_options == null || try(length(var.dhcp_options.domain_name_servers) >= 1 && length(var.dhcp_options.domain_name_servers) <= 4 && length(var.dhcp_options.ntp_servers) <= 4, false)
    error_message = "dhcp_options needs 1 to 4 domain_name_servers and at most 4 ntp_servers. Got ${try(length(var.dhcp_options.domain_name_servers), 0)} and ${try(length(var.dhcp_options.ntp_servers), 0)}."
  }

  validation {
    condition     = try(var.dhcp_options.ipv6_address_preferred_lease_time, null) == null ? true : var.dhcp_options.ipv6_address_preferred_lease_time >= 140 && var.dhcp_options.ipv6_address_preferred_lease_time <= 2147483647
    error_message = "dhcp_options.ipv6_address_preferred_lease_time must be from 140 to 2147483647 seconds. Got ${try(coalesce(tostring(var.dhcp_options.ipv6_address_preferred_lease_time), "null"), "null")}."
  }
}

variable "encryption_control" {
  description = "Checks that traffic inside the VPC is encrypted, off by default. AWS charges each hour, also for monitor. mode monitor only reports. enforce blocks everything that is not encrypted, except exclusions: internet_gateway, nat_gateway, egress_only_internet_gateway, virtual_private_gateway, vpc_peering, lambda, vpc_lattice and elastic_file_system. A VPC that exists starts with monitor."
  type = object({
    mode       = optional(string, "monitor")
    exclusions = optional(set(string), [])
  })
  default = null

  validation {
    condition     = var.encryption_control == null || try(contains(["monitor", "enforce"], var.encryption_control.mode), false)
    error_message = "encryption_control.mode must be monitor or enforce. Got \"${try(coalesce(var.encryption_control.mode, "null"), "null")}\"."
  }

  validation {
    condition     = var.encryption_control == null || try(length(setsubtract(var.encryption_control.exclusions, ["internet_gateway", "nat_gateway", "egress_only_internet_gateway", "virtual_private_gateway", "vpc_peering", "lambda", "vpc_lattice", "elastic_file_system"])) == 0 && (var.encryption_control.mode == "enforce" || length(var.encryption_control.exclusions) == 0), false)
    error_message = "encryption_control.exclusions works only with mode enforce and takes internet_gateway, nat_gateway, egress_only_internet_gateway, virtual_private_gateway, vpc_peering, lambda, vpc_lattice and elastic_file_system. Got: ${try(join(", ", var.encryption_control.exclusions), "null")}."
  }

  validation {
    condition = try(var.encryption_control.mode, "monitor") != "enforce" ? true : length(setsubtract(concat(
      var.nat.mode != "none" || anytrue([for subnet in values(var.subnets) : try(subnet.type == "public", false)]) ? ["internet_gateway"] : [],
      var.nat.mode != "none" ? ["nat_gateway"] : [],
      var.ipv6.egress_only_gateway && anytrue([for subnet in values(var.subnets) : try(subnet.type == "private" && length(subnet.ipv6_subnet_numbers) > 0, false)]) ? ["egress_only_internet_gateway"] : [],
    ), var.encryption_control.exclusions)) == 0
    error_message = "encryption_control.mode enforce needs an exclusion for each gateway that this module creates: internet_gateway with a public tier or NAT, nat_gateway with NAT, egress_only_internet_gateway with IPv6 in a private tier. Got: ${try(join(", ", var.encryption_control.exclusions), "null")}."
  }
}

variable "block_public_access_exclusion" {
  description = "Lets this VPC use the internet in an account that blocks public access to VPCs, off by default. mode: allow-bidirectional, or allow-egress for outbound only. tiers limits it to the subnets of these tiers; empty means the whole VPC. Create it before the block is switched on in account-settings/ec2."
  type = object({
    mode  = string
    tiers = optional(set(string), [])
  })
  default = null

  validation {
    condition     = var.block_public_access_exclusion == null || try(contains(["allow-bidirectional", "allow-egress"], var.block_public_access_exclusion.mode), false)
    error_message = "block_public_access_exclusion.mode must be allow-bidirectional or allow-egress. Got \"${try(coalesce(var.block_public_access_exclusion.mode, "null"), "null")}\"."
  }

  validation {
    condition     = length(setsubtract(try(var.block_public_access_exclusion.tiers, []), keys(var.subnets))) == 0
    error_message = "block_public_access_exclusion.tiers must be tiers of subnets (${join(", ", keys(var.subnets))}). Got: ${try(join(", ", var.block_public_access_exclusion.tiers), "null")}."
  }
}

variable "alarms" {
  description = "CloudWatch alarms, off by default: set create = true. disabled skips kinds and thresholds changes them. Both use nat_port_errors, nat_packet_drops, nat_connections, nat_bytes_out, address_usage, peered_address_usage and flow_log_bytes. The nat kinds make one alarm for each zone of the NAT gateway. nat_connections, nat_bytes_out and flow_log_bytes exist only with a threshold."
  type = object({
    create        = optional(bool, false)
    sns_topic_arn = optional(string, null)
    disabled      = optional(set(string), [])
    thresholds    = optional(map(number), {})
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.alarms.sns_topic_arn == null || can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}(\\.fifo)?$", var.alarms.sns_topic_arn))
    error_message = "alarms.sns_topic_arn must be null or an SNS topic ARN. Got \"${coalesce(var.alarms.sns_topic_arn, "null")}\"."
  }

  validation {
    condition     = length(setsubtract(concat(tolist(var.alarms.disabled), keys(var.alarms.thresholds)), ["nat_port_errors", "nat_packet_drops", "nat_connections", "nat_bytes_out", "address_usage", "peered_address_usage", "flow_log_bytes"])) == 0
    error_message = "alarms.disabled and alarms.thresholds take nat_port_errors, nat_packet_drops, nat_connections, nat_bytes_out, address_usage, peered_address_usage and flow_log_bytes. Unknown: ${join(", ", setsubtract(concat(tolist(var.alarms.disabled), keys(var.alarms.thresholds)), ["nat_port_errors", "nat_packet_drops", "nat_connections", "nat_bytes_out", "address_usage", "peered_address_usage", "flow_log_bytes"]))}."
  }

  validation {
    condition     = alltrue([for value in values(var.alarms.thresholds) : try(value > 0, false)])
    error_message = "alarms.thresholds must be above 0. Invalid: ${join(", ", [for kind, value in var.alarms.thresholds : kind if !try(value > 0, false)])}."
  }
}
