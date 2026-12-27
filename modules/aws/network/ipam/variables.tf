variable "application" {
  description = "First part of the Name tags <application>-<environment>-<name>-<key>."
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
  description = "Last part of the Name tags <application>-<environment>-<name>-<key>."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_.-]+$", var.name))
    error_message = "name must be non-empty and contain only letters, digits and _ . -. Got \"${var.name}\"."
  }

  validation {
    condition     = length(var.application) + length(var.environment) + length(var.name) + 2 <= 177
    error_message = "The rendered name <application>-<environment>-<name> must be at most 177 characters, which leaves room for the key in the Name tags and alarm names. Got ${length(var.application) + length(var.environment) + length(var.name) + 2}."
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

variable "enabled" {
  description = "Creates the IPAM in this account. Set false in the management account, which only names the network account, and in an outside account, which only has a resource_discovery. Changing true to false deletes the IPAM and its history."
  type        = bool
  default     = true
  nullable    = false
}

variable "delegated_admin_account_id" {
  description = "Account that runs IPAM for the organization. Set it only in a call for the management account, with enabled = false. null leaves it alone."
  type        = string
  default     = null

  validation {
    condition     = var.delegated_admin_account_id == null || can(regex("^[0-9]{12}$", var.delegated_admin_account_id))
    error_message = "delegated_admin_account_id must be a 12-digit account ID. Got \"${coalesce(var.delegated_admin_account_id, "null")}\"."
  }

  validation {
    condition     = var.delegated_admin_account_id == null || !var.enabled
    error_message = "delegated_admin_account_id needs enabled = false: the management account only names the network account, and the IPAM is created there with a call of its own."
  }
}

variable "tier" {
  description = "Plan of the IPAM. free costs nothing and gives Public IP insights, public pools and private IPv6 pools in one Region. advanced is paid for each active IP address of all watched accounts, and adds private IPv4 pools, more Regions, sharing and history."
  type        = string
  default     = "free"
  nullable    = false

  validation {
    condition     = contains(["free", "advanced"], var.tier)
    error_message = "tier must be free or advanced. Got \"${var.tier}\"."
  }
}

variable "description" {
  description = "Text that the console shows for the IPAM or the resource discovery."
  type        = string
  default     = null
}

variable "operating_regions" {
  description = "Regions that IPAM watches and that pools can use. It must contain the Region of the provider. Empty takes only the Region of the provider."
  type        = set(string)
  default     = []
  nullable    = false

  validation {
    condition     = alltrue([for region in var.operating_regions : can(regex("^[a-z]{2}(-[a-z]+)+-[0-9]$", region))])
    error_message = "operating_regions must be Region names such as eu-west-1. Invalid: ${join(", ", [for region in var.operating_regions : coalesce(region, "null") if !can(regex("^[a-z]{2}(-[a-z]+)+-[0-9]$", region))])}."
  }

  validation {
    condition     = length(var.operating_regions) <= 50
    error_message = "operating_regions allows at most 50 Regions. Got ${length(var.operating_regions)}."
  }
}

variable "metered_account" {
  description = "Who pays for the active IP addresses. ipam-owner is the account of the IPAM. resource-owner is the account that uses the address; it needs tier = advanced and an organization. After a change AWS allows the way back for 24 hours, and then only after 7 days."
  type        = string
  default     = "ipam-owner"
  nullable    = false

  validation {
    condition     = contains(["ipam-owner", "resource-owner"], var.metered_account)
    error_message = "metered_account must be ipam-owner or resource-owner. Got \"${var.metered_account}\"."
  }

  validation {
    condition     = var.metered_account == "ipam-owner" || var.tier == "advanced"
    error_message = "metered_account = \"resource-owner\" needs tier = \"advanced\", which is paid. Got tier = \"${var.tier}\"."
  }
}

variable "allow_private_ipv6_gua" {
  description = "Allows public IPv6 ranges that you own (GUA) in private pools. Without it, private IPv6 pools take only ranges that start with fd (ULA)."
  type        = bool
  default     = false
  nullable    = false
}

variable "scopes" {
  description = "More private scopes, by label. Each scope is a separate network, so two scopes may use the same addresses. Needed only for networks that are never connected. Needs tier = advanced."
  type = map(object({
    description = optional(string, null)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in keys(var.scopes) : can(regex("^[a-z][a-z0-9_-]{0,63}$", key))])
    error_message = "scopes keys must start with a lowercase letter and have only lowercase letters, digits, _ and -, at most 64. Invalid keys: ${join(", ", [for key in keys(var.scopes) : key if !can(regex("^[a-z][a-z0-9_-]{0,63}$", key))])}."
  }

  validation {
    condition     = alltrue([for scope in values(var.scopes) : scope != null])
    error_message = "scopes entries must not be null; remove the key instead. Null keys: ${join(", ", [for key, scope in var.scopes : key if scope == null])}."
  }

  validation {
    condition     = length(setintersection(keys(var.scopes), ["private", "public"])) == 0
    error_message = "scopes keys must not be private or public: AWS creates those two."
  }

  validation {
    condition     = length(var.scopes) == 0 || var.enabled
    error_message = "scopes need enabled = true. Got ${length(var.scopes)} entries and enabled = ${var.enabled}."
  }

  validation {
    condition     = length(var.scopes) == 0 || var.tier == "advanced"
    error_message = "scopes need tier = \"advanced\", which is paid. Got tier = \"${var.tier}\"."
  }
}

variable "pools" {
  description = "Address pools, by label, as a tree of at most three levels. parent is the label of the pool above; leave it out for a top pool. cidrs are the ranges, by hand, inside the ranges of the parent. locale is the Region whose networks may use the pool; pools below take it over. allocation_rules are for the networks in this pool only. Only for a top pool: scope (private, public or a label of scopes), address_family (ipv4 or ipv6), amazon_netmask_length (AWS gives a public range of this size) and publicly_advertisable (your own public IPv6)."
  type = map(object({
    parent                = optional(string, null)
    cidrs                 = optional(set(string), [])
    locale                = optional(string, null)
    description           = optional(string, null)
    scope                 = optional(string, null)
    address_family        = optional(string, null)
    amazon_netmask_length = optional(number, null)
    publicly_advertisable = optional(bool, false)
    allocation_rules = optional(object({
      min_netmask_length     = optional(number, null)
      default_netmask_length = optional(number, null)
      max_netmask_length     = optional(number, null)
      required_tags          = optional(map(string), {})
      auto_import            = optional(bool, false)
    }), {})
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in keys(var.pools) : can(regex("^[a-z][a-z0-9_-]{0,63}$", key))])
    error_message = "pools keys must start with a lowercase letter and have only lowercase letters, digits, _ and -, at most 64. Invalid keys: ${join(", ", [for key in keys(var.pools) : key if !can(regex("^[a-z][a-z0-9_-]{0,63}$", key))])}."
  }

  validation {
    condition     = alltrue([for pool in values(var.pools) : pool != null])
    error_message = "pools entries must not be null; remove the key instead. Null keys: ${join(", ", [for key, pool in var.pools : key if pool == null])}."
  }

  validation {
    condition     = length(var.pools) == 0 || var.enabled
    error_message = "pools need enabled = true. Got ${length(var.pools)} entries and enabled = ${var.enabled}."
  }

  validation {
    condition     = alltrue([for key, pool in var.pools : pool == null || try(pool.parent == null || contains(keys(var.pools), coalesce(pool.parent, "-")), false)])
    error_message = "pools[*].parent must be the label of another pool. Invalid keys: ${join(", ", [for key, pool in var.pools : key if !(pool == null || try(pool.parent == null || contains(keys(var.pools), coalesce(pool.parent, "-")), false))])}."
  }

  validation {
    condition     = alltrue([for key, pool in var.pools : pool == null || try(pool.parent == null || (pool.scope == null && pool.address_family == null && pool.amazon_netmask_length == null && !pool.publicly_advertisable), false)])
    error_message = "pools[*] with a parent must not set scope, address_family, amazon_netmask_length or publicly_advertisable: the top pool decides them. Invalid keys: ${join(", ", [for key, pool in var.pools : key if !(pool == null || try(pool.parent == null || (pool.scope == null && pool.address_family == null && pool.amazon_netmask_length == null && !pool.publicly_advertisable), false))])}."
  }

  validation {
    condition     = alltrue([for key, pool in var.pools : pool == null || try(contains(concat(["private", "public"], keys(var.scopes)), coalesce(pool.scope, "private")), false)])
    error_message = "pools[*].scope must be private, public or a label of scopes. Invalid keys: ${join(", ", [for key, pool in var.pools : key if !(pool == null || try(contains(concat(["private", "public"], keys(var.scopes)), coalesce(pool.scope, "private")), false))])}."
  }

  validation {
    condition     = alltrue([for key, pool in var.pools : pool == null || try(contains(["ipv4", "ipv6"], coalesce(pool.address_family, "ipv4")), false)])
    error_message = "pools[*].address_family must be ipv4 or ipv6. Invalid keys: ${join(", ", [for key, pool in var.pools : key if !(pool == null || try(contains(["ipv4", "ipv6"], coalesce(pool.address_family, "ipv4")), false))])}."
  }

  validation {
    condition     = alltrue([for key, pool in var.pools : pool == null || try(pool.locale == null || can(regex("^[a-z]{2}(-[a-z]+)+-[0-9]$", pool.locale)), false)])
    error_message = "pools[*].locale must be a Region name such as eu-west-1. Invalid keys: ${join(", ", [for key, pool in var.pools : key if !(pool == null || try(pool.locale == null || can(regex("^[a-z]{2}(-[a-z]+)+-[0-9]$", pool.locale)), false))])}."
  }

  validation {
    condition     = alltrue([for key, pool in var.pools : pool == null || try(alltrue([for cidr in pool.cidrs : try(cidrsubnet(cidr, 0, 0) == cidr, false)]), false)])
    error_message = "pools[*].cidrs must be ranges that start at their first address, such as 10.0.0.0/8 or fd80::/9, in lowercase. Invalid keys: ${join(", ", [for key, pool in var.pools : key if !(pool == null || try(alltrue([for cidr in pool.cidrs : try(cidrsubnet(cidr, 0, 0) == cidr, false)]), false))])}."
  }

  validation {
    condition     = alltrue([for key, pool in var.pools : pool == null || try(!(pool.scope == "public" && pool.parent == null && length(pool.cidrs) > 0), false)])
    error_message = "pools[*].cidrs must be empty for a top pool in the public scope. AWS needs a signed proof for your own public range, and up to a week: add it by hand, see the README. Invalid keys: ${join(", ", [for key, pool in var.pools : key if !(pool == null || try(!(pool.scope == "public" && pool.parent == null && length(pool.cidrs) > 0), false))])}."
  }

  validation {
    condition     = alltrue([for key, pool in var.pools : pool == null || try(pool.amazon_netmask_length == null || (pool.scope == "public" && !pool.publicly_advertisable && pool.locale != null), false)])
    error_message = "pools[*].amazon_netmask_length needs scope = \"public\" and a locale, and does not go with publicly_advertisable. Invalid keys: ${join(", ", [for key, pool in var.pools : key if !(pool == null || try(pool.amazon_netmask_length == null || (pool.scope == "public" && !pool.publicly_advertisable && pool.locale != null), false))])}."
  }

  validation {
    condition     = alltrue([for key, pool in var.pools : pool == null || try(pool.amazon_netmask_length == null || try(coalesce(pool.address_family, "ipv4") == "ipv6" ? pool.amazon_netmask_length >= 40 && pool.amazon_netmask_length <= 52 : pool.amazon_netmask_length >= 28 && pool.amazon_netmask_length <= 30, false), false)])
    error_message = "pools[*].amazon_netmask_length must be 40 to 52 for ipv6 and 28 to 30 for ipv4. Invalid keys: ${join(", ", [for key, pool in var.pools : key if !(pool == null || try(pool.amazon_netmask_length == null || try(coalesce(pool.address_family, "ipv4") == "ipv6" ? pool.amazon_netmask_length >= 40 && pool.amazon_netmask_length <= 52 : pool.amazon_netmask_length >= 28 && pool.amazon_netmask_length <= 30, false), false))])}."
  }

  validation {
    condition     = alltrue([for key, pool in var.pools : pool == null || !try(var.pools[pool.parent].amazon_netmask_length != null, false)])
    error_message = "pools[*].parent must not be a pool with amazon_netmask_length: AWS chooses that range, so it cannot be divided by hand. Invalid keys: ${join(", ", [for key, pool in var.pools : key if !(pool == null || !try(var.pools[pool.parent].amazon_netmask_length != null, false))])}."
  }

  validation {
    condition     = alltrue([for key, pool in var.pools : pool == null || try(!pool.publicly_advertisable || (pool.scope == "public" && coalesce(pool.address_family, "ipv4") == "ipv6"), false)])
    error_message = "pools[*].publicly_advertisable is only for a top pool with scope = \"public\" and address_family = \"ipv6\". Invalid keys: ${join(", ", [for key, pool in var.pools : key if !(pool == null || try(!pool.publicly_advertisable || (pool.scope == "public" && coalesce(pool.address_family, "ipv4") == "ipv6"), false))])}."
  }

  validation {
    condition     = alltrue([for key, pool in var.pools : pool == null || try(alltrue([for length in [pool.allocation_rules.min_netmask_length, pool.allocation_rules.default_netmask_length, pool.allocation_rules.max_netmask_length] : length == null || try(length >= 1 && length <= 128 && floor(length) == length, false)]), false)])
    error_message = "pools[*].allocation_rules netmask lengths must be whole numbers from 1 to 128. Invalid keys: ${join(", ", [for key, pool in var.pools : key if !(pool == null || try(alltrue([for length in [pool.allocation_rules.min_netmask_length, pool.allocation_rules.default_netmask_length, pool.allocation_rules.max_netmask_length] : length == null || try(length >= 1 && length <= 128 && floor(length) == length, false)]), false))])}."
  }

  validation {
    condition     = alltrue([for key, pool in var.pools : pool == null || try(try(pool.allocation_rules.min_netmask_length < pool.allocation_rules.max_netmask_length, true) && try(pool.allocation_rules.min_netmask_length <= pool.allocation_rules.default_netmask_length, true) && try(pool.allocation_rules.default_netmask_length <= pool.allocation_rules.max_netmask_length, true), false)])
    error_message = "pools[*].allocation_rules need min_netmask_length below max_netmask_length, and default_netmask_length between them. Invalid keys: ${join(", ", [for key, pool in var.pools : key if !(pool == null || try(try(pool.allocation_rules.min_netmask_length < pool.allocation_rules.max_netmask_length, true) && try(pool.allocation_rules.min_netmask_length <= pool.allocation_rules.default_netmask_length, true) && try(pool.allocation_rules.default_netmask_length <= pool.allocation_rules.max_netmask_length, true), false))])}."
  }

  validation {
    condition     = alltrue([for key, pool in var.pools : pool == null || try(alltrue([for name, value in pool.allocation_rules.required_tags : try(length(name) >= 1 && length(name) <= 128 && length(value) <= 256 && !startswith(lower(name), "aws:"), false)]), false)])
    error_message = "pools[*].allocation_rules.required_tags need keys of 1 to 128 characters that do not start with aws:, and values of at most 256. Invalid keys: ${join(", ", [for key, pool in var.pools : key if !(pool == null || try(alltrue([for name, value in pool.allocation_rules.required_tags : try(length(name) >= 1 && length(name) <= 128 && length(value) <= 256 && !startswith(lower(name), "aws:"), false)]), false))])}."
  }
}

variable "reservations" {
  description = "Ranges that no network in AWS may take, such as data centres and offices, by label. pool is the label of a private IPv4 pool, best the top pool. cidr is a range of that pool that no pool below it uses. Any change replaces the reservation."
  type = map(object({
    pool        = string
    cidr        = string
    description = optional(string, null)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in keys(var.reservations) : can(regex("^[a-z][a-z0-9_-]{0,63}$", key))])
    error_message = "reservations keys must start with a lowercase letter and have only lowercase letters, digits, _ and -, at most 64. Invalid keys: ${join(", ", [for key in keys(var.reservations) : key if !can(regex("^[a-z][a-z0-9_-]{0,63}$", key))])}."
  }

  validation {
    condition     = alltrue([for reservation in values(var.reservations) : reservation != null])
    error_message = "reservations entries must not be null; remove the key instead. Null keys: ${join(", ", [for key, reservation in var.reservations : key if reservation == null])}."
  }

  validation {
    condition     = length(var.reservations) == 0 || var.enabled
    error_message = "reservations need enabled = true. Got ${length(var.reservations)} entries and enabled = ${var.enabled}."
  }

  validation {
    condition     = alltrue([for key, reservation in var.reservations : reservation == null || try(local.pool_settings[reservation.pool].scope != "public" && local.pool_settings[reservation.pool].address_family == "ipv4", false)])
    error_message = "reservations[*].pool must be the label of a private IPv4 pool. Invalid keys: ${join(", ", [for key, reservation in var.reservations : key if !(reservation == null || try(local.pool_settings[reservation.pool].scope != "public" && local.pool_settings[reservation.pool].address_family == "ipv4", false))])}."
  }

  validation {
    condition     = alltrue([for key, reservation in var.reservations : reservation == null || try(cidrsubnet(reservation.cidr, 0, 0) == reservation.cidr && !strcontains(reservation.cidr, ":"), false)])
    error_message = "reservations[*].cidr must be an IPv4 range that starts at its first address, such as 10.200.0.0/16. Invalid keys: ${join(", ", [for key, reservation in var.reservations : key if !(reservation == null || try(cidrsubnet(reservation.cidr, 0, 0) == reservation.cidr && !strcontains(reservation.cidr, ":"), false))])}."
  }
}

variable "resource_discovery_ids" {
  description = "Resource discoveries of accounts outside the organization that this IPAM watches too: label to ID. The other account creates it with resource_discovery and shares it with security/ram. Needs tier = advanced."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = alltrue([for key in keys(var.resource_discovery_ids) : can(regex("^[a-z][a-z0-9_-]{0,63}$", key))])
    error_message = "resource_discovery_ids keys must start with a lowercase letter and have only lowercase letters, digits, _ and -, at most 64. Invalid keys: ${join(", ", [for key in keys(var.resource_discovery_ids) : key if !can(regex("^[a-z][a-z0-9_-]{0,63}$", key))])}."
  }

  validation {
    condition     = alltrue([for key, id in var.resource_discovery_ids : try(can(regex("^ipam-res-disco-[0-9a-f]+$", id)), false)])
    error_message = "resource_discovery_ids must look like ipam-res-disco-0123456789abcdef0. Invalid keys: ${join(", ", [for key, id in var.resource_discovery_ids : key if !(try(can(regex("^ipam-res-disco-[0-9a-f]+$", id)), false))])}."
  }

  validation {
    condition     = length(var.resource_discovery_ids) == 0 || var.enabled
    error_message = "resource_discovery_ids need enabled = true. Got ${length(var.resource_discovery_ids)} entries and enabled = ${var.enabled}."
  }

  validation {
    condition     = length(var.resource_discovery_ids) == 0 || var.tier == "advanced"
    error_message = "resource_discovery_ids need tier = \"advanced\", which is paid. Got tier = \"${var.tier}\"."
  }
}

variable "resource_discovery" {
  description = "Creates a resource discovery, so that the IPAM of another organization can watch this account, or this organization if the account is its IPAM administrator. Only with enabled = false: an IPAM brings its own. excluded_organizational_units are paths such as o-a1b2c3d4e5/r-ab12/ou-ab12-11111111/*, where /* adds the OUs below. {} creates it with no exclusions."
  type = object({
    excluded_organizational_units = optional(set(string), [])
  })
  default = null

  validation {
    condition     = var.resource_discovery == null || !var.enabled
    error_message = "resource_discovery needs enabled = false: AWS allows one resource discovery for each Region, and an IPAM brings its own."
  }

  validation {
    condition     = alltrue([for path in try(var.resource_discovery.excluded_organizational_units, []) : can(regex("^o-[a-z0-9]+/r-[a-z0-9]+(/ou-[a-z0-9]+-[a-z0-9]+)+/\\*?$", path))])
    error_message = "resource_discovery.excluded_organizational_units must look like o-a1b2c3d4e5/r-ab12/ou-ab12-11111111/ for one OU, or end in /* to add the OUs below. Invalid: ${join(", ", [for path in try(var.resource_discovery.excluded_organizational_units, []) : coalesce(path, "null") if !can(regex("^o-[a-z0-9]+/r-[a-z0-9]+(/ou-[a-z0-9]+-[a-z0-9]+)+/\\*?$", path))])}."
  }
}

variable "alarms" {
  description = "CloudWatch alarms, off by default. disabled skips single alarm keys. With tier = advanced, <scope>_overlaps, <scope>_noncompliant, <scope>_subnet_usage (0.8) and <pool>_space_low (20, only pools without pools below them) have a default; unused_public_ips exists only with an entry in thresholds."
  type = object({
    create        = optional(bool, false)
    sns_topic_arn = optional(string, null)
    disabled      = optional(set(string), [])
    thresholds    = optional(map(number), {})
  })
  default  = {}
  nullable = false

  validation {
    condition     = !var.alarms.create || var.enabled
    error_message = "alarms.create needs enabled = true: every alarm watches the IPAM."
  }

  validation {
    condition     = var.alarms.sns_topic_arn == null || can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}(\\.fifo)?$", var.alarms.sns_topic_arn))
    error_message = "alarms.sns_topic_arn must be null or an SNS topic ARN. Got \"${coalesce(var.alarms.sns_topic_arn, "null")}\"."
  }

  validation {
    condition     = alltrue([for key in setunion(var.alarms.disabled, keys(var.alarms.thresholds)) : contains(local.alarm_keys, key)])
    error_message = "alarms.disabled or alarms.thresholds has unknown keys: ${join(", ", [for key in setunion(var.alarms.disabled, keys(var.alarms.thresholds)) : key if !contains(local.alarm_keys, key)])}. Allowed with tier = \"${var.tier}\": ${join(", ", local.alarm_keys)}. Alarms on scopes need tier = \"advanced\", which is paid."
  }

  validation {
    condition     = alltrue([for value in values(var.alarms.thresholds) : try(value > 0, false)])
    error_message = "alarms.thresholds must be above 0. Invalid keys: ${join(", ", [for key, value in var.alarms.thresholds : key if !try(value > 0, false)])}."
  }
}
