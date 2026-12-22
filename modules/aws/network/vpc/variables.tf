variable "application" {
  description = "Application label. First part of the rendered name <application>-<environment>-<name> and the Application tag. Letters, digits, . _ - only; must not start with sg- (the endpoint security group name starts with it)."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9._-]+$", var.application))
    error_message = "application must be non-empty and contain only letters, digits and . _ -. Got \"${var.application}\"."
  }

  validation {
    condition     = !startswith(lower(var.application), "sg-")
    error_message = "application must not start with sg- (AWS rejects security group names that start with sg-, and the endpoint security group is named <application>-<environment>-<name>-endpoints). Got \"${var.application}\"."
  }
}

variable "environment" {
  description = "Environment label: dev, staging or prod. A label only; no default or setting depends on it."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "environment must be one of dev, staging or prod. Got \"${var.environment}\"."
  }
}

variable "name" {
  description = "Component name. Last part of the rendered name <application>-<environment>-<name>, which names the VPC and is the base of every sub-resource name. Letters, digits, . _ - only. The rendered name is at most 200 characters."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9._-]+$", var.name))
    error_message = "name must be non-empty and contain only letters, digits and . _ -. Got \"${var.name}\"."
  }

  validation {
    condition     = length("${var.application}-${var.environment}-${var.name}") <= 200
    error_message = "The rendered name <application>-<environment>-<name> is ${length("${var.application}-${var.environment}-${var.name}")} characters. Allowed: at most 200, so every sub-resource Name tag (rendered name plus a suffix) stays within the 256-character tag value limit."
  }
}

variable "tags" {
  description = "Additional tags for every taggable resource. At most 46 distinct keys counting the 4 governance tags; keys 1 to 128 characters and not starting with aws:; values at most 256 characters. Governance tags (Application, Environment, Name, ManagedBy) are merged last and win."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(setunion(keys(var.tags), ["Application", "Environment", "Name", "ManagedBy"])) <= 46
    error_message = "tags has ${length(setunion(keys(var.tags), ["Application", "Environment", "Name", "ManagedBy"]))} distinct keys with the 4 governance tags. Allowed: at most 46 (AWS allows 50 tags per resource; leave room for the stack's default_tags)."
  }

  validation {
    condition     = alltrue([for key, value in var.tags : length(key) >= 1 && length(key) <= 128 && length(value) <= 256 && !startswith(lower(key), "aws:")])
    error_message = "tags keys must be 1 to 128 characters and must not start with aws:; values at most 256 characters. Invalid keys: ${join(", ", [for key, value in var.tags : key if !(length(key) >= 1 && length(key) <= 128 && length(value) <= 256 && !startswith(lower(key), "aws:"))])}."
  }
}

variable "kms_key_arn" {
  description = "ARN of the customer managed KMS key that encrypts the flow log group (the module's only resource with encryption at rest). Required, even when logging.create = false. CloudWatch Logs takes the key ARN only: key/<36-character key ID> or key/mrk-<32 hex> for a multi-Region key; no key ID, no alias. The key must be symmetric (SYMMETRIC_DEFAULT, ENCRYPT_DECRYPT), enabled, customer managed and in the caller's account, Region and partition. Create the key with security/kms at the root of your stack and pass its arn."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/([0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}|mrk-[0-9a-f]{32})$", var.kms_key_arn))
    error_message = "kms_key_arn must be a KMS key ARN (arn:<partition>:kms:<region>:<account>:key/<key-id>, where <key-id> is a 36-character key ID or mrk-<32 hex>). Key IDs, aliases and AWS managed keys are not accepted. Got \"${var.kms_key_arn}\"."
  }
}

variable "permissions_boundary_arn" {
  description = "Optional IAM policy ARN set as the permissions boundary of the flow log role. null sets none."
  type        = string
  default     = null

  validation {
    condition     = var.permissions_boundary_arn == null ? true : can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", var.permissions_boundary_arn)) && length(var.permissions_boundary_arn) <= 2048
    error_message = "permissions_boundary_arn must be null or an IAM policy ARN (arn:<partition>:iam::<aws or account>:policy/<path><name>, at most 2,048 characters). Got \"${coalesce(var.permissions_boundary_arn, "null")}\"."
  }
}

variable "cidr_block" {
  description = "IPv4 CIDR block of the VPC, in network form (for example 10.0.0.0/16), prefix /16 to /28. ForceNew: a change replaces the VPC and everything in it."
  type        = string
  nullable    = false

  # V1
  validation {
    condition     = can(cidrnetmask(var.cidr_block)) && try(cidrhost(var.cidr_block, 0) == split("/", var.cidr_block)[0] && tonumber(split("/", var.cidr_block)[1]) >= 16 && tonumber(split("/", var.cidr_block)[1]) <= 28, false)
    error_message = "cidr_block must be an IPv4 CIDR in network form (the address equals the network address, for example 10.0.0.0/16, not 10.0.1.0/16) with a prefix from /16 to /28. Got \"${var.cidr_block}\"."
  }

  # V2: the re-masked network address (cidrhost on the address with the shorter prefix) stands in for cidrcontains.
  validation {
    condition = !can(cidrnetmask(var.cidr_block)) || alltrue([
      for reserved in ["0.0.0.0/8", "127.0.0.0/8", "169.254.0.0/16", "224.0.0.0/4"] :
      try(cidrhost("${split("/", var.cidr_block)[0]}/${min(tonumber(split("/", var.cidr_block)[1]), tonumber(split("/", reserved)[1]))}", 0) != cidrhost("${split("/", reserved)[0]}/${min(tonumber(split("/", var.cidr_block)[1]), tonumber(split("/", reserved)[1]))}", 0), true)
    ])
    error_message = "cidr_block ${var.cidr_block} overlaps a range AWS does not allow for a VPC: 0.0.0.0/8, 127.0.0.0/8, 169.254.0.0/16 or 224.0.0.0/4. Use an RFC 1918 range (10.0.0.0/8, 172.16.0.0/12, 192.168.0.0/16) or 100.64.0.0/10."
  }
}

variable "ha" {
  description = "Availability Zone spread. multi_az (default true) spreads every tier over az_count AZs (default 3; 1 when multi_az = false). availability_zone_names pins the AZs (in order; index 0 is the first); otherwise the first az_count names of the Region's sorted, opted-in AZ list are used. Changing the AZ list replaces subnets."
  type = object({
    multi_az                = optional(bool, true)
    az_count                = optional(number, null)
    availability_zone_names = optional(list(string), null)
  })
  default  = {}
  nullable = false

  # V4
  validation {
    condition = try(
      var.ha.multi_az
      ? (var.ha.az_count != null ? var.ha.az_count : (var.ha.availability_zone_names != null ? length(var.ha.availability_zone_names) : 3)) >= 2
      : (var.ha.az_count != null ? var.ha.az_count : (var.ha.availability_zone_names != null ? length(var.ha.availability_zone_names) : 1)) == 1,
      false
    ) && (var.ha.az_count == null ? true : floor(var.ha.az_count) == var.ha.az_count)
    error_message = "ha: multi_az = true needs at least 2 AZs and multi_az = false needs exactly 1 (az_count must be a whole number). Got multi_az = ${var.ha.multi_az}, az_count = ${var.ha.az_count == null ? "null" : var.ha.az_count}, availability_zone_names = ${jsonencode(var.ha.availability_zone_names)}."
  }

  # V5
  validation {
    condition = var.ha.availability_zone_names == null ? true : (
      length(var.ha.availability_zone_names) > 0 &&
      length(distinct(var.ha.availability_zone_names)) == length(var.ha.availability_zone_names) &&
      alltrue([for az in var.ha.availability_zone_names : can(regex("^[a-z]{2}(-[a-z]+)+-[0-9]+[a-z]$", az))]) &&
      (var.ha.az_count == null ? true : length(var.ha.availability_zone_names) == var.ha.az_count)
    )
    error_message = "ha.availability_zone_names must be non-empty, unique AZ names (for example us-east-1a), and its length must equal ha.az_count when both are set. Got ${jsonencode(var.ha.availability_zone_names)} with az_count = ${var.ha.az_count == null ? "null" : var.ha.az_count}."
  }
}

variable "subnets" {
  description = "Subnet tiers. Each tier (public, private, intra) is null (absent) or { cidrs, tags }: one CIDR per AZ in AZ order, each /16 to /28 inside cidr_block with no overlap; tags are extra tags for that tier's subnets. At least one tier is required."
  type = object({
    public = optional(object({
      cidrs = list(string)
      tags  = optional(map(string), {})
    }), null)
    private = optional(object({
      cidrs = list(string)
      tags  = optional(map(string), {})
    }), null)
    intra = optional(object({
      cidrs = list(string)
      tags  = optional(map(string), {})
    }), null)
  })
  nullable = false

  # V7
  validation {
    condition     = var.subnets.public != null || var.subnets.private != null || var.subnets.intra != null
    error_message = "subnets must define at least one tier: public, private or intra. Got none."
  }

  # V8: CIDR count equals the AZ count.
  validation {
    condition = alltrue([
      for tier in ["public", "private", "intra"] : var.subnets[tier] == null ? true : try(
        length(var.subnets[tier].cidrs) == (var.ha.az_count != null ? var.ha.az_count : (var.ha.availability_zone_names != null ? length(var.ha.availability_zone_names) : (var.ha.multi_az ? 3 : 1))),
        true
      )
    ])
    error_message = "Each subnets tier needs exactly one CIDR per AZ (${try(var.ha.az_count != null ? var.ha.az_count : (var.ha.availability_zone_names != null ? length(var.ha.availability_zone_names) : (var.ha.multi_az ? 3 : 1)), "?")} AZs from ha). Got: ${join(", ", [for tier in ["public", "private", "intra"] : "${tier} = ${try(length(var.subnets[tier].cidrs), 0)}" if var.subnets[tier] != null])}."
  }

  # V8: each CIDR is a valid IPv4 network /16 to /28.
  validation {
    condition = alltrue(flatten([
      for tier in ["public", "private", "intra"] : var.subnets[tier] == null ? [true] : [
        for cidr in coalesce(var.subnets[tier].cidrs, []) :
        can(cidrnetmask(cidr)) && try(cidrhost(cidr, 0) == split("/", cidr)[0] && tonumber(split("/", cidr)[1]) >= 16 && tonumber(split("/", cidr)[1]) <= 28, false)
      ]
    ]))
    error_message = "Subnet CIDRs must be IPv4 CIDRs in network form with a prefix from /16 to /28. Invalid: ${join(", ", flatten([for tier in ["public", "private", "intra"] : var.subnets[tier] == null ? [] : [for cidr in coalesce(var.subnets[tier].cidrs, []) : "${tier} ${cidr}" if !(can(cidrnetmask(cidr)) && try(cidrhost(cidr, 0) == split("/", cidr)[0] && tonumber(split("/", cidr)[1]) >= 16 && tonumber(split("/", cidr)[1]) <= 28, false))]]))}."
  }

  # V9: every subnet inside cidr_block. Containment: the subnet prefix is not shorter than the VPC's
  # and the subnet address re-masked to the VPC prefix equals the VPC network (cidrhost re-mask).
  validation {
    condition = !can(cidrnetmask(var.cidr_block)) || alltrue(flatten([
      for tier in ["public", "private", "intra"] : var.subnets[tier] == null ? [true] : [
        for cidr in coalesce(var.subnets[tier].cidrs, []) : !can(cidrnetmask(cidr)) || try(
          tonumber(split("/", cidr)[1]) >= tonumber(split("/", var.cidr_block)[1]) &&
          cidrhost("${split("/", cidr)[0]}/${split("/", var.cidr_block)[1]}", 0) == cidrhost(var.cidr_block, 0),
          false
        )
      ]
    ]))
    error_message = "Every subnet CIDR must lie inside cidr_block ${var.cidr_block}. Outside: ${join(", ", flatten([for tier in ["public", "private", "intra"] : var.subnets[tier] == null ? [] : [for cidr in coalesce(var.subnets[tier].cidrs, []) : "${tier} ${cidr}" if can(cidrnetmask(cidr)) && can(cidrnetmask(var.cidr_block)) && !try(tonumber(split("/", cidr)[1]) >= tonumber(split("/", var.cidr_block)[1]) && cidrhost("${split("/", cidr)[0]}/${split("/", var.cidr_block)[1]}", 0) == cidrhost(var.cidr_block, 0), false)]]))}."
  }

  # V9: no two subnet CIDRs overlap. Two CIDRs overlap when both re-masked to the shorter prefix give the same network.
  validation {
    condition = alltrue(flatten([
      for i, a in flatten([for tier in ["public", "private", "intra"] : var.subnets[tier] == null ? [] : coalesce(var.subnets[tier].cidrs, [])]) : [
        for j, b in flatten([for tier in ["public", "private", "intra"] : var.subnets[tier] == null ? [] : coalesce(var.subnets[tier].cidrs, [])]) :
        j <= i || !can(cidrnetmask(a)) || !can(cidrnetmask(b)) || try(
          cidrhost("${split("/", a)[0]}/${min(tonumber(split("/", a)[1]), tonumber(split("/", b)[1]))}", 0) != cidrhost("${split("/", b)[0]}/${min(tonumber(split("/", a)[1]), tonumber(split("/", b)[1]))}", 0),
          true
        )
      ]
    ]))
    error_message = "Subnet CIDRs must not overlap. Overlapping pairs: ${join(", ", flatten([
      for i, a in flatten([for tier in ["public", "private", "intra"] : var.subnets[tier] == null ? [] : coalesce(var.subnets[tier].cidrs, [])]) : [
        for j, b in flatten([for tier in ["public", "private", "intra"] : var.subnets[tier] == null ? [] : coalesce(var.subnets[tier].cidrs, [])]) :
        "${a} and ${b}" if j > i && can(cidrnetmask(a)) && can(cidrnetmask(b)) && !try(cidrhost("${split("/", a)[0]}/${min(tonumber(split("/", a)[1]), tonumber(split("/", b)[1]))}", 0) != cidrhost("${split("/", b)[0]}/${min(tonumber(split("/", a)[1]), tonumber(split("/", b)[1]))}", 0), true)
      ]
    ]))}."
  }

  # V10: tier tags, caller tags and the 4 governance tags hold at most 46 distinct keys, with the
  # same key and value rules as tags.
  validation {
    condition = alltrue([
      for tier in ["public", "private", "intra"] : var.subnets[tier] == null ? true : (
        length(setunion(keys(var.tags), keys(coalesce(var.subnets[tier].tags, {})), ["Application", "Environment", "Name", "ManagedBy"])) <= 46 &&
        alltrue([for key, value in coalesce(var.subnets[tier].tags, {}) : length(key) >= 1 && length(key) <= 128 && length(value) <= 256 && !startswith(lower(key), "aws:")])
      )
    ])
    error_message = "subnets.<tier>.tags with tags and the 4 governance tags must hold at most 46 distinct keys (AWS allows 50 tags per resource; leave room for the stack's default_tags), keys 1 to 128 characters not starting with aws:, values at most 256 characters. Offending tiers: ${join(", ", [for tier in ["public", "private", "intra"] : "${tier} (${length(setunion(keys(var.tags), keys(coalesce(var.subnets[tier].tags, {})), ["Application", "Environment", "Name", "ManagedBy"]))} keys)" if var.subnets[tier] != null && !(length(setunion(keys(var.tags), keys(coalesce(try(var.subnets[tier].tags, {}), {})), ["Application", "Environment", "Name", "ManagedBy"])) <= 46 && alltrue([for key, value in coalesce(try(var.subnets[tier].tags, {}), {}) : length(key) >= 1 && length(key) <= 128 && length(value) <= 256 && !startswith(lower(key), "aws:")]))])}."
  }
}

variable "ipv6" {
  description = "Opt-in IPv6, off by default; with enabled = false nothing changes. enabled = true adds an Amazon-provided /56 to the VPC, gives every subnet a /64 (cidrsubnet(<VPC /56>, 8, <tier offset> + <AZ index>), offsets public 0, private 64, intra 128) with assign_ipv6_address_on_creation = false, adds IPv6 network ACL defaults, and creates an egress-only internet gateway with a ::/0 route in every route table of egress_tiers. egress_tiers (default [\"private\"]) must be a non-empty set of defined tiers from private and intra. public is not allowed: public IPv6 is out of scope, so the public tier gets no IPv6 default route."
  type = object({
    enabled      = optional(bool, false)
    egress_tiers = optional(set(string), ["private"])
  })
  default  = {}
  nullable = false

  # V32
  validation {
    condition     = !var.ipv6.enabled || length(var.ipv6.egress_tiers) > 0
    error_message = "ipv6.egress_tiers must name at least one tier when ipv6.enabled = true (the egress-only internet gateway serves those route tables). Got []. Use [\"private\"], [\"intra\"] or both."
  }

  # V33
  validation {
    condition     = alltrue([for tier in var.ipv6.egress_tiers : contains(["private", "intra"], tier)])
    error_message = "ipv6.egress_tiers may contain only private and intra. public is not allowed (public IPv6 through the internet gateway is out of scope, and the public tier gets no IPv6 default route). Got ${jsonencode(var.ipv6.egress_tiers)}."
  }

  # V34
  validation {
    condition     = !var.ipv6.enabled || alltrue([for tier in var.ipv6.egress_tiers : try(var.subnets[tier] != null, false)])
    error_message = "ipv6.egress_tiers must name defined subnet tiers when ipv6.enabled = true. Got ${jsonencode(var.ipv6.egress_tiers)}; defined tiers: ${jsonencode([for tier in ["public", "private", "intra"] : tier if var.subnets[tier] != null])}."
  }
}

variable "nat" {
  description = "Outbound internet for the private tier. mode: regional (default; one regional NAT gateway that spans the AZs), per_az (one zonal NAT gateway per AZ in the public tier), single_az (one zonal NAT gateway in the first AZ's public subnet) or none. address_mode applies to regional only: auto (default; AWS manages EIPs and AZ expansion) or manual (one EIP per AZ). eip_allocation_ids maps an AZ name to an existing EIP allocation ID (eipalloc-...); AZs without one get a module-created EIP. Not allowed with regional auto."
  type = object({
    mode               = optional(string, "regional")
    address_mode       = optional(string, "auto")
    eip_allocation_ids = optional(map(string), {})
  })
  default  = {}
  nullable = false

  # V11
  validation {
    condition     = contains(["regional", "per_az", "single_az", "none"], var.nat.mode) && contains(["auto", "manual"], var.nat.address_mode)
    error_message = "nat.mode must be regional, per_az, single_az or none, and nat.address_mode must be auto or manual. Got mode = \"${var.nat.mode}\", address_mode = \"${var.nat.address_mode}\"."
  }

  # V12
  validation {
    condition = (
      contains(["per_az", "single_az"], var.nat.mode) ? var.subnets.public != null : true
      ) && (
      var.nat.mode != "none" ? var.subnets.private != null : true
    )
    error_message = "nat.mode = \"${var.nat.mode}\" needs ${contains(["per_az", "single_az"], var.nat.mode) ? "a public tier (zonal NAT gateways sit in public subnets) and " : ""}a private tier (NAT serves private subnets). Defined tiers: ${jsonencode([for tier in ["public", "private", "intra"] : tier if var.subnets[tier] != null])}. Set nat.mode = \"none\" or add the tier."
  }

  # V13
  validation {
    condition     = !(var.nat.mode == "regional" && var.nat.address_mode == "auto" && length(var.nat.eip_allocation_ids) > 0) && alltrue([for id in values(var.nat.eip_allocation_ids) : can(regex("^eipalloc-[0-9a-f]+$", id))])
    error_message = "nat.eip_allocation_ids must be empty with mode = regional and address_mode = auto (AWS manages the EIPs), and each value must match ^eipalloc-[0-9a-f]+$. Got mode = \"${var.nat.mode}\", address_mode = \"${var.nat.address_mode}\", eip_allocation_ids = ${jsonencode(var.nat.eip_allocation_ids)}."
  }
}

variable "routes" {
  description = "Extra routes per tier, keyed by a stable key (^[a-z0-9][a-z0-9_-]{0,63}$). Each route has exactly one destination (destination_cidr_block or destination_prefix_list_id) and exactly one target (nat_gateway_id, transit_gateway_id, vpc_peering_connection_id, gateway_id (a virtual private gateway, vgw-), network_interface_id, vpc_endpoint_id or core_network_arn). Private routes go into every private route table. 0.0.0.0/0 is rejected on public and, when NAT is on, on private (the module owns those default routes)."
  type = object({
    public = optional(map(object({
      destination_cidr_block     = optional(string)
      destination_prefix_list_id = optional(string)
      nat_gateway_id             = optional(string)
      transit_gateway_id         = optional(string)
      vpc_peering_connection_id  = optional(string)
      gateway_id                 = optional(string)
      network_interface_id       = optional(string)
      vpc_endpoint_id            = optional(string)
      core_network_arn           = optional(string)
    })), {})
    private = optional(map(object({
      destination_cidr_block     = optional(string)
      destination_prefix_list_id = optional(string)
      nat_gateway_id             = optional(string)
      transit_gateway_id         = optional(string)
      vpc_peering_connection_id  = optional(string)
      gateway_id                 = optional(string)
      network_interface_id       = optional(string)
      vpc_endpoint_id            = optional(string)
      core_network_arn           = optional(string)
    })), {})
    intra = optional(map(object({
      destination_cidr_block     = optional(string)
      destination_prefix_list_id = optional(string)
      nat_gateway_id             = optional(string)
      transit_gateway_id         = optional(string)
      vpc_peering_connection_id  = optional(string)
      gateway_id                 = optional(string)
      network_interface_id       = optional(string)
      vpc_endpoint_id            = optional(string)
      core_network_arn           = optional(string)
    })), {})
  })
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for tier in ["public", "private", "intra"] : length(var.routes[tier]) == 0 || var.subnets[tier] != null])
    error_message = "routes may only be set for defined subnet tiers. Routes set for undefined tiers: ${join(", ", [for tier in ["public", "private", "intra"] : tier if length(var.routes[tier]) > 0 && var.subnets[tier] == null])}."
  }

  validation {
    condition     = alltrue(flatten([for tier in ["public", "private", "intra"] : [for key in keys(var.routes[tier]) : can(regex("^[a-z0-9][a-z0-9_-]{0,63}$", key))]]))
    error_message = "routes keys must match ^[a-z0-9][a-z0-9_-]{0,63}$. Invalid: ${join(", ", flatten([for tier in ["public", "private", "intra"] : [for key in keys(var.routes[tier]) : "${tier}.${key}" if !can(regex("^[a-z0-9][a-z0-9_-]{0,63}$", key))]]))}."
  }

  # V15
  validation {
    condition = alltrue(flatten([
      for tier in ["public", "private", "intra"] : [
        for route in values(var.routes[tier]) :
        length(compact([route.destination_cidr_block, route.destination_prefix_list_id])) == 1 &&
        length(compact([route.nat_gateway_id, route.transit_gateway_id, route.vpc_peering_connection_id, route.gateway_id, route.network_interface_id, route.vpc_endpoint_id, route.core_network_arn])) == 1
      ]
    ]))
    error_message = "Each route needs exactly one destination (destination_cidr_block or destination_prefix_list_id) and exactly one target (nat_gateway_id, transit_gateway_id, vpc_peering_connection_id, gateway_id, network_interface_id, vpc_endpoint_id or core_network_arn). Invalid: ${join(", ", flatten([for tier in ["public", "private", "intra"] : [for key, route in var.routes[tier] : "${tier}.${key} (${length(compact([route.destination_cidr_block, route.destination_prefix_list_id]))} destinations, ${length(compact([route.nat_gateway_id, route.transit_gateway_id, route.vpc_peering_connection_id, route.gateway_id, route.network_interface_id, route.vpc_endpoint_id, route.core_network_arn]))} targets)" if !(length(compact([route.destination_cidr_block, route.destination_prefix_list_id])) == 1 && length(compact([route.nat_gateway_id, route.transit_gateway_id, route.vpc_peering_connection_id, route.gateway_id, route.network_interface_id, route.vpc_endpoint_id, route.core_network_arn])) == 1)]]))}."
  }

  validation {
    condition = alltrue(flatten([
      for tier in ["public", "private", "intra"] : [
        for route in values(var.routes[tier]) :
        (route.destination_cidr_block == null ? true : can(cidrnetmask(route.destination_cidr_block)) && try(cidrhost(route.destination_cidr_block, 0) == split("/", route.destination_cidr_block)[0], false)) &&
        (route.destination_prefix_list_id == null ? true : can(regex("^pl-[0-9a-f]+$", route.destination_prefix_list_id))) &&
        (route.nat_gateway_id == null ? true : can(regex("^nat-[0-9a-f]+$", route.nat_gateway_id))) &&
        (route.transit_gateway_id == null ? true : can(regex("^tgw-[0-9a-f]+$", route.transit_gateway_id))) &&
        (route.vpc_peering_connection_id == null ? true : can(regex("^pcx-[0-9a-f]+$", route.vpc_peering_connection_id))) &&
        (route.network_interface_id == null ? true : can(regex("^eni-[0-9a-f]+$", route.network_interface_id))) &&
        (route.vpc_endpoint_id == null ? true : can(regex("^vpce-[0-9a-f]+$", route.vpc_endpoint_id))) &&
        (route.core_network_arn == null ? true : can(regex("^arn:aws[a-z-]*:networkmanager::[0-9]{12}:core-network/core-network-[0-9a-f]+$", route.core_network_arn)))
      ]
    ]))
    error_message = "Route values must be well formed: destination_cidr_block an IPv4 CIDR in network form; destination_prefix_list_id pl-...; nat_gateway_id nat-...; transit_gateway_id tgw-...; vpc_peering_connection_id pcx-...; network_interface_id eni-...; vpc_endpoint_id vpce-...; core_network_arn arn:<partition>:networkmanager::<account>:core-network/core-network-.... Got: ${jsonencode(var.routes)}."
  }

  validation {
    condition     = alltrue([for tier in ["public", "private", "intra"] : length(distinct([for route in values(var.routes[tier]) : coalesce(route.destination_cidr_block, route.destination_prefix_list_id, "none")])) == length(var.routes[tier])])
    error_message = "Each destination may appear once per tier (a route table holds one route per destination). Duplicated in: ${join(", ", [for tier in ["public", "private", "intra"] : tier if length(distinct([for route in values(var.routes[tier]) : coalesce(route.destination_cidr_block, route.destination_prefix_list_id, "none")])) != length(var.routes[tier])])}."
  }

  # V16
  validation {
    condition = alltrue([for route in values(var.routes.public) : route.destination_cidr_block != "0.0.0.0/0"]) && (
      var.nat.mode == "none" ? true : alltrue([for route in values(var.routes.private) : route.destination_cidr_block != "0.0.0.0/0"])
    )
    error_message = "0.0.0.0/0 is owned by the module on the public tier (internet gateway) and on the private tier when nat.mode is not none (NAT gateway; nat.mode = \"${var.nat.mode}\"). Remove it from routes, or set nat.mode = \"none\" to route private 0.0.0.0/0 yourself (for example to a transit gateway)."
  }

  # V17
  validation {
    condition     = alltrue(flatten([for tier in ["public", "private", "intra"] : [for route in values(var.routes[tier]) : route.gateway_id == null ? true : can(regex("^vgw-[0-9a-f]+$", route.gateway_id))]]))
    error_message = "routes gateway_id must be a virtual private gateway ID (vgw-...); the internet gateway route is owned by the module. Invalid: ${join(", ", flatten([for tier in ["public", "private", "intra"] : [for key, route in var.routes[tier] : "${tier}.${key} = ${route.gateway_id}" if route.gateway_id != null && !can(regex("^vgw-[0-9a-f]+$", coalesce(route.gateway_id, "x")))]]))}."
  }
}

variable "nacl" {
  description = "Extra network ACL rules per tier, keyed by a stable key (^[a-z0-9][a-z0-9_-]{0,63}$). Each rule: rule_number (1 to 32699; 32700 to 32766 are reserved for module defaults; unique per tier and direction), egress (default false), protocol (-1, tcp, udp, icmp or an IP protocol number 0 to 255), rule_action (allow or deny), cidr_block (IPv4, required), from_port and to_port (TCP and UDP), icmp_type and icmp_code (ICMP). Module defaults: public and private allow all from cidr_block, TCP and UDP 1024-65535 from 0.0.0.0/0 and all egress; intra allows all from and to cidr_block only. With ipv6.enabled the module adds the IPv6 equivalents (rule numbers 32701, 32711, 32721; see the README); caller rules stay IPv4 only."
  type = object({
    public = optional(map(object({
      rule_number = number
      egress      = optional(bool, false)
      protocol    = string
      rule_action = string
      cidr_block  = optional(string)
      from_port   = optional(number)
      to_port     = optional(number)
      icmp_type   = optional(number)
      icmp_code   = optional(number)
    })), {})
    private = optional(map(object({
      rule_number = number
      egress      = optional(bool, false)
      protocol    = string
      rule_action = string
      cidr_block  = optional(string)
      from_port   = optional(number)
      to_port     = optional(number)
      icmp_type   = optional(number)
      icmp_code   = optional(number)
    })), {})
    intra = optional(map(object({
      rule_number = number
      egress      = optional(bool, false)
      protocol    = string
      rule_action = string
      cidr_block  = optional(string)
      from_port   = optional(number)
      to_port     = optional(number)
      icmp_type   = optional(number)
      icmp_code   = optional(number)
    })), {})
  })
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for tier in ["public", "private", "intra"] : length(var.nacl[tier]) == 0 || var.subnets[tier] != null])
    error_message = "nacl rules may only be set for defined subnet tiers. Rules set for undefined tiers: ${join(", ", [for tier in ["public", "private", "intra"] : tier if length(var.nacl[tier]) > 0 && var.subnets[tier] == null])}."
  }

  validation {
    condition     = alltrue(flatten([for tier in ["public", "private", "intra"] : [for key in keys(var.nacl[tier]) : can(regex("^[a-z0-9][a-z0-9_-]{0,63}$", key))]]))
    error_message = "nacl keys must match ^[a-z0-9][a-z0-9_-]{0,63}$. Invalid: ${join(", ", flatten([for tier in ["public", "private", "intra"] : [for key in keys(var.nacl[tier]) : "${tier}.${key}" if !can(regex("^[a-z0-9][a-z0-9_-]{0,63}$", key))]]))}."
  }

  # V18: range.
  validation {
    condition     = alltrue(flatten([for tier in ["public", "private", "intra"] : [for rule in values(var.nacl[tier]) : rule.rule_number >= 1 && rule.rule_number <= 32766 && floor(rule.rule_number) == rule.rule_number]]))
    error_message = "nacl rule_number must be a whole number from 1 to 32766. Invalid: ${join(", ", flatten([for tier in ["public", "private", "intra"] : [for key, rule in var.nacl[tier] : "${tier}.${key} = ${rule.rule_number}" if !(rule.rule_number >= 1 && rule.rule_number <= 32766 && floor(rule.rule_number) == rule.rule_number)]]))}."
  }

  # V18: reserved.
  validation {
    condition     = alltrue(flatten([for tier in ["public", "private", "intra"] : [for rule in values(var.nacl[tier]) : rule.rule_number < 32700 || rule.rule_number > 32766]]))
    error_message = "nacl rule numbers 32700 to 32766 are reserved for the module's default rules. Use 1 to 32699 (rules are evaluated lowest first, so a lower number takes precedence over the defaults). Reserved numbers used: ${join(", ", flatten([for tier in ["public", "private", "intra"] : [for key, rule in var.nacl[tier] : "${tier}.${key} = ${rule.rule_number}" if rule.rule_number >= 32700 && rule.rule_number <= 32766]]))}."
  }

  # V18: unique per tier and direction.
  validation {
    condition = alltrue(flatten([
      for tier in ["public", "private", "intra"] : [
        for egress in [false, true] :
        length(distinct([for rule in values(var.nacl[tier]) : rule.rule_number if rule.egress == egress])) == length([for rule in values(var.nacl[tier]) : rule.rule_number if rule.egress == egress])
      ]
    ]))
    error_message = "nacl rule_number must be unique per tier and direction. Duplicates in: ${join(", ", flatten([for tier in ["public", "private", "intra"] : [for egress in [false, true] : "${tier} ${egress ? "egress" : "ingress"}" if length(distinct([for rule in values(var.nacl[tier]) : rule.rule_number if rule.egress == egress])) != length([for rule in values(var.nacl[tier]) : rule.rule_number if rule.egress == egress])]]))}."
  }

  # V19
  validation {
    condition = alltrue(flatten([
      for tier in ["public", "private", "intra"] : [
        for rule in values(var.nacl[tier]) :
        contains(["allow", "deny"], rule.rule_action) && rule.cidr_block != null && can(cidrnetmask(rule.cidr_block)) && try(cidrhost(rule.cidr_block, 0) == split("/", rule.cidr_block)[0], false)
      ]
    ]))
    error_message = "nacl rule_action must be allow or deny, and cidr_block is required as an IPv4 CIDR in network form. Invalid: ${join(", ", flatten([for tier in ["public", "private", "intra"] : [for key, rule in var.nacl[tier] : "${tier}.${key} (rule_action = ${rule.rule_action}, cidr_block = ${coalesce(rule.cidr_block, "null")})" if !(contains(["allow", "deny"], rule.rule_action) && rule.cidr_block != null && can(cidrnetmask(rule.cidr_block)) && try(cidrhost(rule.cidr_block, 0) == split("/", rule.cidr_block)[0], false))]]))}."
  }

  # V20: protocol value and its ports or ICMP fields.
  validation {
    condition = alltrue(flatten([
      for tier in ["public", "private", "intra"] : [
        for rule in values(var.nacl[tier]) :
        (contains(["-1", "tcp", "udp", "icmp"], rule.protocol) || (can(regex("^[0-9]{1,3}$", rule.protocol)) && try(tonumber(rule.protocol) <= 255, false))) &&
        (rule.protocol != "-1" ? true : (rule.from_port == null || rule.from_port == 0) && (rule.to_port == null || rule.to_port == 0)) &&
        (!contains(["icmp", "1"], rule.protocol) ? true : rule.icmp_type != null && rule.icmp_code != null && (rule.icmp_type != -1 || rule.icmp_code == -1)) &&
        (!contains(["tcp", "6", "udp", "17"], rule.protocol) ? true : rule.from_port != null && rule.to_port != null && try(rule.from_port >= 0 && rule.to_port <= 65535 && rule.from_port <= rule.to_port, false))
      ]
    ]))
    error_message = "nacl protocol must be -1, tcp, udp, icmp or a protocol number 0 to 255. With -1, from_port and to_port are null or 0. With icmp, icmp_type and icmp_code are required (icmp_type -1 needs icmp_code -1). With tcp or udp, from_port and to_port are required, 0 to 65535, from_port <= to_port. Invalid: ${join(", ", flatten([for tier in ["public", "private", "intra"] : [for key, rule in var.nacl[tier] : "${tier}.${key} (protocol = ${rule.protocol}, from_port = ${rule.from_port == null ? "null" : rule.from_port}, to_port = ${rule.to_port == null ? "null" : rule.to_port}, icmp_type = ${rule.icmp_type == null ? "null" : rule.icmp_type}, icmp_code = ${rule.icmp_code == null ? "null" : rule.icmp_code})" if !((contains(["-1", "tcp", "udp", "icmp"], rule.protocol) || (can(regex("^[0-9]{1,3}$", rule.protocol)) && try(tonumber(rule.protocol) <= 255, false))) && (rule.protocol != "-1" ? true : (rule.from_port == null || rule.from_port == 0) && (rule.to_port == null || rule.to_port == 0)) && (!contains(["icmp", "1"], rule.protocol) ? true : rule.icmp_type != null && rule.icmp_code != null && (rule.icmp_type != -1 || rule.icmp_code == -1)) && (!contains(["tcp", "6", "udp", "17"], rule.protocol) ? true : rule.from_port != null && rule.to_port != null && try(rule.from_port >= 0 && rule.to_port <= 65535 && rule.from_port <= rule.to_port, false)))]]))}."
  }

  # V21: caller rules plus module defaults. IPv4: public and private 3 ingress, 1 egress; intra 1
  # and 1. With ipv6.enabled the same again for IPv6 (intra 3 ingress when it is an IPv6 egress tier).
  validation {
    condition = alltrue(flatten([
      for tier in ["public", "private", "intra"] : [
        for egress in [false, true] :
        length([for rule in values(var.nacl[tier]) : rule if rule.egress == egress]) + (egress || tier == "intra" ? 1 : 3) + (!var.ipv6.enabled ? 0 : (egress || (tier == "intra" && !contains(var.ipv6.egress_tiers, "intra")) ? 1 : 3)) <= 40
      ]
    ]))
    error_message = "A network ACL holds at most 40 rules per direction (AWS default quota 20, raisable to 40), including the module defaults (IPv4: public and private 3 ingress, 1 egress, intra 1 each; with ipv6.enabled the same again for IPv6, intra 3 ingress when it is an IPv6 egress tier). Over the limit: ${join(", ", flatten([for tier in ["public", "private", "intra"] : [for egress in [false, true] : "${tier} ${egress ? "egress" : "ingress"} (${length([for rule in values(var.nacl[tier]) : rule if rule.egress == egress]) + (egress || tier == "intra" ? 1 : 3) + (!var.ipv6.enabled ? 0 : (egress || (tier == "intra" && !contains(var.ipv6.egress_tiers, "intra")) ? 1 : 3))})" if length([for rule in values(var.nacl[tier]) : rule if rule.egress == egress]) + (egress || tier == "intra" ? 1 : 3) + (!var.ipv6.enabled ? 0 : (egress || (tier == "intra" && !contains(var.ipv6.egress_tiers, "intra")) ? 1 : 3)) > 40]]))}."
  }
}

variable "dns" {
  description = "VPC DNS attributes. Both default to true; interface endpoint private DNS and Route 53 private hosted zones need both."
  type = object({
    enable_dns_support   = optional(bool, true)
    enable_dns_hostnames = optional(bool, true)
  })
  default  = {}
  nullable = false
}

variable "dhcp_options" {
  description = "Custom DHCP options set, off by default. With create = true at least one option must be set; domain_name_servers, ntp_servers and netbios_name_servers take up to 4 entries each; netbios_node_type is 1, 2, 4 or 8 (AWS recommends 2) or null."
  type = object({
    create               = optional(bool, false)
    domain_name          = optional(string)
    domain_name_servers  = optional(list(string), ["AmazonProvidedDNS"])
    ntp_servers          = optional(list(string), [])
    netbios_name_servers = optional(list(string), [])
    netbios_node_type    = optional(string)
  })
  default  = {}
  nullable = false

  # V22
  validation {
    condition = !var.dhcp_options.create || (
      (var.dhcp_options.domain_name != null || length(var.dhcp_options.domain_name_servers) > 0 || length(var.dhcp_options.ntp_servers) > 0 || length(var.dhcp_options.netbios_name_servers) > 0 || var.dhcp_options.netbios_node_type != null) &&
      length(var.dhcp_options.domain_name_servers) <= 4 && length(var.dhcp_options.ntp_servers) <= 4 && length(var.dhcp_options.netbios_name_servers) <= 4 &&
      (var.dhcp_options.netbios_node_type == null ? true : contains(["1", "2", "4", "8"], var.dhcp_options.netbios_node_type))
    )
    error_message = "dhcp_options with create = true needs at least one option, at most 4 entries each in domain_name_servers (${length(var.dhcp_options.domain_name_servers)}), ntp_servers (${length(var.dhcp_options.ntp_servers)}) and netbios_name_servers (${length(var.dhcp_options.netbios_name_servers)}), and netbios_node_type 1, 2, 4, 8 or null (got ${coalesce(var.dhcp_options.netbios_node_type, "null")})."
  }
}

variable "endpoints" {
  description = "VPC endpoints. gateway: keys s3 or dynamodb; route_table_tiers (default [\"private\"]) picks the route tables that get the prefix-list route; bucket_arns (s3 only) renders a policy limited to those buckets; policy is a custom endpoint policy (not with bucket_arns). interface: services keyed by service name (for example ecr.api, ssm), each with an optional policy; one endpoint per service in every AZ's subnet of subnet_tier (default private), in a module-owned security group that allows TCP 443 from cidr_block; private_dns_enabled defaults to true."
  type = object({
    gateway = optional(map(object({
      route_table_tiers = optional(list(string), ["private"])
      bucket_arns       = optional(list(string), [])
      policy            = optional(string)
    })), {})
    interface = optional(object({
      subnet_tier         = optional(string, "private")
      private_dns_enabled = optional(bool, true)
      services = optional(map(object({
        policy = optional(string)
      })), {})
    }), {})
  })
  default  = {}
  nullable = false

  # V23
  validation {
    condition = alltrue([
      for key, endpoint in var.endpoints.gateway :
      contains(["s3", "dynamodb"], key) && length(endpoint.route_table_tiers) > 0 &&
      length(distinct(endpoint.route_table_tiers)) == length(endpoint.route_table_tiers) &&
      alltrue([for tier in endpoint.route_table_tiers : contains(["public", "private", "intra"], tier) && try(var.subnets[tier] != null, false)])
    ])
    error_message = "endpoints.gateway keys must be s3 or dynamodb, and route_table_tiers must be a non-empty, unique subset of the defined tiers (${jsonencode([for tier in ["public", "private", "intra"] : tier if var.subnets[tier] != null])}). Got: ${jsonencode({ for key, endpoint in var.endpoints.gateway : key => endpoint.route_table_tiers })}."
  }

  # V24
  validation {
    condition = alltrue([
      for key, endpoint in var.endpoints.gateway :
      (length(endpoint.bucket_arns) == 0 || (key == "s3" && endpoint.policy == null)) &&
      alltrue([for arn in endpoint.bucket_arns : can(regex("^arn:aws[a-z-]*:s3:::[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]$", arn))])
    ])
    error_message = "endpoints.gateway bucket_arns is allowed only on s3, not together with policy, and each entry must be an S3 bucket ARN (arn:<partition>:s3:::<bucket>). Got: ${jsonencode({ for key, endpoint in var.endpoints.gateway : key => { bucket_arns = endpoint.bucket_arns, policy_set = endpoint.policy != null } })}."
  }

  # V25
  validation {
    condition = alltrue([
      for policy in concat([for endpoint in values(var.endpoints.gateway) : endpoint.policy], [for service in values(var.endpoints.interface.services) : service.policy]) :
      policy == null ? true : length(policy) <= 20480 && try(
        length(flatten([jsondecode(policy).Statement])) > 0 && alltrue([for statement in flatten([jsondecode(policy).Statement]) : can(statement.Principal)]),
        false
      )
    ])
    error_message = "Endpoint policies must be JSON policy documents of at most 20,480 characters with a non-empty Statement in which every statement has a Principal (use \"*\" and narrow with conditions). Invalid: ${join(", ", concat([for key, endpoint in var.endpoints.gateway : "gateway:${key}" if endpoint.policy != null && !(length(coalesce(endpoint.policy, "")) <= 20480 && try(length(flatten([jsondecode(endpoint.policy).Statement])) > 0 && alltrue([for statement in flatten([jsondecode(endpoint.policy).Statement]) : can(statement.Principal)]), false))], [for key, service in var.endpoints.interface.services : "interface:${key}" if service.policy != null && !(length(coalesce(service.policy, "")) <= 20480 && try(length(flatten([jsondecode(service.policy).Statement])) > 0 && alltrue([for statement in flatten([jsondecode(service.policy).Statement]) : can(statement.Principal)]), false))]))}."
  }

  # V26
  validation {
    condition = alltrue(concat(
      [length(var.endpoints.interface.services) == 0 || (contains(["public", "private", "intra"], var.endpoints.interface.subnet_tier) && try(var.subnets[var.endpoints.interface.subnet_tier] != null, false))],
      [length(var.endpoints.interface.services) <= 50],
      [for key in keys(var.endpoints.interface.services) : can(regex("^[a-z0-9][a-z0-9.-]{0,49}$", key))],
    ))
    error_message = "endpoints.interface: subnet_tier must be a defined tier (got \"${var.endpoints.interface.subnet_tier}\"; defined: ${jsonencode([for tier in ["public", "private", "intra"] : tier if var.subnets[tier] != null])}), services allows at most 50 entries (got ${length(var.endpoints.interface.services)}), and each key must match ^[a-z0-9][a-z0-9.-]{0,49}$ (the part after com.amazonaws.<region>., for example ecr.api). Invalid keys: ${join(", ", [for key in keys(var.endpoints.interface.services) : key if !can(regex("^[a-z0-9][a-z0-9.-]{0,49}$", key))])}."
  }

  # V27
  validation {
    condition     = length(var.endpoints.interface.services) == 0 || !var.endpoints.interface.private_dns_enabled || (var.dns.enable_dns_support && var.dns.enable_dns_hostnames)
    error_message = "endpoints.interface.private_dns_enabled = true needs dns.enable_dns_support and dns.enable_dns_hostnames both true. Got enable_dns_support = ${var.dns.enable_dns_support}, enable_dns_hostnames = ${var.dns.enable_dns_hostnames}."
  }
}

variable "logging" {
  description = "VPC flow logs to a module-created CloudWatch log group (/aws/vpc/<application>-<environment>-<name>/flow-logs, encrypted with kms_key_arn) through a module-created role. On by default. retention_in_days default 90; traffic_type ACCEPT, REJECT or ALL (default); max_aggregation_interval 60 or 600 (default); log_format null uses the AWS default format. Any change replaces the flow log."
  type = object({
    create                   = optional(bool, true)
    retention_in_days        = optional(number, 90)
    traffic_type             = optional(string, "ALL")
    max_aggregation_interval = optional(number, 600)
    log_format               = optional(string)
  })
  default  = {}
  nullable = false

  # V29
  validation {
    condition = (
      contains([0, 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, 3653], var.logging.retention_in_days) &&
      contains(["ACCEPT", "REJECT", "ALL"], var.logging.traffic_type) &&
      contains([60, 600], var.logging.max_aggregation_interval)
    )
    error_message = "logging: retention_in_days must be one of 0 (never expire), 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, 3653 (got ${var.logging.retention_in_days}); traffic_type ACCEPT, REJECT or ALL (got \"${var.logging.traffic_type}\"); max_aggregation_interval 60 or 600 (got ${var.logging.max_aggregation_interval})."
  }

  # V30
  validation {
    condition     = var.logging.log_format == null ? true : length(var.logging.log_format) >= 1 && length(var.logging.log_format) <= 8192
    error_message = "logging.log_format must be null or 1 to 8,192 characters. Got ${var.logging.log_format == null ? 0 : length(var.logging.log_format)} characters."
  }
}

variable "encryption_control" {
  description = "VPC Encryption Controls, off by default. mode monitor (default) or enforce. The *_exclusion flags exclude a resource type from enforcement and are allowed only with mode = enforce; enforce with a module-created internet gateway, NAT gateway or egress-only internet gateway needs internet_gateway_exclusion, nat_gateway_exclusion or egress_only_internet_gateway_exclusion."
  type = object({
    create                                 = optional(bool, false)
    mode                                   = optional(string, "monitor")
    internet_gateway_exclusion             = optional(bool, false)
    egress_only_internet_gateway_exclusion = optional(bool, false)
    nat_gateway_exclusion                  = optional(bool, false)
    virtual_private_gateway_exclusion      = optional(bool, false)
    vpc_peering_exclusion                  = optional(bool, false)
    lambda_exclusion                       = optional(bool, false)
    elastic_file_system_exclusion          = optional(bool, false)
    vpc_lattice_exclusion                  = optional(bool, false)
  })
  default  = {}
  nullable = false

  validation {
    condition     = contains(["monitor", "enforce"], var.encryption_control.mode)
    error_message = "encryption_control.mode must be monitor or enforce. Got \"${var.encryption_control.mode}\"."
  }

  # V31: exclusions only with enforce.
  validation {
    condition = var.encryption_control.mode == "enforce" || !anytrue([
      var.encryption_control.internet_gateway_exclusion, var.encryption_control.egress_only_internet_gateway_exclusion,
      var.encryption_control.nat_gateway_exclusion, var.encryption_control.virtual_private_gateway_exclusion,
      var.encryption_control.vpc_peering_exclusion, var.encryption_control.lambda_exclusion,
      var.encryption_control.elastic_file_system_exclusion, var.encryption_control.vpc_lattice_exclusion,
    ])
    error_message = "encryption_control exclusions are allowed only with mode = \"enforce\". Got mode = \"${var.encryption_control.mode}\" with exclusions set."
  }

  # V31: enforce needs the exclusion for each module-created gateway type.
  validation {
    condition = !var.encryption_control.create || var.encryption_control.mode != "enforce" || (
      (var.subnets.public == null && var.nat.mode == "none" ? true : var.encryption_control.internet_gateway_exclusion) &&
      (var.nat.mode == "none" ? true : var.encryption_control.nat_gateway_exclusion) &&
      (var.ipv6.enabled && length(var.ipv6.egress_tiers) > 0 ? var.encryption_control.egress_only_internet_gateway_exclusion : true)
    )
    error_message = "encryption_control.mode = \"enforce\" needs internet_gateway_exclusion = true when the module creates an internet gateway (a public tier or nat.mode other than none), nat_gateway_exclusion = true when it creates a NAT gateway (nat.mode = \"${var.nat.mode}\") and egress_only_internet_gateway_exclusion = true when it creates an egress-only internet gateway (ipv6.enabled = ${var.ipv6.enabled}). Got internet_gateway_exclusion = ${var.encryption_control.internet_gateway_exclusion}, nat_gateway_exclusion = ${var.encryption_control.nat_gateway_exclusion}, egress_only_internet_gateway_exclusion = ${var.encryption_control.egress_only_internet_gateway_exclusion}."
  }
}

variable "alarms" {
  description = "CloudWatch alarms, off by default. Set create = true to create them. disabled skips single alarm keys. Keys: network_address_usage, and per NAT AZ index n (0-based; none when nat.mode = none; only 0 with single_az) nat_error_port_allocation_<n> and nat_packets_drop_<n>. thresholds overrides a default threshold by key."
  type = object({
    create        = optional(bool, false)
    sns_topic_arn = optional(string, null)
    disabled      = optional(set(string), [])
    thresholds    = optional(map(number), {})
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.alarms.sns_topic_arn == null ? true : can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}(\\.fifo)?$", var.alarms.sns_topic_arn))
    error_message = "alarms.sns_topic_arn must be null or an SNS topic ARN. Got \"${coalesce(var.alarms.sns_topic_arn, "null")}\"."
  }

  validation {
    condition = try(length(setsubtract(setunion(keys(var.alarms.thresholds), var.alarms.disabled), concat(
      ["network_address_usage"],
      var.nat.mode == "none" ? [] : flatten([
        for index in range(var.nat.mode == "single_az" ? 1 : (var.ha.az_count != null ? var.ha.az_count : (var.ha.availability_zone_names != null ? length(var.ha.availability_zone_names) : (var.ha.multi_az ? 3 : 1)))) :
        ["nat_error_port_allocation_${index}", "nat_packets_drop_${index}"]
      ])
    ))) == 0, true)
    error_message = "alarms.thresholds and alarms.disabled may only name alarm keys of this configuration: ${try(join(", ", concat(["network_address_usage"], var.nat.mode == "none" ? [] : flatten([for index in range(var.nat.mode == "single_az" ? 1 : (var.ha.az_count != null ? var.ha.az_count : (var.ha.availability_zone_names != null ? length(var.ha.availability_zone_names) : (var.ha.multi_az ? 3 : 1)))) : ["nat_error_port_allocation_${index}", "nat_packets_drop_${index}"]]))), "?")}. Got: ${jsonencode(setunion(keys(var.alarms.thresholds), var.alarms.disabled))}."
  }
}
