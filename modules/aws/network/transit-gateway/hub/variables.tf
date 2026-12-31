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
  description = "Last part of the name <application>-<environment>-<name>. Changing it renames in place, except for the flow logs."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_.-]+$", var.name))
    error_message = "name must be non-empty and contain only letters, digits and _ . -. Got \"${var.name}\"."
  }

  validation {
    condition     = length(var.application) + length(var.environment) + length(var.name) + 2 <= 191
    error_message = "The rendered name <application>-<environment>-<name> must be at most 191 characters. Got ${length(var.application) + length(var.environment) + length(var.name) + 2}."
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

variable "description" {
  description = "Description of the transit gateway. Null uses the name."
  type        = string
  default     = null

  validation {
    condition     = var.description == null || try(length(var.description) >= 1 && length(var.description) <= 255, false)
    error_message = "description must be 1 to 255 characters, or null. Got ${try(length(var.description), 0)}."
  }
}

variable "amazon_side_asn" {
  description = "BGP number of the AWS side: 64512 to 65534, or 4200000000 to 4294967294. Give each hub its own, because hubs that you peer should differ. It cannot change while a VPN, Direct Connect or Client VPN is attached."
  type        = number
  default     = 64512
  nullable    = false

  validation {
    condition     = floor(var.amazon_side_asn) == var.amazon_side_asn && ((var.amazon_side_asn >= 64512 && var.amazon_side_asn <= 65534) || (var.amazon_side_asn >= 4200000000 && var.amazon_side_asn <= 4294967294))
    error_message = "amazon_side_asn must be a whole number from 64512 to 65534, or from 4200000000 to 4294967294. Got ${var.amazon_side_asn}."
  }
}

variable "auto_accept_shared_attachments" {
  description = "Accept attachments of other accounts by itself. Off by default: the network team accepts each one in attachments. An accepted attachment still reaches nothing until it has a route table."
  type        = bool
  default     = false
  nullable    = false
}

variable "dns_support" {
  description = "Public DNS names of instances in another attached VPC resolve to private addresses."
  type        = bool
  default     = true
  nullable    = false
}

variable "vpn_ecmp_support" {
  description = "Spread traffic over several VPN tunnels with the same routes. Works only with BGP."
  type        = bool
  default     = true
  nullable    = false
}

variable "security_group_referencing" {
  description = "Inbound rules of a security group can name a security group of another VPC on this hub. The attachment of each VPC must allow it too."
  type        = bool
  default     = false
  nullable    = false
}

variable "encryption_support" {
  description = "Guarantee encryption between VPCs that run VPC Encryption Control in enforce mode. PAID by the hour for each attached VPC. Turning it on can take up to 14 days. Not together with security_group_referencing, peerings, or attachments of the types peering, client-vpn, vpn-concentrator and network-function."
  type        = bool
  default     = false
  nullable    = false

  validation {
    condition     = !(var.encryption_support && var.security_group_referencing)
    error_message = "encryption_support and security_group_referencing cannot both be true. AWS does not support them together."
  }
}

variable "cidr_blocks" {
  description = "Address ranges of the hub itself, IPv4 /24 or larger, IPv6 /64 or larger. Needed only for Client VPN attachments and private VPN. They must not overlap with any network that you connect."
  type        = set(string)
  default     = []
  nullable    = false

  validation {
    condition     = length(var.cidr_blocks) <= 5
    error_message = "cidr_blocks allows at most 5 ranges. Got ${length(var.cidr_blocks)}."
  }

  validation {
    condition     = length([for cidr in var.cidr_blocks : cidr if try(cidrsubnet(cidr, 0, 0) != cidr || tonumber(split("/", cidr)[1]) > (strcontains(cidr, ":") ? 64 : 24) || startswith(cidr, "169.254."), true)]) == 0
    error_message = "cidr_blocks must be network addresses, IPv4 with /24 or larger or IPv6 with /64 or larger, and not in 169.254.0.0/16. Invalid: ${join(", ", [for cidr in var.cidr_blocks : coalesce(cidr, "null") if try(cidrsubnet(cidr, 0, 0) != cidr || tonumber(split("/", cidr)[1]) > (strcontains(cidr, ":") ? 64 : 24) || startswith(cidr, "169.254."), true)])}."
  }
}

variable "route_tables" {
  description = "Names of the route tables to create, such as spokes and inspection. An attachment uses one of them, and can be known in several."
  type        = set(string)
  default     = []
  nullable    = false

  validation {
    condition     = length([for key in var.route_tables : key if !can(regex("^[a-z][a-z0-9_-]{0,63}$", key))]) == 0
    error_message = "route_tables must start with a lowercase letter and have only lowercase letters, digits, _ and -, at most 64. Invalid: ${join(", ", [for key in var.route_tables : coalesce(key, "null") if !can(regex("^[a-z][a-z0-9_-]{0,63}$", key))])}."
  }
}

variable "attachments" {
  description = "Everything that is connected to this hub, by label. id is the attachment. type is vpc, vpn, vpn-concentrator, client-vpn, direct-connect-gateway, peering or network-function. accept = true accepts a vpc attachment of another account, or a peering. route_table is the table that its traffic uses. propagate_to are the tables that learn its addresses."
  type = map(object({
    id           = string
    type         = optional(string, "vpc")
    accept       = optional(bool, false)
    route_table  = optional(string, null)
    propagate_to = optional(set(string), [])
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length([for key, item in var.attachments : key if !can(regex("^[a-z][a-z0-9_-]{0,63}$", key))]) == 0
    error_message = "attachments keys must start with a lowercase letter and have only lowercase letters, digits, _ and -, at most 64. Invalid keys: ${join(", ", [for key, item in var.attachments : key if !can(regex("^[a-z][a-z0-9_-]{0,63}$", key))])}."
  }

  validation {
    condition     = length([for key, item in var.attachments : key if item == null]) == 0
    error_message = "attachments entries must not be null; remove the key instead. Invalid keys: ${join(", ", [for key, item in var.attachments : key if item == null])}."
  }

  validation {
    condition     = length([for key, item in var.attachments : key if !can(regex("^tgw-attach-[0-9a-f]{8,17}$", item.id))]) == 0
    error_message = "attachments[*].id must be the ID of an attachment, such as tgw-attach-0123456789abcdef0. Invalid keys: ${join(", ", [for key, item in var.attachments : key if !can(regex("^tgw-attach-[0-9a-f]{8,17}$", item.id))])}."
  }

  validation {
    condition     = length(distinct([for item in values(var.attachments) : try(item.id, null)])) == length(var.attachments)
    error_message = "attachments[*].id must be different in every entry."
  }

  validation {
    condition     = length([for key, item in var.attachments : key if !try(contains(["vpc", "vpn", "vpn-concentrator", "client-vpn", "direct-connect-gateway", "peering", "network-function"], item.type), false)]) == 0
    error_message = "attachments[*].type must be vpc, vpn, vpn-concentrator, client-vpn, direct-connect-gateway, peering or network-function. Invalid keys: ${join(", ", [for key, item in var.attachments : key if !try(contains(["vpc", "vpn", "vpn-concentrator", "client-vpn", "direct-connect-gateway", "peering", "network-function"], item.type), false)])}."
  }

  validation {
    condition     = length([for key, item in var.attachments : key if try(item.accept && !contains(["vpc", "peering"], item.type), false)]) == 0
    error_message = "attachments[*].accept works only for the types vpc and peering. Accept other types in the console. Invalid keys: ${join(", ", [for key, item in var.attachments : key if try(item.accept && !contains(["vpc", "peering"], item.type), false)])}."
  }

  validation {
    condition     = length([for key, item in var.attachments : key if try(item.route_table != null && !contains(var.route_tables, item.route_table), false)]) == 0
    error_message = "attachments[*].route_table must be one of route_tables. Invalid keys: ${join(", ", [for key, item in var.attachments : key if try(item.route_table != null && !contains(var.route_tables, item.route_table), false)])}."
  }

  validation {
    condition     = length([for key, item in var.attachments : key if try(length(setsubtract(item.propagate_to, var.route_tables)) > 0, false)]) == 0
    error_message = "attachments[*].propagate_to must be in route_tables. Invalid keys: ${join(", ", [for key, item in var.attachments : key if try(length(setsubtract(item.propagate_to, var.route_tables)) > 0, false)])}."
  }

  validation {
    condition     = length([for key, item in var.attachments : key if try(length(item.propagate_to) > 0 && contains(["peering", "network-function"], item.type), false)]) == 0
    error_message = "attachments[*].propagate_to does not work for the types peering and network-function. Use routes. Invalid keys: ${join(", ", [for key, item in var.attachments : key if try(length(item.propagate_to) > 0 && contains(["peering", "network-function"], item.type), false)])}."
  }

  validation {
    condition     = length([for key, item in var.attachments : key if try(item.type == "client-vpn" && length(var.cidr_blocks) == 0, false)]) == 0
    error_message = "attachments of the type client-vpn need cidr_blocks on the hub. Invalid keys: ${join(", ", [for key, item in var.attachments : key if try(item.type == "client-vpn" && length(var.cidr_blocks) == 0, false)])}."
  }

  validation {
    condition     = length([for key, item in var.attachments : key if try(var.encryption_support && contains(["peering", "client-vpn", "vpn-concentrator", "network-function"], item.type), false)]) == 0
    error_message = "attachments of the types peering, client-vpn, vpn-concentrator and network-function do not work with encryption_support. Invalid keys: ${join(", ", [for key, item in var.attachments : key if try(var.encryption_support && contains(["peering", "client-vpn", "vpn-concentrator", "network-function"], item.type), false)])}."
  }
}

variable "peerings" {
  description = "Hubs that this hub asks for a peering, by label: transit_gateway_id, region, and account_id if it is in another account. The other hub accepts it in its attachments. Then add the peering to attachments here too. Changing a field replaces the peering."
  type = map(object({
    transit_gateway_id = string
    region             = string
    account_id         = optional(string, null)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length([for key, item in var.peerings : key if !can(regex("^[a-z][a-z0-9_-]{0,63}$", key))]) == 0
    error_message = "peerings keys must start with a lowercase letter and have only lowercase letters, digits, _ and -, at most 64. Invalid keys: ${join(", ", [for key, item in var.peerings : key if !can(regex("^[a-z][a-z0-9_-]{0,63}$", key))])}."
  }

  validation {
    condition     = length([for key, item in var.peerings : key if item == null]) == 0
    error_message = "peerings entries must not be null; remove the key instead. Invalid keys: ${join(", ", [for key, item in var.peerings : key if item == null])}."
  }

  validation {
    condition     = length([for key, item in var.peerings : key if !can(regex("^tgw-[0-9a-f]{8,17}$", item.transit_gateway_id))]) == 0
    error_message = "peerings[*].transit_gateway_id must be the ID of the other hub, such as tgw-0123456789abcdef0. Invalid keys: ${join(", ", [for key, item in var.peerings : key if !can(regex("^tgw-[0-9a-f]{8,17}$", item.transit_gateway_id))])}."
  }

  validation {
    condition     = length([for key, item in var.peerings : key if !can(regex("^[a-z]{2}(-[a-z]+)+-[0-9]$", item.region))]) == 0
    error_message = "peerings[*].region must be the Region of the other hub, such as eu-west-1. Invalid keys: ${join(", ", [for key, item in var.peerings : key if !can(regex("^[a-z]{2}(-[a-z]+)+-[0-9]$", item.region))])}."
  }

  validation {
    condition     = length([for key, item in var.peerings : key if try(item.account_id != null && !can(regex("^[0-9]{12}$", item.account_id)), false)]) == 0
    error_message = "peerings[*].account_id must have 12 digits. Invalid keys: ${join(", ", [for key, item in var.peerings : key if try(item.account_id != null && !can(regex("^[0-9]{12}$", item.account_id)), false)])}."
  }

  validation {
    condition     = length(distinct([for item in values(var.peerings) : try(item.transit_gateway_id, null)])) == length(var.peerings)
    error_message = "peerings[*].transit_gateway_id must be different in every entry. AWS allows one peering between two hubs."
  }

  validation {
    condition     = !(var.encryption_support && length(var.peerings) > 0)
    error_message = "peerings and encryption_support cannot be used together. AWS does not support it. Keys: ${join(", ", keys(var.peerings))}."
  }
}

variable "routes" {
  description = "Fixed routes in the route tables, by label: route_table, cidr_block (IPv4 or IPv6), and either attachment, a key of attachments, or blackhole = true to drop the traffic."
  type = map(object({
    route_table = string
    cidr_block  = string
    attachment  = optional(string, null)
    blackhole   = optional(bool, false)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length([for key, item in var.routes : key if !can(regex("^[a-z][a-z0-9_-]{0,63}$", key))]) == 0
    error_message = "routes keys must start with a lowercase letter and have only lowercase letters, digits, _ and -, at most 64. Invalid keys: ${join(", ", [for key, item in var.routes : key if !can(regex("^[a-z][a-z0-9_-]{0,63}$", key))])}."
  }

  validation {
    condition     = length([for key, item in var.routes : key if item == null]) == 0
    error_message = "routes entries must not be null; remove the key instead. Invalid keys: ${join(", ", [for key, item in var.routes : key if item == null])}."
  }

  validation {
    condition     = length([for key, item in var.routes : key if !try(contains(var.route_tables, item.route_table), false)]) == 0
    error_message = "routes[*].route_table must be one of route_tables. Invalid keys: ${join(", ", [for key, item in var.routes : key if !try(contains(var.route_tables, item.route_table), false)])}."
  }

  validation {
    condition     = length([for key, item in var.routes : key if try(cidrsubnet(item.cidr_block, 0, 0) != item.cidr_block, true)]) == 0
    error_message = "routes[*].cidr_block must be an IPv4 or IPv6 network address in its short form, such as 10.0.0.0/8 or 2001:db8::/32. Invalid keys: ${join(", ", [for key, item in var.routes : key if try(cidrsubnet(item.cidr_block, 0, 0) != item.cidr_block, true)])}."
  }

  validation {
    condition     = length([for key, item in var.routes : key if try((item.attachment != null) == item.blackhole, false)]) == 0
    error_message = "routes[*] need either attachment or blackhole = true, not both. Invalid keys: ${join(", ", [for key, item in var.routes : key if try((item.attachment != null) == item.blackhole, false)])}."
  }

  validation {
    condition     = length([for key, item in var.routes : key if try(item.attachment != null && !contains(keys(var.attachments), item.attachment), false)]) == 0
    error_message = "routes[*].attachment must be a key of attachments. Invalid keys: ${join(", ", [for key, item in var.routes : key if try(item.attachment != null && !contains(keys(var.attachments), item.attachment), false)])}."
  }

  validation {
    condition     = length(distinct([for item in values(var.routes) : try("${item.route_table} ${item.cidr_block}", "")])) == length(var.routes)
    error_message = "routes must have each cidr_block only once in the same route_table."
  }
}

variable "prefix_list_routes" {
  description = "Like routes, but the destination is a prefix list: route_table, prefix_list_id, and either attachment or blackhole = true."
  type = map(object({
    route_table    = string
    prefix_list_id = string
    attachment     = optional(string, null)
    blackhole      = optional(bool, false)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length([for key, item in var.prefix_list_routes : key if !can(regex("^[a-z][a-z0-9_-]{0,63}$", key))]) == 0
    error_message = "prefix_list_routes keys must start with a lowercase letter and have only lowercase letters, digits, _ and -, at most 64. Invalid keys: ${join(", ", [for key, item in var.prefix_list_routes : key if !can(regex("^[a-z][a-z0-9_-]{0,63}$", key))])}."
  }

  validation {
    condition     = length([for key, item in var.prefix_list_routes : key if item == null]) == 0
    error_message = "prefix_list_routes entries must not be null; remove the key instead. Invalid keys: ${join(", ", [for key, item in var.prefix_list_routes : key if item == null])}."
  }

  validation {
    condition     = length([for key, item in var.prefix_list_routes : key if !try(contains(var.route_tables, item.route_table), false)]) == 0
    error_message = "prefix_list_routes[*].route_table must be one of route_tables. Invalid keys: ${join(", ", [for key, item in var.prefix_list_routes : key if !try(contains(var.route_tables, item.route_table), false)])}."
  }

  validation {
    condition     = length([for key, item in var.prefix_list_routes : key if !can(regex("^pl-[0-9a-f]{8,17}$", item.prefix_list_id))]) == 0
    error_message = "prefix_list_routes[*].prefix_list_id must be the ID of a prefix list, such as pl-0123456789abcdef0. Invalid keys: ${join(", ", [for key, item in var.prefix_list_routes : key if !can(regex("^pl-[0-9a-f]{8,17}$", item.prefix_list_id))])}."
  }

  validation {
    condition     = length([for key, item in var.prefix_list_routes : key if try((item.attachment != null) == item.blackhole, false)]) == 0
    error_message = "prefix_list_routes[*] need either attachment or blackhole = true, not both. Invalid keys: ${join(", ", [for key, item in var.prefix_list_routes : key if try((item.attachment != null) == item.blackhole, false)])}."
  }

  validation {
    condition     = length([for key, item in var.prefix_list_routes : key if try(item.attachment != null && !contains(keys(var.attachments), item.attachment), false)]) == 0
    error_message = "prefix_list_routes[*].attachment must be a key of attachments. Invalid keys: ${join(", ", [for key, item in var.prefix_list_routes : key if try(item.attachment != null && !contains(keys(var.attachments), item.attachment), false)])}."
  }

  validation {
    condition     = length(distinct([for item in values(var.prefix_list_routes) : try("${item.route_table} ${item.prefix_list_id}", "")])) == length(var.prefix_list_routes)
    error_message = "prefix_list_routes must have each prefix_list_id only once in the same route_table."
  }
}

variable "metering" {
  description = "Who pays for the traffic, off by default: then the sender pays. rules, by label, say who pays for which traffic, and the lowest number that matches wins. middlebox_attachments are keys of attachments that lead to firewalls. It does not change who pays per hour."
  type = object({
    create                = optional(bool, false)
    middlebox_attachments = optional(set(string), [])
    rules = optional(map(object({
      number                 = number
      charge                 = string
      source_type            = optional(string, null)
      source_attachment      = optional(string, null)
      source_cidr_block      = optional(string, null)
      source_ports           = optional(string, null)
      destination_type       = optional(string, null)
      destination_attachment = optional(string, null)
      destination_cidr_block = optional(string, null)
      destination_ports      = optional(string, null)
      protocol               = optional(number, null)
    })), {})
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.metering.create || (length(var.metering.rules) == 0 && length(var.metering.middlebox_attachments) == 0)
    error_message = "metering.rules and metering.middlebox_attachments need metering.create = true."
  }

  validation {
    condition     = length(var.metering.middlebox_attachments) <= 10 && alltrue([for key in var.metering.middlebox_attachments : try(contains(["vpc", "vpn", "network-function"], var.attachments[key].type), false)])
    error_message = "metering.middlebox_attachments must be at most 10 keys of attachments, of the type vpc, vpn or network-function. Got: ${join(", ", var.metering.middlebox_attachments)}."
  }

  validation {
    condition     = length(var.metering.rules) <= 50
    error_message = "metering.rules allows at most 50 rules. Got ${length(var.metering.rules)}."
  }

  validation {
    condition     = length([for key, item in var.metering.rules : key if !can(regex("^[a-z][a-z0-9_-]{0,63}$", key))]) == 0
    error_message = "metering.rules keys must start with a lowercase letter and have only lowercase letters, digits, _ and -, at most 64. Invalid keys: ${join(", ", [for key, item in var.metering.rules : key if !can(regex("^[a-z][a-z0-9_-]{0,63}$", key))])}."
  }

  validation {
    condition     = length([for key, item in var.metering.rules : key if item == null]) == 0
    error_message = "metering.rules entries must not be null; remove the key instead. Invalid keys: ${join(", ", [for key, item in var.metering.rules : key if item == null])}."
  }

  validation {
    condition     = length([for key, item in var.metering.rules : key if !try(item.number >= 1 && item.number <= 32766 && floor(item.number) == item.number, false)]) == 0
    error_message = "metering.rules[*].number must be a whole number from 1 to 32766. Invalid keys: ${join(", ", [for key, item in var.metering.rules : key if !try(item.number >= 1 && item.number <= 32766 && floor(item.number) == item.number, false)])}."
  }

  validation {
    condition     = length(distinct([for item in values(var.metering.rules) : try(item.number, null)])) == length(var.metering.rules)
    error_message = "metering.rules[*].number must be different in every rule."
  }

  validation {
    condition     = length([for key, item in var.metering.rules : key if !try(contains(["source-attachment-owner", "destination-attachment-owner", "transit-gateway-owner"], item.charge), false)]) == 0
    error_message = "metering.rules[*].charge must be source-attachment-owner, destination-attachment-owner or transit-gateway-owner. Invalid keys: ${join(", ", [for key, item in var.metering.rules : key if !try(contains(["source-attachment-owner", "destination-attachment-owner", "transit-gateway-owner"], item.charge), false)])}."
  }

  validation {
    condition     = length([for key, item in var.metering.rules : key if try(length(setsubtract(compact([item.source_type, item.destination_type]), ["vpc", "vpn", "vpn-concentrator", "client-vpn", "direct-connect-gateway", "peering", "network-function"])) > 0, false)]) == 0
    error_message = "metering.rules[*].source_type and destination_type must be one of the types of attachments. Invalid keys: ${join(", ", [for key, item in var.metering.rules : key if try(length(setsubtract(compact([item.source_type, item.destination_type]), ["vpc", "vpn", "vpn-concentrator", "client-vpn", "direct-connect-gateway", "peering", "network-function"])) > 0, false)])}."
  }

  validation {
    condition     = length([for key, item in var.metering.rules : key if try(length(setsubtract(compact([item.source_attachment, item.destination_attachment]), keys(var.attachments))) > 0, false)]) == 0
    error_message = "metering.rules[*].source_attachment and destination_attachment must be keys of attachments. Invalid keys: ${join(", ", [for key, item in var.metering.rules : key if try(length(setsubtract(compact([item.source_attachment, item.destination_attachment]), keys(var.attachments))) > 0, false)])}."
  }

  validation {
    condition     = length([for key, item in var.metering.rules : key if try((item.source_attachment != null && item.source_type != null) || (item.destination_attachment != null && item.destination_type != null), false)]) == 0
    error_message = "metering.rules[*] take an attachment or a type on each side, not both. Invalid keys: ${join(", ", [for key, item in var.metering.rules : key if try((item.source_attachment != null && item.source_type != null) || (item.destination_attachment != null && item.destination_type != null), false)])}."
  }

  validation {
    condition     = length([for key, item in var.metering.rules : key if try(anytrue([for cidr in compact([item.source_cidr_block, item.destination_cidr_block]) : try(cidrsubnet(cidr, 0, 0) != cidr, true)]), false)]) == 0
    error_message = "metering.rules[*].source_cidr_block and destination_cidr_block must be network addresses such as 10.0.0.0/8. Invalid keys: ${join(", ", [for key, item in var.metering.rules : key if try(anytrue([for cidr in compact([item.source_cidr_block, item.destination_cidr_block]) : try(cidrsubnet(cidr, 0, 0) != cidr, true)]), false)])}."
  }

  validation {
    condition     = length([for key, item in var.metering.rules : key if try(!alltrue([for value in compact([item.source_ports, item.destination_ports]) : can(regex("^[0-9]{1,5}(-[0-9]{1,5})?$", value)) && alltrue([for port in split("-", value) : tonumber(port) <= 65535]) && tonumber(split("-", value)[0]) <= tonumber(reverse(split("-", value))[0])]), false)]) == 0
    error_message = "metering.rules[*].source_ports and destination_ports must be a port or a range, such as 443 or 1024-65535. Invalid keys: ${join(", ", [for key, item in var.metering.rules : key if try(!alltrue([for value in compact([item.source_ports, item.destination_ports]) : can(regex("^[0-9]{1,5}(-[0-9]{1,5})?$", value)) && alltrue([for port in split("-", value) : tonumber(port) <= 65535]) && tonumber(split("-", value)[0]) <= tonumber(reverse(split("-", value))[0])]), false)])}."
  }

  validation {
    condition     = length([for key, item in var.metering.rules : key if try(item.protocol != null && !(item.protocol >= 0 && item.protocol <= 255 && floor(item.protocol) == item.protocol), false)]) == 0
    error_message = "metering.rules[*].protocol must be a protocol number from 0 to 255, such as 6 for TCP. Invalid keys: ${join(", ", [for key, item in var.metering.rules : key if try(item.protocol != null && !(item.protocol >= 0 && item.protocol <= 255 && floor(item.protocol) == item.protocol), false)])}."
  }
}

variable "flow_logs" {
  description = "Flow logs of the whole hub to CloudWatch Logs, off by default. retention_in_days is 3. The module makes the role that writes them, with managed_policy_arns and permissions_boundary_arn, unless you give your own in role."
  type = object({
    create                   = optional(bool, false)
    retention_in_days        = optional(number, 3)
    role                     = optional(object({ arn = string }), null)
    managed_policy_arns      = optional(list(string), [])
    permissions_boundary_arn = optional(string, null)
  })
  default  = {}
  nullable = false

  validation {
    condition     = contains([0, 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, 3653], var.flow_logs.retention_in_days)
    error_message = "flow_logs.retention_in_days must be 0 (never expire), 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288 or 3653. Got ${var.flow_logs.retention_in_days}."
  }

  validation {
    condition     = var.flow_logs.role == null || try(can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/.+$", var.flow_logs.role.arn)), false)
    error_message = "flow_logs.role.arn must be the ARN of an IAM role."
  }

  validation {
    condition     = var.flow_logs.role == null || (length(var.flow_logs.managed_policy_arns) == 0 && var.flow_logs.permissions_boundary_arn == null)
    error_message = "flow_logs.managed_policy_arns and permissions_boundary_arn are for the role that the module makes. Leave them out with flow_logs.role."
  }
}

variable "encryption" {
  description = "Encryption of the log group of flow_logs: customer_key uses kms_key_arn, aws_key uses a key that AWS owns."
  type        = string
  default     = "customer_key"
  nullable    = false

  validation {
    condition     = contains(["customer_key", "aws_key"], var.encryption)
    error_message = "encryption must be customer_key or aws_key. Got \"${var.encryption}\"."
  }
}

variable "kms_key_arn" {
  description = "ARN of your key for the log group. Needed only when flow_logs.create is true and encryption is customer_key. Its policy must allow CloudWatch Logs. Create it with security/kms."
  type        = string
  default     = null

  validation {
    condition     = var.kms_key_arn == null || can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/([0-9a-f-]{36}|mrk-[0-9a-f]{32})$", var.kms_key_arn))
    error_message = "kms_key_arn must be a KMS key ARN. Key IDs and aliases are not accepted. Got \"${coalesce(var.kms_key_arn, "null")}\"."
  }

  validation {
    condition     = (var.flow_logs.create && var.encryption == "customer_key") == (var.kms_key_arn != null)
    error_message = "kms_key_arn is needed exactly when flow_logs.create is true and encryption is customer_key."
  }
}

variable "alarms" {
  description = "CloudWatch alarms, off by default. An alarm exists only with an entry in thresholds, because only you know what is normal. Keys: packets_dropped_no_route, packets_dropped_blackhole, packets_dropped_ttl_expired, bytes_in. Each value is a sum over 5 minutes. disabled skips single keys."
  type = object({
    create        = optional(bool, false)
    sns_topic_arn = optional(string, null)
    disabled      = optional(set(string), [])
    thresholds    = optional(map(number), {})
  })
  default  = {}
  nullable = false

  validation {
    condition     = length(setsubtract(setunion(keys(var.alarms.thresholds), var.alarms.disabled), ["packets_dropped_no_route", "packets_dropped_blackhole", "packets_dropped_ttl_expired", "bytes_in"])) == 0
    error_message = "alarms.thresholds and alarms.disabled allow packets_dropped_no_route, packets_dropped_blackhole, packets_dropped_ttl_expired and bytes_in. Unknown: ${join(", ", setsubtract(setunion(keys(var.alarms.thresholds), var.alarms.disabled), ["packets_dropped_no_route", "packets_dropped_blackhole", "packets_dropped_ttl_expired", "bytes_in"]))}."
  }

  validation {
    condition     = alltrue([for threshold in values(var.alarms.thresholds) : try(threshold >= 0, false)])
    error_message = "alarms.thresholds must be 0 or more. Invalid keys: ${join(", ", [for key, threshold in var.alarms.thresholds : key if !try(threshold >= 0, false)])}."
  }

  validation {
    condition     = !var.alarms.create || length(var.alarms.thresholds) > 0
    error_message = "alarms.create = true needs at least one entry in alarms.thresholds. Without a threshold there is no alarm."
  }

  validation {
    condition     = var.alarms.sns_topic_arn == null || can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}$", var.alarms.sns_topic_arn))
    error_message = "alarms.sns_topic_arn must be the ARN of a standard SNS topic. Got \"${coalesce(var.alarms.sns_topic_arn, "null")}\"."
  }
}
