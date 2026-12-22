variable "application" {
  description = "Application name. The rendered name is <application>-<environment>-<name>."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]{0,30}[a-z0-9]$", var.application))
    error_message = "application must be 2 to 32 characters: lowercase letters, digits and hyphens, not starting or ending with a hyphen. Got \"${var.application}\"."
  }
}

variable "environment" {
  description = "Environment label: dev, staging or prod. A label only; no default or check depends on it."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "environment must be one of dev, staging or prod. Got \"${var.environment}\"."
  }
}

variable "name" {
  description = "Name of this transit gateway within the application and environment. The rendered name is <application>-<environment>-<name>."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]{0,30}[a-z0-9]$", var.name))
    error_message = "name must be 2 to 32 characters: lowercase letters, digits and hyphens, not starting or ending with a hyphen. Got \"${var.name}\"."
  }
}

variable "tags" {
  description = "Caller tags. Merged before the governance tags, so the governance tags win on a key collision."
  type        = map(string)
  default     = {}
  nullable    = false
}

variable "description" {
  description = "Description of the transit gateway."
  type        = string
  default     = null
}

variable "amazon_side_asn" {
  description = "Private BGP ASN on the Amazon side of the transit gateway. Valid: 64512 to 65534 or 4200000000 to 4294967294."
  type        = number
  default     = 64512

  validation {
    condition     = (var.amazon_side_asn >= 64512 && var.amazon_side_asn <= 65534) || (var.amazon_side_asn >= 4200000000 && var.amazon_side_asn <= 4294967294)
    error_message = "amazon_side_asn must be 64512 to 65534 or 4200000000 to 4294967294. Got ${var.amazon_side_asn}."
  }
}

variable "auto_accept_shared_attachments" {
  description = "enable or disable automatic acceptance of attachments shared from other accounts. Off by default."
  type        = string
  default     = "disable"

  validation {
    condition     = contains(["enable", "disable"], var.auto_accept_shared_attachments)
    error_message = "auto_accept_shared_attachments must be \"enable\" or \"disable\". Got \"${var.auto_accept_shared_attachments}\"."
  }
}

variable "dns_support" {
  description = "enable or disable DNS resolution across attached VPCs."
  type        = string
  default     = "enable"

  validation {
    condition     = contains(["enable", "disable"], var.dns_support)
    error_message = "dns_support must be \"enable\" or \"disable\". Got \"${var.dns_support}\"."
  }
}

variable "vpn_ecmp_support" {
  description = "enable or disable equal-cost multi-path routing for VPN attachments."
  type        = string
  default     = "enable"

  validation {
    condition     = contains(["enable", "disable"], var.vpn_ecmp_support)
    error_message = "vpn_ecmp_support must be \"enable\" or \"disable\". Got \"${var.vpn_ecmp_support}\"."
  }
}

variable "route_tables" {
  description = "Transit gateway route tables, keyed by a stable name (lowercase letters, digits and hyphens). Each table is named <rendered name>-<key>."
  type = map(object({
    tags = optional(map(string), {})
  }))
  default = {}

  validation {
    condition     = alltrue([for key in keys(var.route_tables) : can(regex("^[a-z0-9][a-z0-9-]{0,62}$", key))])
    error_message = "route_tables keys must be lowercase letters, digits and hyphens (1 to 63 characters). Got ${jsonencode(keys(var.route_tables))}."
  }
}

variable "vpc_attachments" {
  description = "VPC attachments, keyed by a stable name. route_table is a key of route_tables to associate with; propagate_to lists keys of route_tables to propagate into. Null route_table means no association (the module never uses the default route table)."
  type = map(object({
    vpc_id                 = string
    subnet_ids             = list(string)
    appliance_mode_support = optional(string, "disable")
    dns_support            = optional(string, "enable")
    ipv6_support           = optional(string, "disable")
    route_table            = optional(string)
    propagate_to           = optional(list(string), [])
    tags                   = optional(map(string), {})
  }))
  default = {}

  validation {
    condition     = alltrue([for a in values(var.vpc_attachments) : can(regex("^vpc-[0-9a-f]{8,17}$", a.vpc_id))])
    error_message = "vpc_attachments.*.vpc_id must be a VPC ID (vpc-...)."
  }

  validation {
    condition     = alltrue([for a in values(var.vpc_attachments) : length(a.subnet_ids) > 0 && alltrue([for s in a.subnet_ids : can(regex("^subnet-[0-9a-f]{8,17}$", s))])])
    error_message = "vpc_attachments.*.subnet_ids must hold at least one subnet ID (subnet-...), one per Availability Zone the attachment uses."
  }

  validation {
    condition     = alltrue([for a in values(var.vpc_attachments) : a.appliance_mode_support == null || contains(["enable", "disable"], a.appliance_mode_support)])
    error_message = "vpc_attachments.*.appliance_mode_support must be \"enable\" or \"disable\"."
  }
}

variable "routes" {
  description = "Transit gateway routes, keyed by a stable name. Each route is in one route table (key of route_tables) and targets exactly one of: a VPC attachment (key of vpc_attachments) or a blackhole (blackhole = true). No default route (0.0.0.0/0) is added unless the caller lists it."
  type = map(object({
    route_table            = string
    destination_cidr_block = string
    vpc_attachment         = optional(string)
    blackhole              = optional(bool, false)
  }))
  default = {}

  validation {
    condition     = alltrue([for r in values(var.routes) : can(cidrnetmask(r.destination_cidr_block)) && cidrsubnet(r.destination_cidr_block, 0, 0) == r.destination_cidr_block])
    error_message = "routes.*.destination_cidr_block must be an IPv4 CIDR in canonical form (for example 10.0.0.0/16, not 10.0.5.3/16)."
  }

  validation {
    condition     = alltrue([for r in values(var.routes) : r.blackhole ? r.vpc_attachment == null : r.vpc_attachment != null])
    error_message = "Each route must set exactly one target: vpc_attachment (a key of vpc_attachments), or blackhole = true with vpc_attachment unset."
  }
}

variable "ram" {
  description = "Optional AWS RAM share of the transit gateway. Off by default. principals are 12-digit account IDs or AWS Organizations (organization or OU) ARNs; principals require create = true."
  type = object({
    create                    = optional(bool, false)
    allow_external_principals = optional(bool, false)
    principals                = optional(list(string), [])
  })
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for p in var.ram.principals : can(regex("^[0-9]{12}$|^arn:aws[a-z-]*:organizations::[0-9]{12}:(organization|ou)/", p))])
    error_message = "ram.principals must be 12-digit account IDs or AWS Organizations ARNs (organization/ or ou/)."
  }

  validation {
    condition     = var.ram.create || length(var.ram.principals) == 0
    error_message = "ram.principals is set but ram.create is false. Set ram.create = true to share the transit gateway."
  }
}
