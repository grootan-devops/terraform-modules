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
  description = "Last part of the name <application>-<environment>-<name>. Changing it replaces every connection; see the README."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_.-]+$", var.name))
    error_message = "name must be non-empty and contain only letters, digits and _ . -. Got \"${var.name}\"."
  }

  validation {
    condition     = length(var.application) + length(var.environment) + length(var.name) + 2 <= 191
    error_message = "The rendered name <application>-<environment>-<name> must be at most 191 characters, which leaves room for the label of a connection. Got ${length(var.application) + length(var.environment) + length(var.name) + 2}."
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
    condition     = alltrue([for key, value in var.tags : can(regex("^[a-zA-Z0-9 +=._:/@-]{1,128}$", key)) && try(length(value) >= 1 && length(value) <= 256, false)])
    error_message = "tags keys must be 1 to 128 letters, digits, spaces and + = . _ : / @ -, and values 1 to 256 characters (CloudFormation takes no empty value). Invalid keys: ${join(", ", [for key, value in var.tags : key if !(can(regex("^[a-zA-Z0-9 +=._:/@-]{1,128}$", key)) && try(length(value) >= 1 && length(value) <= 256, false))])}."
  }

  validation {
    condition     = alltrue([for key in keys(var.tags) : !startswith(lower(key), "aws:")])
    error_message = "tags keys must not start with aws: in any case (reserved by AWS). Invalid: ${join(", ", [for key in keys(var.tags) : key if startswith(lower(key), "aws:")])}."
  }
}

variable "target" {
  description = "Where the VPN ends. type is virtual_private_gateway, with vpc_id, and amazon_side_asn (64512 by default); transit_gateway, with transit_gateway_id; vpn_concentrator, with transit_gateway_id; or cloud_wan, with core_network_id. See the README before you change it."
  type = object({
    type               = string
    vpc_id             = optional(string, null)
    amazon_side_asn    = optional(number, null)
    transit_gateway_id = optional(string, null)
    core_network_id    = optional(string, null)
  })
  nullable = false

  validation {
    condition     = contains(["virtual_private_gateway", "transit_gateway", "vpn_concentrator", "cloud_wan"], var.target.type)
    error_message = "target.type must be virtual_private_gateway, transit_gateway, vpn_concentrator or cloud_wan. Got \"${coalesce(var.target.type, "null")}\"."
  }

  validation {
    condition     = (var.target.type == "virtual_private_gateway") == (var.target.vpc_id != null)
    error_message = "target.vpc_id is needed with the type virtual_private_gateway, and not allowed with any other."
  }

  validation {
    condition     = contains(["transit_gateway", "vpn_concentrator"], var.target.type) == (var.target.transit_gateway_id != null)
    error_message = "target.transit_gateway_id is needed with the types transit_gateway and vpn_concentrator, and not allowed with any other."
  }

  validation {
    condition     = (var.target.type == "cloud_wan") == (var.target.core_network_id != null)
    error_message = "target.core_network_id is needed with the type cloud_wan, and not allowed with any other."
  }

  validation {
    condition     = var.target.vpc_id == null || can(regex("^vpc-[0-9a-f]{8,17}$", var.target.vpc_id))
    error_message = "target.vpc_id must be an ID such as vpc-0123456789abcdef0. Got \"${coalesce(var.target.vpc_id, "null")}\"."
  }

  validation {
    condition     = var.target.transit_gateway_id == null || can(regex("^tgw-[0-9a-f]{8,17}$", var.target.transit_gateway_id))
    error_message = "target.transit_gateway_id must be an ID such as tgw-0123456789abcdef0. Got \"${coalesce(var.target.transit_gateway_id, "null")}\"."
  }

  validation {
    condition     = var.target.core_network_id == null || can(regex("^core-network-[0-9a-f]{8,17}$", var.target.core_network_id))
    error_message = "target.core_network_id must be an ID such as core-network-0123456789abcdef0. Got \"${coalesce(var.target.core_network_id, "null")}\"."
  }

  validation {
    condition     = var.target.amazon_side_asn == null || try(var.target.type == "virtual_private_gateway" && floor(var.target.amazon_side_asn) == var.target.amazon_side_asn && ((var.target.amazon_side_asn >= 64512 && var.target.amazon_side_asn <= 65534) || (var.target.amazon_side_asn >= 4200000000 && var.target.amazon_side_asn <= 4294967294)), false)
    error_message = "target.amazon_side_asn works only with the type virtual_private_gateway, and must be a whole number from 64512 to 65534, or from 4200000000 to 4294967294. A transit gateway and Cloud WAN have their own number."
  }
}

variable "connections" {
  description = "One entry for each device in an office, by label. ip_address and bgp_asn are those of the device. preshared_key_secret names your secret in Secrets Manager with both keys, or use certificate_arn. routing is bgp, or static with static_routes. tunnel_options change both tunnels, for old devices. Every field is in the README, with what a change interrupts. A new label makes a new connection, with new addresses."
  type = map(object({
    ip_address      = optional(string, null)
    bgp_asn         = optional(number, null)
    certificate_arn = optional(string, null)
    preshared_key_secret = optional(object({
      arn         = string
      version_id  = optional(string, null)
      tunnel1_key = optional(string, "tunnel1")
      tunnel2_key = optional(string, "tunnel2")
    }), null)
    routing                        = optional(string, "bgp")
    static_routes                  = optional(set(string), [])
    office_cidr_block              = optional(string, null)
    aws_cidr_block                 = optional(string, null)
    ip_version                     = optional(string, "ipv4")
    bandwidth                      = optional(string, "standard")
    acceleration                   = optional(bool, false)
    direct_connect                 = optional(object({ attachment_id = string }), null)
    tunnel_inside_cidr_blocks      = optional(list(string), null)
    tunnel_inside_ipv6_cidr_blocks = optional(list(string), null)
    tunnel_options = optional(object({
      ike_versions            = optional(set(string), ["ikev2"])
      encryption_algorithms   = optional(set(string), ["AES256-GCM-16"])
      integrity_algorithms    = optional(set(string), ["SHA2-256", "SHA2-384", "SHA2-512"])
      dh_groups               = optional(set(number), [19, 20, 21])
      phase1_lifetime_seconds = optional(number, 28800)
      phase2_lifetime_seconds = optional(number, 3600)
      rekey_margin_seconds    = optional(number, 270)
      replay_window_size      = optional(number, 1024)
      startup_action          = optional(string, "add")
      dpd_timeout_action      = optional(string, "clear")
      dpd_timeout_seconds     = optional(number, 30)
      maintenance_control     = optional(bool, false)
    }), {})
    tags = optional(map(string), {})
  }))
  nullable = false

  validation {
    condition     = length([for key, item in var.connections : key if !can(regex("^[a-z][a-z0-9_-]{0,31}$", key))]) == 0
    error_message = "connections keys must start with a lowercase letter and have only lowercase letters, digits, _ and -, at most 32. Invalid keys: ${join(", ", [for key, item in var.connections : key if !can(regex("^[a-z][a-z0-9_-]{0,31}$", key))])}."
  }

  validation {
    condition     = length([for key, item in var.connections : key if item == null]) == 0
    error_message = "connections entries must not be null; remove the key instead. Invalid keys: ${join(", ", [for key, item in var.connections : key if item == null])}."
  }

  validation {
    condition     = length([for key, item in var.connections : key if try(item.ip_address != null && !can(cidrnetmask("${item.ip_address}/32")), false)]) == 0
    error_message = "connections[*].ip_address must be an IPv4 address, such as 198.51.100.10. Invalid keys: ${join(", ", [for key, item in var.connections : key if try(item.ip_address != null && !can(cidrnetmask("${item.ip_address}/32")), false)])}."
  }

  validation {
    condition     = length([for key, item in var.connections : key if try(item.ip_address == null && (item.certificate_arn == null || item.direct_connect != null || item.bandwidth == "large" || item.tunnel_options.startup_action == "start"), false)]) == 0
    error_message = "connections[*].ip_address is needed. Only a connection with certificate_arn can leave it out, and not with direct_connect, bandwidth = large or startup_action = start. Invalid keys: ${join(", ", [for key, item in var.connections : key if try(item.ip_address == null && (item.certificate_arn == null || item.direct_connect != null || item.bandwidth == "large" || item.tunnel_options.startup_action == "start"), false)])}."
  }

  validation {
    condition     = length([for key, item in var.connections : key if try(item.ip_address != null && can(regex("^(10|192\\.168|172\\.(1[6-9]|2[0-9]|3[01])|100\\.(6[4-9]|[7-9][0-9]|1[01][0-9]|12[0-7]))\\.", item.ip_address)) != (item.direct_connect != null), false)]) == 0
    error_message = "connections[*].ip_address must be a private address with direct_connect, and a public one without it. Behind NAT, use the public address of the NAT device. Invalid keys: ${join(", ", [for key, item in var.connections : key if try(item.ip_address != null && can(regex("^(10|192\\.168|172\\.(1[6-9]|2[0-9]|3[01])|100\\.(6[4-9]|[7-9][0-9]|1[01][0-9]|12[0-7]))\\.", item.ip_address)) != (item.direct_connect != null), false)])}."
  }

  validation {
    condition     = length([for key, item in var.connections : key if try(item.routing == "bgp" && item.bgp_asn == null, false)]) == 0
    error_message = "connections[*].bgp_asn is needed with routing = bgp. Invalid keys: ${join(", ", [for key, item in var.connections : key if try(item.routing == "bgp" && item.bgp_asn == null, false)])}."
  }

  validation {
    condition     = length([for key, item in var.connections : key if try(item.bgp_asn != null && !(floor(item.bgp_asn) == item.bgp_asn && item.bgp_asn >= 1 && item.bgp_asn <= 4294967295 && item.bgp_asn != 7224), false)]) == 0
    error_message = "connections[*].bgp_asn must be a whole number from 1 to 4294967295, and not 7224, which AWS uses. Invalid keys: ${join(", ", [for key, item in var.connections : key if try(item.bgp_asn != null && !(floor(item.bgp_asn) == item.bgp_asn && item.bgp_asn >= 1 && item.bgp_asn <= 4294967295 && item.bgp_asn != 7224), false)])}."
  }

  validation {
    condition     = length([for key, item in var.connections : key if try(item.certificate_arn != null && !can(regex("^arn:aws[a-z-]*:acm:[a-z0-9-]+:[0-9]{12}:certificate/.+$", item.certificate_arn)), false)]) == 0
    error_message = "connections[*].certificate_arn must be the ARN of a private certificate in ACM. Invalid keys: ${join(", ", [for key, item in var.connections : key if try(item.certificate_arn != null && !can(regex("^arn:aws[a-z-]*:acm:[a-z0-9-]+:[0-9]{12}:certificate/.+$", item.certificate_arn)), false)])}."
  }

  validation {
    condition     = length([for key, item in var.connections : key if try((item.certificate_arn == null) == (item.preshared_key_secret == null), false)]) == 0
    error_message = "connections[*] needs exactly one of preshared_key_secret and certificate_arn. Invalid keys: ${join(", ", [for key, item in var.connections : key if try((item.certificate_arn == null) == (item.preshared_key_secret == null), false)])}."
  }

  validation {
    condition     = length([for key, item in var.connections : key if try(item.preshared_key_secret != null && !can(regex("^arn:aws[a-z-]*:secretsmanager:[a-z0-9-]+:[0-9]{12}:secret:[A-Za-z0-9/_+=.@-]+$", item.preshared_key_secret.arn)), false)]) == 0
    error_message = "connections[*].preshared_key_secret.arn must be the ARN of a secret of your own in Secrets Manager. A secret that AWS made for a VPN (s2svpn!) is not accepted. Invalid keys: ${join(", ", [for key, item in var.connections : key if try(item.preshared_key_secret != null && !can(regex("^arn:aws[a-z-]*:secretsmanager:[a-z0-9-]+:[0-9]{12}:secret:[A-Za-z0-9/_+=.@-]+$", item.preshared_key_secret.arn)), false)])}."
  }

  validation {
    condition     = length([for key, item in var.connections : key if try(item.preshared_key_secret.version_id != null && !can(regex("^[A-Za-z0-9-]{32,64}$", item.preshared_key_secret.version_id)), false)]) == 0
    error_message = "connections[*].preshared_key_secret.version_id must be the ID of a version of the secret, 32 to 64 letters, digits and -. A label such as AWSCURRENT is not accepted. Invalid keys: ${join(", ", [for key, item in var.connections : key if try(item.preshared_key_secret.version_id != null && !can(regex("^[A-Za-z0-9-]{32,64}$", item.preshared_key_secret.version_id)), false)])}."
  }

  validation {
    condition     = length([for key, item in var.connections : key if try(item.preshared_key_secret != null && !(can(regex("^[A-Za-z0-9_.-]{1,128}$", item.preshared_key_secret.tunnel1_key)) && can(regex("^[A-Za-z0-9_.-]{1,128}$", item.preshared_key_secret.tunnel2_key))), false)]) == 0
    error_message = "connections[*].preshared_key_secret.tunnel1_key and tunnel2_key are the names of the keys in the JSON of the secret, 1 to 128 letters, digits and _ . -. Never write the key itself here. Invalid keys: ${join(", ", [for key, item in var.connections : key if try(item.preshared_key_secret != null && !(can(regex("^[A-Za-z0-9_.-]{1,128}$", item.preshared_key_secret.tunnel1_key)) && can(regex("^[A-Za-z0-9_.-]{1,128}$", item.preshared_key_secret.tunnel2_key))), false)])}."
  }

  validation {
    condition     = length([for key, item in var.connections : key if !try(contains(["bgp", "static"], item.routing), false)]) == 0
    error_message = "connections[*].routing must be bgp or static. Invalid keys: ${join(", ", [for key, item in var.connections : key if !try(contains(["bgp", "static"], item.routing), false)])}."
  }

  validation {
    condition     = length([for key, item in var.connections : key if try(item.routing == "static" && !contains(["virtual_private_gateway", "transit_gateway"], var.target.type), false)]) == 0
    error_message = "connections[*].routing = static does not work with the target types vpn_concentrator and cloud_wan. They take only BGP. Invalid keys: ${join(", ", [for key, item in var.connections : key if try(item.routing == "static" && !contains(["virtual_private_gateway", "transit_gateway"], var.target.type), false)])}."
  }

  validation {
    condition     = length([for key, item in var.connections : key if try((item.routing == "static" && var.target.type == "virtual_private_gateway") != (length(item.static_routes) > 0), false)]) == 0
    error_message = "connections[*].static_routes are needed with routing = static on a virtual_private_gateway, and not allowed otherwise. With a transit gateway, write them in routes of network/transit-gateway/hub. Invalid keys: ${join(", ", [for key, item in var.connections : key if try((item.routing == "static" && var.target.type == "virtual_private_gateway") != (length(item.static_routes) > 0), false)])}."
  }

  validation {
    condition     = length([for key, item in var.connections : key if try(length([for cidr in item.static_routes : 1 if !try(can(cidrnetmask(cidr)) && cidrsubnet(cidr, 0, 0) == cidr, false)]) > 0, false)]) == 0
    error_message = "connections[*].static_routes must be IPv4 network addresses, such as 192.168.0.0/16. Invalid keys: ${join(", ", [for key, item in var.connections : key if try(length([for cidr in item.static_routes : 1 if !try(can(cidrnetmask(cidr)) && cidrsubnet(cidr, 0, 0) == cidr, false)]) > 0, false)])}."
  }

  validation {
    condition     = length([for key, item in var.connections : key if !try(contains(["ipv4", "ipv6"], item.ip_version), false)]) == 0
    error_message = "connections[*].ip_version must be ipv4 or ipv6. Invalid keys: ${join(", ", [for key, item in var.connections : key if !try(contains(["ipv4", "ipv6"], item.ip_version), false)])}."
  }

  validation {
    condition     = length([for key, item in var.connections : key if try(item.ip_version == "ipv6" && var.target.type == "virtual_private_gateway", false)]) == 0
    error_message = "connections[*].ip_version = ipv6 does not work with a virtual_private_gateway. Invalid keys: ${join(", ", [for key, item in var.connections : key if try(item.ip_version == "ipv6" && var.target.type == "virtual_private_gateway", false)])}."
  }

  validation {
    condition     = length([for key, item in var.connections : key if try(length([for cidr in compact([item.office_cidr_block, item.aws_cidr_block]) : 1 if try(cidrsubnet(cidr, 0, 0) != cidr || strcontains(cidr, ":") != (item.ip_version == "ipv6"), true)]) > 0, false)]) == 0
    error_message = "connections[*].office_cidr_block and aws_cidr_block must be network addresses of the ip_version, such as 10.0.0.0/8. Invalid keys: ${join(", ", [for key, item in var.connections : key if try(length([for cidr in compact([item.office_cidr_block, item.aws_cidr_block]) : 1 if try(cidrsubnet(cidr, 0, 0) != cidr || strcontains(cidr, ":") != (item.ip_version == "ipv6"), true)]) > 0, false)])}."
  }

  validation {
    condition     = length([for key, item in var.connections : key if !try(contains(["standard", "large"], item.bandwidth), false)]) == 0
    error_message = "connections[*].bandwidth must be standard or large. Invalid keys: ${join(", ", [for key, item in var.connections : key if !try(contains(["standard", "large"], item.bandwidth), false)])}."
  }

  validation {
    condition     = length([for key, item in var.connections : key if try(item.bandwidth == "large" && (item.acceleration || !contains(["transit_gateway", "cloud_wan"], var.target.type)), false)]) == 0
    error_message = "connections[*].bandwidth = large works only with a transit_gateway or cloud_wan, and not with acceleration. Invalid keys: ${join(", ", [for key, item in var.connections : key if try(item.bandwidth == "large" && (item.acceleration || !contains(["transit_gateway", "cloud_wan"], var.target.type)), false)])}."
  }

  validation {
    condition     = length([for key, item in var.connections : key if try(item.acceleration && (var.target.type != "transit_gateway" || item.direct_connect != null || item.tunnel_options.startup_action == "start" || item.tunnel_options.dpd_timeout_action == "restart"), false)]) == 0
    error_message = "connections[*].acceleration works only with a transit_gateway, and not with direct_connect, startup_action = start or dpd_timeout_action = restart. Invalid keys: ${join(", ", [for key, item in var.connections : key if try(item.acceleration && (var.target.type != "transit_gateway" || item.direct_connect != null || item.tunnel_options.startup_action == "start" || item.tunnel_options.dpd_timeout_action == "restart"), false)])}."
  }

  validation {
    condition     = length([for key, item in var.connections : key if try(item.direct_connect != null && var.target.type != "transit_gateway", false)]) == 0
    error_message = "connections[*].direct_connect works only with a transit_gateway. Invalid keys: ${join(", ", [for key, item in var.connections : key if try(item.direct_connect != null && var.target.type != "transit_gateway", false)])}."
  }

  validation {
    condition     = length([for key, item in var.connections : key if try(item.direct_connect != null && !can(regex("^tgw-attach-[0-9a-f]{8,17}$", item.direct_connect.attachment_id)), false)]) == 0
    error_message = "connections[*].direct_connect.attachment_id must be the attachment of the Direct Connect gateway to the transit gateway, such as tgw-attach-0123456789abcdef0. Invalid keys: ${join(", ", [for key, item in var.connections : key if try(item.direct_connect != null && !can(regex("^tgw-attach-[0-9a-f]{8,17}$", item.direct_connect.attachment_id)), false)])}."
  }

  validation {
    condition     = length([for key, item in var.connections : key if try(item.tunnel_inside_cidr_blocks != null && !try(length(item.tunnel_inside_cidr_blocks) == 2 && alltrue([for cidr in item.tunnel_inside_cidr_blocks : cidrsubnet(cidr, 0, 0) == cidr && can(regex("^169\\.254\\.[0-9.]+/30$", cidr)) && !contains(["169.254.0.0/30", "169.254.1.0/30", "169.254.2.0/30", "169.254.3.0/30", "169.254.4.0/30", "169.254.5.0/30", "169.254.169.252/30"], cidr)]), false), false)]) == 0
    error_message = "connections[*].tunnel_inside_cidr_blocks must be two /30 ranges in 169.254.0.0/16, one for each tunnel, such as 169.254.10.0/30. AWS reserves the first /30 of 169.254.0.0 to 169.254.5.0, and 169.254.169.252/30. Invalid keys: ${join(", ", [for key, item in var.connections : key if try(item.tunnel_inside_cidr_blocks != null && !try(length(item.tunnel_inside_cidr_blocks) == 2 && alltrue([for cidr in item.tunnel_inside_cidr_blocks : cidrsubnet(cidr, 0, 0) == cidr && can(regex("^169\\.254\\.[0-9.]+/30$", cidr)) && !contains(["169.254.0.0/30", "169.254.1.0/30", "169.254.2.0/30", "169.254.3.0/30", "169.254.4.0/30", "169.254.5.0/30", "169.254.169.252/30"], cidr)]), false), false)])}."
  }

  validation {
    condition     = length([for key, item in var.connections : key if try(item.tunnel_inside_ipv6_cidr_blocks != null && !try(item.ip_version == "ipv6" && length(item.tunnel_inside_ipv6_cidr_blocks) == 2 && alltrue([for cidr in item.tunnel_inside_ipv6_cidr_blocks : cidrsubnet(cidr, 0, 0) == cidr && can(regex("^fd[0-9a-f:]+/126$", cidr))]), false), false)]) == 0
    error_message = "connections[*].tunnel_inside_ipv6_cidr_blocks must be two /126 ranges in fd00::/8, one for each tunnel, and need ip_version = ipv6. Invalid keys: ${join(", ", [for key, item in var.connections : key if try(item.tunnel_inside_ipv6_cidr_blocks != null && !try(item.ip_version == "ipv6" && length(item.tunnel_inside_ipv6_cidr_blocks) == 2 && alltrue([for cidr in item.tunnel_inside_ipv6_cidr_blocks : cidrsubnet(cidr, 0, 0) == cidr && can(regex("^fd[0-9a-f:]+/126$", cidr))]), false), false)])}."
  }

  validation {
    condition     = length(distinct(flatten([for item in values(var.connections) : try(tolist(item.tunnel_inside_cidr_blocks), []) if try(item.tunnel_inside_cidr_blocks != null, false)]))) == length(flatten([for item in values(var.connections) : try(tolist(item.tunnel_inside_cidr_blocks), []) if try(item.tunnel_inside_cidr_blocks != null, false)]))
    error_message = "connections[*].tunnel_inside_cidr_blocks must be different for every tunnel."
  }

  validation {
    condition     = length(distinct(flatten([for item in values(var.connections) : try(tolist(item.tunnel_inside_ipv6_cidr_blocks), []) if try(item.tunnel_inside_ipv6_cidr_blocks != null, false)]))) == length(flatten([for item in values(var.connections) : try(tolist(item.tunnel_inside_ipv6_cidr_blocks), []) if try(item.tunnel_inside_ipv6_cidr_blocks != null, false)]))
    error_message = "connections[*].tunnel_inside_ipv6_cidr_blocks must be different for every tunnel."
  }

  validation {
    condition     = var.target.type != "vpn_concentrator" || length(distinct([for item in values(var.connections) : item.ip_address if try(item.ip_address != null, false)])) == length([for item in values(var.connections) : item.ip_address if try(item.ip_address != null, false)])
    error_message = "connections[*].ip_address must be different for every device on a vpn_concentrator."
  }

  validation {
    condition     = length([for key, item in var.connections : key if !try(length(item.tunnel_options.ike_versions) > 0 && length(setsubtract(item.tunnel_options.ike_versions, ["ikev1", "ikev2"])) == 0, false)]) == 0
    error_message = "connections[*].tunnel_options.ike_versions must have ikev2 or ikev1. ikev1 is weak. Invalid keys: ${join(", ", [for key, item in var.connections : key if !try(length(item.tunnel_options.ike_versions) > 0 && length(setsubtract(item.tunnel_options.ike_versions, ["ikev1", "ikev2"])) == 0, false)])}."
  }

  validation {
    condition     = length([for key, item in var.connections : key if !try(length(item.tunnel_options.encryption_algorithms) > 0 && length(setsubtract(item.tunnel_options.encryption_algorithms, ["AES128", "AES256", "AES128-GCM-16", "AES256-GCM-16"])) == 0, false)]) == 0
    error_message = "connections[*].tunnel_options.encryption_algorithms must have at least one of AES256-GCM-16, AES128-GCM-16, AES256 and AES128. Invalid keys: ${join(", ", [for key, item in var.connections : key if !try(length(item.tunnel_options.encryption_algorithms) > 0 && length(setsubtract(item.tunnel_options.encryption_algorithms, ["AES128", "AES256", "AES128-GCM-16", "AES256-GCM-16"])) == 0, false)])}."
  }

  validation {
    condition     = length([for key, item in var.connections : key if !try(length(item.tunnel_options.integrity_algorithms) > 0 && length(setsubtract(item.tunnel_options.integrity_algorithms, ["SHA1", "SHA2-256", "SHA2-384", "SHA2-512"])) == 0, false)]) == 0
    error_message = "connections[*].tunnel_options.integrity_algorithms must have at least one of SHA2-256, SHA2-384, SHA2-512 and SHA1. SHA1 is weak. Invalid keys: ${join(", ", [for key, item in var.connections : key if !try(length(item.tunnel_options.integrity_algorithms) > 0 && length(setsubtract(item.tunnel_options.integrity_algorithms, ["SHA1", "SHA2-256", "SHA2-384", "SHA2-512"])) == 0, false)])}."
  }

  validation {
    condition     = length([for key, item in var.connections : key if !try(length(item.tunnel_options.dh_groups) > 0 && length(setsubtract(item.tunnel_options.dh_groups, [2, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24])) == 0, false)]) == 0
    error_message = "connections[*].tunnel_options.dh_groups must have at least one of 14 to 24 and 2. The groups 2, 22, 23 and 24 are weak. Invalid keys: ${join(", ", [for key, item in var.connections : key if !try(length(item.tunnel_options.dh_groups) > 0 && length(setsubtract(item.tunnel_options.dh_groups, [2, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24])) == 0, false)])}."
  }

  validation {
    condition     = length([for key, item in var.connections : key if !try(floor(item.tunnel_options.phase1_lifetime_seconds) == item.tunnel_options.phase1_lifetime_seconds && item.tunnel_options.phase1_lifetime_seconds >= 900 && item.tunnel_options.phase1_lifetime_seconds <= 28800, false)]) == 0
    error_message = "connections[*].tunnel_options.phase1_lifetime_seconds must be a whole number from 900 to 28800. Invalid keys: ${join(", ", [for key, item in var.connections : key if !try(floor(item.tunnel_options.phase1_lifetime_seconds) == item.tunnel_options.phase1_lifetime_seconds && item.tunnel_options.phase1_lifetime_seconds >= 900 && item.tunnel_options.phase1_lifetime_seconds <= 28800, false)])}."
  }

  validation {
    condition     = length([for key, item in var.connections : key if !try(floor(item.tunnel_options.phase2_lifetime_seconds) == item.tunnel_options.phase2_lifetime_seconds && item.tunnel_options.phase2_lifetime_seconds >= 900 && item.tunnel_options.phase2_lifetime_seconds <= 3600, false)]) == 0
    error_message = "connections[*].tunnel_options.phase2_lifetime_seconds must be a whole number from 900 to 3600. Invalid keys: ${join(", ", [for key, item in var.connections : key if !try(floor(item.tunnel_options.phase2_lifetime_seconds) == item.tunnel_options.phase2_lifetime_seconds && item.tunnel_options.phase2_lifetime_seconds >= 900 && item.tunnel_options.phase2_lifetime_seconds <= 3600, false)])}."
  }

  validation {
    condition     = length([for key, item in var.connections : key if try(item.tunnel_options.phase2_lifetime_seconds >= item.tunnel_options.phase1_lifetime_seconds, false)]) == 0
    error_message = "connections[*].tunnel_options.phase2_lifetime_seconds must be less than phase1_lifetime_seconds. Invalid keys: ${join(", ", [for key, item in var.connections : key if try(item.tunnel_options.phase2_lifetime_seconds >= item.tunnel_options.phase1_lifetime_seconds, false)])}."
  }

  validation {
    condition     = length([for key, item in var.connections : key if !try(floor(item.tunnel_options.rekey_margin_seconds) == item.tunnel_options.rekey_margin_seconds && item.tunnel_options.rekey_margin_seconds >= 60 && item.tunnel_options.rekey_margin_seconds <= item.tunnel_options.phase2_lifetime_seconds / 2, false)]) == 0
    error_message = "connections[*].tunnel_options.rekey_margin_seconds must be a whole number from 60 to half of phase2_lifetime_seconds. Invalid keys: ${join(", ", [for key, item in var.connections : key if !try(floor(item.tunnel_options.rekey_margin_seconds) == item.tunnel_options.rekey_margin_seconds && item.tunnel_options.rekey_margin_seconds >= 60 && item.tunnel_options.rekey_margin_seconds <= item.tunnel_options.phase2_lifetime_seconds / 2, false)])}."
  }

  validation {
    condition     = length([for key, item in var.connections : key if !try(floor(item.tunnel_options.replay_window_size) == item.tunnel_options.replay_window_size && item.tunnel_options.replay_window_size >= 64 && item.tunnel_options.replay_window_size <= 2048, false)]) == 0
    error_message = "connections[*].tunnel_options.replay_window_size must be a whole number from 64 to 2048. Invalid keys: ${join(", ", [for key, item in var.connections : key if !try(floor(item.tunnel_options.replay_window_size) == item.tunnel_options.replay_window_size && item.tunnel_options.replay_window_size >= 64 && item.tunnel_options.replay_window_size <= 2048, false)])}."
  }

  validation {
    condition     = length([for key, item in var.connections : key if !try(floor(item.tunnel_options.dpd_timeout_seconds) == item.tunnel_options.dpd_timeout_seconds && item.tunnel_options.dpd_timeout_seconds >= 30, false)]) == 0
    error_message = "connections[*].tunnel_options.dpd_timeout_seconds must be a whole number of 30 or more. Invalid keys: ${join(", ", [for key, item in var.connections : key if !try(floor(item.tunnel_options.dpd_timeout_seconds) == item.tunnel_options.dpd_timeout_seconds && item.tunnel_options.dpd_timeout_seconds >= 30, false)])}."
  }

  validation {
    condition     = length([for key, item in var.connections : key if !try(contains(["add", "start"], item.tunnel_options.startup_action), false)]) == 0
    error_message = "connections[*].tunnel_options.startup_action must be add (the device starts the tunnel) or start (AWS starts it). Invalid keys: ${join(", ", [for key, item in var.connections : key if !try(contains(["add", "start"], item.tunnel_options.startup_action), false)])}."
  }

  validation {
    condition     = length([for key, item in var.connections : key if !try(contains(["clear", "none", "restart"], item.tunnel_options.dpd_timeout_action), false)]) == 0
    error_message = "connections[*].tunnel_options.dpd_timeout_action must be clear, none or restart. Invalid keys: ${join(", ", [for key, item in var.connections : key if !try(contains(["clear", "none", "restart"], item.tunnel_options.dpd_timeout_action), false)])}."
  }

  validation {
    condition     = length([for key, item in var.connections : key if try(item.tunnel_options.startup_action == "start" && contains(item.tunnel_options.ike_versions, "ikev1"), false)]) == 0
    error_message = "connections[*].tunnel_options.startup_action = start works only with ikev2 alone. Invalid keys: ${join(", ", [for key, item in var.connections : key if try(item.tunnel_options.startup_action == "start" && contains(item.tunnel_options.ike_versions, "ikev1"), false)])}."
  }

  validation {
    condition     = length([for key, item in var.connections : key if !try(length(merge(var.tags, item.tags)) <= 46 && alltrue([for name, value in item.tags : !startswith(lower(name), "aws:") && try(length(value) >= 1 && length(value) <= 256, false)]), false)]) == 0
    error_message = "connections[*].tags and tags together allow at most 46 entries, keys must not start with aws:, and values must have 1 to 256 characters. Invalid keys: ${join(", ", [for key, item in var.connections : key if !try(length(merge(var.tags, item.tags)) <= 46 && alltrue([for name, value in item.tags : !startswith(lower(name), "aws:") && try(length(value) >= 1 && length(value) <= 256, false)]), false)])}."
  }
}

variable "routes" {
  description = "Routes in the VPC to the offices, only with the target type virtual_private_gateway. route_table_ids is a map with labels that you write. Without destination_cidr_blocks the tables learn the routes from the VPN by themselves. With it, they get exactly these fixed routes and learn nothing."
  type = object({
    route_table_ids         = optional(map(string), {})
    destination_cidr_blocks = optional(set(string), [])
  })
  default  = {}
  nullable = false

  validation {
    condition     = length(var.routes.route_table_ids) == 0 || var.target.type == "virtual_private_gateway"
    error_message = "routes works only with the target type virtual_private_gateway. For a transit gateway, use routes of network/transit-gateway/vpc-attachment."
  }

  validation {
    condition     = length(var.routes.destination_cidr_blocks) == 0 || length(var.routes.route_table_ids) > 0
    error_message = "routes.destination_cidr_blocks needs route_table_ids."
  }

  validation {
    condition     = length([for key, id in var.routes.route_table_ids : key if !can(regex("^[A-Za-z0-9][A-Za-z0-9_.-]{0,63}$", key))]) == 0
    error_message = "routes.route_table_ids labels must have only letters, digits and _ . -, at most 64. Invalid keys: ${join(", ", [for key, id in var.routes.route_table_ids : key if !can(regex("^[A-Za-z0-9][A-Za-z0-9_.-]{0,63}$", key))])}."
  }

  validation {
    condition     = length([for key, id in var.routes.route_table_ids : key if !can(regex("^rtb-[0-9a-f]{8,17}$", id))]) == 0
    error_message = "routes.route_table_ids must be IDs of route tables, such as rtb-0123456789abcdef0. Invalid keys: ${join(", ", [for key, id in var.routes.route_table_ids : key if !can(regex("^rtb-[0-9a-f]{8,17}$", id))])}."
  }

  validation {
    condition     = length([for cidr in var.routes.destination_cidr_blocks : coalesce(cidr, "null") if !try(can(cidrnetmask(cidr)) && cidrsubnet(cidr, 0, 0) == cidr, false)]) == 0
    error_message = "routes.destination_cidr_blocks must be IPv4 network addresses, such as 192.168.0.0/16. Invalid: ${join(", ", [for cidr in var.routes.destination_cidr_blocks : coalesce(cidr, "null") if !try(can(cidrnetmask(cidr)) && cidrsubnet(cidr, 0, 0) == cidr, false)])}."
  }
}

variable "tunnel_logs" {
  description = "Logs to CloudWatch Logs, off by default: set create = true. types chooses them: tunnel, and bgp for connections with BGP. Both by default. retention_in_days is 3. Turning them on or off later interrupts one tunnel after the other."
  type = object({
    create            = optional(bool, false)
    types             = optional(set(string), ["tunnel", "bgp"])
    retention_in_days = optional(number, 3)
  })
  default  = {}
  nullable = false

  validation {
    condition     = length(var.tunnel_logs.types) > 0 && length(setsubtract(var.tunnel_logs.types, ["tunnel", "bgp"])) == 0
    error_message = "tunnel_logs.types must have tunnel, bgp or both. Got: ${join(", ", var.tunnel_logs.types)}. To turn all logs off, set create = false."
  }

  validation {
    condition     = contains([0, 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, 3653], var.tunnel_logs.retention_in_days)
    error_message = "tunnel_logs.retention_in_days must be 0 (never expire), 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288 or 3653. Got ${var.tunnel_logs.retention_in_days}."
  }
}

variable "encryption" {
  description = "Encryption of the log groups of tunnel_logs: customer_key uses kms_key_arn, aws_key uses a key that AWS owns. The secret with the pre-shared keys is yours, with its own key."
  type        = string
  default     = "customer_key"
  nullable    = false

  validation {
    condition     = contains(["customer_key", "aws_key"], var.encryption)
    error_message = "encryption must be customer_key or aws_key. Got \"${var.encryption}\"."
  }
}

variable "kms_key_arn" {
  description = "ARN of your key for the log groups. Needed when tunnel_logs.create is true and encryption is customer_key. Its policy must allow CloudWatch Logs. Create it with security/kms."
  type        = string
  default     = null

  validation {
    condition     = var.kms_key_arn == null || can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/([0-9a-f-]{36}|mrk-[0-9a-f]{32})$", var.kms_key_arn))
    error_message = "kms_key_arn must be a KMS key ARN. Key IDs and aliases are not accepted. Got \"${coalesce(var.kms_key_arn, "null")}\"."
  }

  validation {
    condition     = var.kms_key_arn == null ? var.encryption == "aws_key" || !var.tunnel_logs.create : var.encryption == "customer_key"
    error_message = "kms_key_arn is needed when tunnel_logs.create is true and encryption is customer_key, and not allowed with aws_key. Got encryption \"${var.encryption}\" and kms_key_arn \"${coalesce(var.kms_key_arn, "null")}\"."
  }
}

variable "alarms" {
  description = "CloudWatch alarms, off by default. Keys are <connection>_tunnel_down and <connection>_both_tunnels_down, and with an entry in thresholds also <connection>_bytes_in, <connection>_bytes_out and, on a concentrator, <connection>_bandwidth. disabled skips single keys."
  type = object({
    create        = optional(bool, false)
    sns_topic_arn = optional(string, null)
    disabled      = optional(set(string), [])
    thresholds    = optional(map(number), {})
  })
  default  = {}
  nullable = false

  validation {
    condition     = length(setsubtract(setunion(keys(var.alarms.thresholds), var.alarms.disabled), keys(local.possible_alarms))) == 0
    error_message = "alarms.thresholds and alarms.disabled have unknown keys: ${join(", ", setsubtract(setunion(keys(var.alarms.thresholds), var.alarms.disabled), keys(local.possible_alarms)))}. Allowed: ${join(", ", keys(local.possible_alarms))}."
  }

  validation {
    condition     = alltrue([for threshold in values(var.alarms.thresholds) : try(threshold >= 0, false)])
    error_message = "alarms.thresholds must be 0 or more. Invalid keys: ${join(", ", [for key, threshold in var.alarms.thresholds : key if !try(threshold >= 0, false)])}."
  }

  validation {
    condition     = var.alarms.sns_topic_arn == null || can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}$", var.alarms.sns_topic_arn))
    error_message = "alarms.sns_topic_arn must be the ARN of a standard SNS topic. Got \"${coalesce(var.alarms.sns_topic_arn, "null")}\"."
  }
}

variable "alerts" {
  description = "Messages of AWS Health about the connections of this call, by label, to an SNS topic. None by default. events: tunnel_replaced, when AWS or a change replaced one end of a tunnel; update_available, when an update waits for you, which needs maintenance_control. enabled = false pauses it. The topic must allow events.amazonaws.com."
  type = map(object({
    sns_topic_arn = string
    events        = optional(set(string), ["tunnel_replaced", "update_available"])
    enabled       = optional(bool, true)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length([for key, item in var.alerts : key if !(can(regex("^[a-z][a-z0-9_-]*$", key)) && length("${var.application}-${var.environment}-${var.name}-vpn-${key}") <= 64)]) == 0
    error_message = "alerts keys must start with a lowercase letter and have only lowercase letters, digits, _ and -, and <application>-<environment>-<name>-vpn-<key> must be at most 64 characters. Invalid keys: ${join(", ", [for key, item in var.alerts : key if !(can(regex("^[a-z][a-z0-9_-]*$", key)) && length("${var.application}-${var.environment}-${var.name}-vpn-${key}") <= 64)])}."
  }

  validation {
    condition     = length([for key, item in var.alerts : key if !can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}$", item.sns_topic_arn))]) == 0
    error_message = "alerts[*].sns_topic_arn must be the ARN of a standard SNS topic. EventBridge cannot send to a FIFO topic. Invalid keys: ${join(", ", [for key, item in var.alerts : key if !can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}$", item.sns_topic_arn))])}."
  }

  validation {
    condition     = length([for key, item in var.alerts : key if !try(length(item.events) > 0 && length(setsubtract(item.events, ["tunnel_replaced", "update_available"])) == 0, false)]) == 0
    error_message = "alerts[*].events must have tunnel_replaced, update_available or both. Invalid keys: ${join(", ", [for key, item in var.alerts : key if !try(length(item.events) > 0 && length(setsubtract(item.events, ["tunnel_replaced", "update_available"])) == 0, false)])}."
  }

  validation {
    condition     = length(var.alerts) == 0 || (length(var.connections) >= 1 && length(var.connections) <= 45)
    error_message = "alerts needs 1 to 45 connections in this call, because the rule names each one and its pattern has a size limit. Got ${length(var.connections)}."
  }
}
