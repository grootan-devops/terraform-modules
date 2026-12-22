variable "application" {
  description = "Application label. First part of the rendered name <application>-<environment>-<name> and the Application tag. Letters, digits, _ and - only; must not start with sg- (the endpoint security group names start with it)."
  type        = string
  nullable    = false

  # V1
  validation {
    condition     = can(regex("^[0-9A-Za-z_-]+$", var.application)) && !startswith(lower(var.application), "sg-")
    error_message = "application must be non-empty, contain only letters, digits, _ and -, and not start with sg- (AWS rejects security group names that start with sg-). Got \"${var.application}\"."
  }
}

variable "environment" {
  description = "Environment label: dev, staging or prod. A label only; no default or setting depends on it."
  type        = string
  nullable    = false

  # V1
  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "environment must be one of dev, staging or prod. Got \"${var.environment}\"."
  }
}

variable "name" {
  description = "Component name. Last part of the rendered name <application>-<environment>-<name>, the base of every Resolver name. Letters, digits, _ and - only; not all digits. The rendered name plus its longest suffix (-outbound, -query-logs or -<rule key>) is at most 64 characters, the Resolver name limit."
  type        = string
  nullable    = false

  # V1
  validation {
    condition     = can(regex("^[0-9A-Za-z_-]+$", var.name)) && !can(regex("^[0-9]+$", var.name))
    error_message = "name must be non-empty, contain only letters, digits, _ and -, and not be all digits. Got \"${var.name}\"."
  }

  # V1: Resolver endpoint, rule, association and query log config names are at most 64 characters.
  validation {
    condition     = length("${var.application}-${var.environment}-${var.name}") + max(concat([11], [for key in keys(var.rules) : length(key) + 1], [for key in keys(var.shared_rules) : length(key) + 1])...) <= 64
    error_message = "The rendered name <application>-<environment>-<name> is ${length("${var.application}-${var.environment}-${var.name}")} characters and its longest suffix is ${max(concat([11], [for key in keys(var.rules) : length(key) + 1], [for key in keys(var.shared_rules) : length(key) + 1])...)} characters (-query-logs, or -<rule key>). Allowed: at most 64 characters together (the Route 53 Resolver name limit). Shorten application, name or the rule keys."
  }
}

variable "tags" {
  description = "Additional tags for every taggable resource. At most 46 entries; keys 1 to 128 characters and not starting with aws:; values at most 256 characters. Governance tags (Application, Environment, Name, ManagedBy) are merged last and win."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(var.tags) <= 46
    error_message = "tags has ${length(var.tags)} entries. Allowed: at most 46 (AWS allows 50 tags per resource and the module adds 4 governance tags)."
  }

  validation {
    condition     = alltrue([for key, value in var.tags : length(key) >= 1 && length(key) <= 128 && length(value) <= 256 && !startswith(lower(key), "aws:")])
    error_message = "tags keys must be 1 to 128 characters and must not start with aws:; values at most 256 characters. Invalid keys: ${join(", ", [for key, value in var.tags : key if !(length(key) >= 1 && length(key) <= 128 && length(value) <= 256 && !startswith(lower(key), "aws:"))])}."
  }
}

variable "kms_key_arn" {
  description = "ARN of the customer managed KMS key that encrypts the query log group this module creates (its only resource with encryption at rest; endpoints, rules and query log configs have no encryption setting). Required, even when logging is off or goes to a caller destination. CloudWatch Logs takes the key ARN only: key/<36-character key ID> or key/mrk-<32 hex> for a multi-Region key; no key ID, no alias. The key must be symmetric (SYMMETRIC_DEFAULT, ENCRYPT_DECRYPT), enabled, customer managed and in the caller's account; when the module creates the log group, also in the caller's Region and partition. Create the key with security/kms at the root of your stack and pass its arn."
  type        = string
  nullable    = false

  # V2
  validation {
    condition     = can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/([0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}|mrk-[0-9a-f]{32})$", var.kms_key_arn))
    error_message = "kms_key_arn must be a KMS key ARN (arn:<partition>:kms:<region>:<account>:key/<key-id>, where <key-id> is a 36-character key ID or mrk-<32 hex>). Key IDs, aliases and AWS managed keys are not accepted. Got \"${var.kms_key_arn}\"."
  }
}

variable "network" {
  description = "Where the endpoints live. vpc_id (required) hosts the endpoints and is always associated with the query log config. subnet_ids (default []) are the endpoint subnets when inbound.subnet_ids or outbound.subnet_ids is null: 2 to 10 subnets of vpc_id in at least two AZs. additional_security_group_ids are attached to every endpoint next to the module-owned group."
  type = object({
    vpc_id                        = string
    subnet_ids                    = optional(list(string), [])
    additional_security_group_ids = optional(list(string), [])
  })
  nullable = false

  # V3
  validation {
    condition     = can(regex("^vpc-[0-9a-f]{8,17}$", var.network.vpc_id))
    error_message = "network.vpc_id must match ^vpc-[0-9a-f]{8,17}$. Got \"${var.network.vpc_id}\"."
  }

  # V3
  validation {
    condition     = alltrue([for id in var.network.subnet_ids : can(regex("^subnet-[0-9a-f]{8,17}$", id))]) && length(distinct(var.network.subnet_ids)) == length(var.network.subnet_ids) && length(var.network.subnet_ids) <= 10
    error_message = "network.subnet_ids must be at most 10 distinct IDs matching ^subnet-[0-9a-f]{8,17}$ (an endpoint takes 2 to 10 IP addresses). Got ${jsonencode(var.network.subnet_ids)}."
  }

  # V16
  validation {
    condition     = alltrue([for id in var.network.additional_security_group_ids : can(regex("^sg-[0-9a-f]{8,17}$", id))]) && length(distinct(var.network.additional_security_group_ids)) == length(var.network.additional_security_group_ids)
    error_message = "network.additional_security_group_ids must be distinct IDs matching ^sg-[0-9a-f]{8,17}$. Got ${jsonencode(var.network.additional_security_group_ids)}."
  }
}

variable "inbound" {
  description = "Inbound endpoint (queries from your network or other VPCs into this VPC's Resolver). Off by default. subnet_ids null uses network.subnet_ids (2 to 10, at least two AZs). ip_type IPV4 (default), IPV6 or DUALSTACK. protocols default [\"Do53\"]; at most two of Do53, DoH, DoH-FIPS, never DoH with DoH-FIPS. allowed_cidr_blocks (required when create = true) are the only sources the module security group admits, on TCP and UDP 53 for Do53 and TCP 443 for DoH. ip_addresses (default [] = AWS assigns) fixes one { ip, ipv6 } per subnet, in subnet order. rni_enhanced_metrics turns on Resolver network interface enhanced metrics (extra cost)."
  type = object({
    create               = optional(bool, false)
    subnet_ids           = optional(list(string))
    ip_type              = optional(string, "IPV4")
    protocols            = optional(set(string), ["Do53"])
    allowed_cidr_blocks  = optional(set(string), [])
    ip_addresses         = optional(list(object({ ip = optional(string), ipv6 = optional(string) })), [])
    rni_enhanced_metrics = optional(bool, false)
  })
  default  = {}
  nullable = false

  # V4
  validation {
    condition     = var.inbound.create || var.outbound.create || length(var.shared_rules) > 0
    error_message = "Nothing to manage: inbound.create = ${var.inbound.create}, outbound.create = ${var.outbound.create}, shared_rules is empty. Allowed: an inbound endpoint, an outbound endpoint, shared_rules, or a combination (a spoke account that only consumes rules sets shared_rules)."
  }

  # V3
  validation {
    condition     = var.inbound.subnet_ids == null ? true : alltrue([for id in var.inbound.subnet_ids : can(regex("^subnet-[0-9a-f]{8,17}$", id))]) && length(distinct(var.inbound.subnet_ids)) == length(var.inbound.subnet_ids) && length(var.inbound.subnet_ids) <= 10
    error_message = "inbound.subnet_ids must be null or at most 10 distinct IDs matching ^subnet-[0-9a-f]{8,17}$. Got ${jsonencode(var.inbound.subnet_ids)}."
  }

  # V5
  validation {
    condition     = !var.inbound.create || length(var.inbound.subnet_ids != null ? var.inbound.subnet_ids : var.network.subnet_ids) >= 2
    error_message = "The inbound endpoint needs at least 2 subnets (one IP address each, in at least two AZs). Got ${jsonencode(var.inbound.subnet_ids != null ? var.inbound.subnet_ids : var.network.subnet_ids)} from ${var.inbound.subnet_ids != null ? "inbound.subnet_ids" : "network.subnet_ids"}."
  }

  # V6
  validation {
    condition     = contains(["IPV4", "IPV6", "DUALSTACK"], var.inbound.ip_type)
    error_message = "inbound.ip_type must be IPV4, IPV6 or DUALSTACK. Got \"${var.inbound.ip_type}\"."
  }

  # V6
  validation {
    condition     = !var.inbound.create || length(var.inbound.ip_addresses) == 0 || length(var.inbound.ip_addresses) == length(var.inbound.subnet_ids != null ? var.inbound.subnet_ids : var.network.subnet_ids)
    error_message = "inbound.ip_addresses has ${length(var.inbound.ip_addresses)} entries for ${length(var.inbound.subnet_ids != null ? var.inbound.subnet_ids : var.network.subnet_ids)} subnets. Allowed: [] (AWS assigns the addresses) or one entry per subnet, in subnet order."
  }

  # V6
  validation {
    condition = alltrue([
      for address in var.inbound.ip_addresses : (address.ip != null || address.ipv6 != null) &&
      (address.ip == null ? true : var.inbound.ip_type != "IPV6" && can(regex("^[0-9]{1,3}(\\.[0-9]{1,3}){3}$", address.ip)) && can(cidrhost("${address.ip}/32", 0))) &&
      (address.ipv6 == null ? true : var.inbound.ip_type != "IPV4" && can(regex(":", address.ipv6)) && can(cidrhost("${address.ipv6}/128", 0)))
    ])
    error_message = "inbound.ip_addresses entries must set ip (an IPv4 address; not with ip_type IPV6), ipv6 (an IPv6 address; not with ip_type IPV4) or both (DUALSTACK). ip_type is ${var.inbound.ip_type}; got ${jsonencode(var.inbound.ip_addresses)}."
  }

  # V7
  validation {
    condition     = length(var.inbound.protocols) >= 1 && length(var.inbound.protocols) <= 2 && length(setsubtract(var.inbound.protocols, ["Do53", "DoH", "DoH-FIPS"])) == 0 && !(contains(var.inbound.protocols, "DoH") && contains(var.inbound.protocols, "DoH-FIPS"))
    error_message = "inbound.protocols must hold one or two of Do53, DoH and DoH-FIPS, and not both DoH and DoH-FIPS. Got ${jsonencode(var.inbound.protocols)}."
  }

  # V8
  validation {
    condition = !var.inbound.create || length(var.inbound.allowed_cidr_blocks) > 0 && alltrue([
      for cidr in var.inbound.allowed_cidr_blocks : can(cidrhost(cidr, 0)) && (
        var.inbound.ip_type == "DUALSTACK" ? true : (var.inbound.ip_type == "IPV6") == can(regex(":", cidr))
      )
    ])
    error_message = "inbound.allowed_cidr_blocks must be a non-empty set of valid CIDR blocks when inbound.create = true, of the endpoint's family (ip_type ${var.inbound.ip_type}: ${var.inbound.ip_type == "DUALSTACK" ? "IPv4 or IPv6" : (var.inbound.ip_type == "IPV6" ? "IPv6" : "IPv4")}). The security group admits only these sources; there is no open default. Got ${jsonencode(var.inbound.allowed_cidr_blocks)}."
  }
}

variable "outbound" {
  description = "Outbound endpoint (queries from this VPC's Resolver to your network, through FORWARD rules). Off by default; required by FORWARD rules. subnet_ids null uses network.subnet_ids (2 to 10, at least two AZs). ip_type IPV4 (default), IPV6 or DUALSTACK. protocols default [\"Do53\"]; Do53, DoH or both. ip_addresses (default [] = AWS assigns) fixes one { ip, ipv6 } per subnet, in subnet order. rni_enhanced_metrics and target_name_server_metrics turn on enhanced metrics (extra cost)."
  type = object({
    create                     = optional(bool, false)
    subnet_ids                 = optional(list(string))
    ip_type                    = optional(string, "IPV4")
    protocols                  = optional(set(string), ["Do53"])
    ip_addresses               = optional(list(object({ ip = optional(string), ipv6 = optional(string) })), [])
    rni_enhanced_metrics       = optional(bool, false)
    target_name_server_metrics = optional(bool, false)
  })
  default  = {}
  nullable = false

  # V3
  validation {
    condition     = var.outbound.subnet_ids == null ? true : alltrue([for id in var.outbound.subnet_ids : can(regex("^subnet-[0-9a-f]{8,17}$", id))]) && length(distinct(var.outbound.subnet_ids)) == length(var.outbound.subnet_ids) && length(var.outbound.subnet_ids) <= 10
    error_message = "outbound.subnet_ids must be null or at most 10 distinct IDs matching ^subnet-[0-9a-f]{8,17}$. Got ${jsonencode(var.outbound.subnet_ids)}."
  }

  # V5
  validation {
    condition     = !var.outbound.create || length(var.outbound.subnet_ids != null ? var.outbound.subnet_ids : var.network.subnet_ids) >= 2
    error_message = "The outbound endpoint needs at least 2 subnets (one IP address each, in at least two AZs). Got ${jsonencode(var.outbound.subnet_ids != null ? var.outbound.subnet_ids : var.network.subnet_ids)} from ${var.outbound.subnet_ids != null ? "outbound.subnet_ids" : "network.subnet_ids"}."
  }

  # V6
  validation {
    condition     = contains(["IPV4", "IPV6", "DUALSTACK"], var.outbound.ip_type)
    error_message = "outbound.ip_type must be IPV4, IPV6 or DUALSTACK. Got \"${var.outbound.ip_type}\"."
  }

  # V6
  validation {
    condition     = !var.outbound.create || length(var.outbound.ip_addresses) == 0 || length(var.outbound.ip_addresses) == length(var.outbound.subnet_ids != null ? var.outbound.subnet_ids : var.network.subnet_ids)
    error_message = "outbound.ip_addresses has ${length(var.outbound.ip_addresses)} entries for ${length(var.outbound.subnet_ids != null ? var.outbound.subnet_ids : var.network.subnet_ids)} subnets. Allowed: [] (AWS assigns the addresses) or one entry per subnet, in subnet order."
  }

  # V6
  validation {
    condition = alltrue([
      for address in var.outbound.ip_addresses : (address.ip != null || address.ipv6 != null) &&
      (address.ip == null ? true : var.outbound.ip_type != "IPV6" && can(regex("^[0-9]{1,3}(\\.[0-9]{1,3}){3}$", address.ip)) && can(cidrhost("${address.ip}/32", 0))) &&
      (address.ipv6 == null ? true : var.outbound.ip_type != "IPV4" && can(regex(":", address.ipv6)) && can(cidrhost("${address.ipv6}/128", 0)))
    ])
    error_message = "outbound.ip_addresses entries must set ip (an IPv4 address; not with ip_type IPV6), ipv6 (an IPv6 address; not with ip_type IPV4) or both (DUALSTACK). ip_type is ${var.outbound.ip_type}; got ${jsonencode(var.outbound.ip_addresses)}."
  }

  # V7
  validation {
    condition     = length(var.outbound.protocols) >= 1 && length(setsubtract(var.outbound.protocols, ["Do53", "DoH"])) == 0
    error_message = "outbound.protocols must hold Do53, DoH or both (DoH-FIPS is inbound only). Got ${jsonencode(var.outbound.protocols)}."
  }
}

variable "rules" {
  description = "Resolver rules this module creates, keyed by a stable key (^[a-z0-9]([a-z0-9-]{0,18}[a-z0-9])?$; part of the rule name). type FORWARD (default; needs outbound.create = true and 1 to 6 target_ips) or SYSTEM (no targets; carves a subdomain out of a FORWARD rule). domain_name is 1 to 256 characters (\".\" forwards everything). Each target sets exactly one of ip or ipv6 (one family per rule), port (1 to 65535; null = 53, required for DoH) and protocol (Do53 default, or DoH when outbound.protocols has DoH). vpc_ids maps a stable key to each VPC the rule is associated with; {} creates the rule unassociated (for example to share it with security/ram)."
  type = map(object({
    domain_name = string
    type        = optional(string, "FORWARD")
    target_ips = optional(list(object({
      ip       = optional(string)
      ipv6     = optional(string)
      port     = optional(number)
      protocol = optional(string, "Do53")
    })), [])
    vpc_ids = optional(map(string), {})
  }))
  default  = {}
  nullable = false

  # V12
  validation {
    condition     = alltrue([for key, rule in var.rules : can(regex("^[a-z0-9]([a-z0-9-]{0,18}[a-z0-9])?$", key)) && length(rule.domain_name) >= 1 && length(rule.domain_name) <= 256])
    error_message = "rules keys must match ^[a-z0-9]([a-z0-9-]{0,18}[a-z0-9])?$ and domain_name must be 1 to 256 characters. Invalid: ${jsonencode([for key, rule in var.rules : key if !(can(regex("^[a-z0-9]([a-z0-9-]{0,18}[a-z0-9])?$", key)) && length(rule.domain_name) >= 1 && length(rule.domain_name) <= 256)])}."
  }

  # V9
  validation {
    condition     = alltrue([for rule in values(var.rules) : contains(["FORWARD", "SYSTEM"], rule.type)])
    error_message = "rules[*].type must be FORWARD or SYSTEM (RECURSIVE is reserved for the Resolver's own rule; DELEGATE has no provider argument). Invalid: ${jsonencode({ for key, rule in var.rules : key => rule.type if !contains(["FORWARD", "SYSTEM"], rule.type) })}."
  }

  # V10
  validation {
    condition     = var.outbound.create || alltrue([for rule in values(var.rules) : rule.type != "FORWARD"])
    error_message = "FORWARD rules ${jsonencode([for key, rule in var.rules : key if rule.type == "FORWARD"])} need the outbound endpoint. Set outbound.create = true."
  }

  # V11
  validation {
    condition     = alltrue([for rule in values(var.rules) : rule.type == "FORWARD" ? length(rule.target_ips) >= 1 && length(rule.target_ips) <= 6 : length(rule.target_ips) == 0])
    error_message = "FORWARD rules need 1 to 6 target_ips and SYSTEM rules none. Invalid: ${jsonencode({ for key, rule in var.rules : key => "${rule.type} with ${length(rule.target_ips)} targets" if !(rule.type == "FORWARD" ? length(rule.target_ips) >= 1 && length(rule.target_ips) <= 6 : length(rule.target_ips) == 0) })}."
  }

  # V11
  validation {
    condition = alltrue(flatten([
      for rule in values(var.rules) : [
        for target in rule.target_ips : (target.ip == null) != (target.ipv6 == null) &&
        (target.ip == null ? true : can(regex("^[0-9]{1,3}(\\.[0-9]{1,3}){3}$", target.ip)) && can(cidrhost("${target.ip}/32", 0))) &&
        (target.ipv6 == null ? true : can(regex(":", target.ipv6)) && can(cidrhost("${target.ipv6}/128", 0)))
      ]
    ]))
    error_message = "Each rules[*].target_ips entry must set exactly one of ip (an IPv4 address) or ipv6 (an IPv6 address). Invalid rules: ${jsonencode([
      for key, rule in var.rules : key if !alltrue([
        for target in rule.target_ips : (target.ip == null) != (target.ipv6 == null) &&
        (target.ip == null ? true : can(regex("^[0-9]{1,3}(\\.[0-9]{1,3}){3}$", target.ip)) && can(cidrhost("${target.ip}/32", 0))) &&
        (target.ipv6 == null ? true : can(regex(":", target.ipv6)) && can(cidrhost("${target.ipv6}/128", 0)))
      ])
    ])}."
  }

  # V11
  validation {
    condition     = alltrue([for rule in values(var.rules) : length(distinct([for target in rule.target_ips : target.ip == null])) <= 1])
    error_message = "Each rule forwards to one address family: all target_ips use ip, or all use ipv6. Mixed: ${jsonencode([for key, rule in var.rules : key if length(distinct([for target in rule.target_ips : target.ip == null])) > 1])}."
  }

  # V11
  validation {
    condition     = alltrue(flatten([for rule in values(var.rules) : [for target in rule.target_ips : target.port == null ? true : target.port >= 1 && target.port <= 65535 && floor(target.port) == target.port]]))
    error_message = "rules[*].target_ips[*].port must be null (53) or a whole number from 1 to 65535. Invalid rules: ${jsonencode([for key, rule in var.rules : key if !alltrue([for target in rule.target_ips : target.port == null ? true : target.port >= 1 && target.port <= 65535 && floor(target.port) == target.port])])}."
  }

  # V11
  validation {
    condition = alltrue(flatten([
      for rule in values(var.rules) : [
        for target in rule.target_ips : contains(["Do53", "DoH"], target.protocol) && (target.protocol == "DoH" ? target.port != null && contains(var.outbound.protocols, "DoH") : true)
      ]
    ]))
    error_message = "rules[*].target_ips[*].protocol must be Do53 or DoH; a DoH target needs an explicit port (usually 443) and \"DoH\" in outbound.protocols (now ${jsonencode(var.outbound.protocols)}). Invalid rules: ${jsonencode([
      for key, rule in var.rules : key if !alltrue([
        for target in rule.target_ips : contains(["Do53", "DoH"], target.protocol) && (target.protocol == "DoH" ? target.port != null && contains(var.outbound.protocols, "DoH") : true)
      ])
    ])}."
  }

  # V3
  validation {
    condition     = alltrue(flatten([for rule in values(var.rules) : [for key, id in rule.vpc_ids : can(regex("^[a-z0-9][a-z0-9_-]{0,62}$", key)) && can(regex("^vpc-[0-9a-f]{8,17}$", id))]]))
    error_message = "rules[*].vpc_ids keys must match ^[a-z0-9][a-z0-9_-]{0,62}$ and values ^vpc-[0-9a-f]{8,17}$. Invalid: ${jsonencode({ for key, rule in var.rules : key => rule.vpc_ids if !alltrue([for vpc_key, id in rule.vpc_ids : can(regex("^[a-z0-9][a-z0-9_-]{0,62}$", vpc_key)) && can(regex("^vpc-[0-9a-f]{8,17}$", id))]) })}."
  }
}

variable "shared_rules" {
  description = "Resolver rules another account shared with this one through AWS RAM, associated here (consumer side). Keyed by a stable key (same pattern as rules keys, not reused by rules). rule_id is rslvr-rr-<hex>; owner_account_id is the sharing account (12 digits, not this account), checked against the rule at plan; vpc_ids (at least one) maps a stable key to each VPC to associate."
  type = map(object({
    rule_id          = string
    owner_account_id = string
    vpc_ids          = optional(map(string), {})
  }))
  default  = {}
  nullable = false

  # V13
  validation {
    condition     = alltrue([for key, rule in var.shared_rules : can(regex("^[a-z0-9]([a-z0-9-]{0,18}[a-z0-9])?$", key)) && !contains(keys(var.rules), key)])
    error_message = "shared_rules keys must match ^[a-z0-9]([a-z0-9-]{0,18}[a-z0-9])?$ and must not repeat a rules key. Invalid: ${jsonencode([for key in keys(var.shared_rules) : key if !(can(regex("^[a-z0-9]([a-z0-9-]{0,18}[a-z0-9])?$", key)) && !contains(keys(var.rules), key))])}."
  }

  # V13
  validation {
    condition     = alltrue([for rule in values(var.shared_rules) : can(regex("^rslvr-rr-[0-9a-f]+$", rule.rule_id)) && can(regex("^[0-9]{12}$", rule.owner_account_id))])
    error_message = "shared_rules[*].rule_id must match ^rslvr-rr-[0-9a-f]+$ and owner_account_id must be a 12-digit account ID. Invalid: ${jsonencode({ for key, rule in var.shared_rules : key => { rule_id = rule.rule_id, owner_account_id = rule.owner_account_id } if !(can(regex("^rslvr-rr-[0-9a-f]+$", rule.rule_id)) && can(regex("^[0-9]{12}$", rule.owner_account_id))) })}."
  }

  # V13, V3
  validation {
    condition     = alltrue([for rule in values(var.shared_rules) : length(rule.vpc_ids) > 0 && alltrue([for key, id in rule.vpc_ids : can(regex("^[a-z0-9][a-z0-9_-]{0,62}$", key)) && can(regex("^vpc-[0-9a-f]{8,17}$", id))])])
    error_message = "shared_rules[*].vpc_ids must name at least one VPC; keys must match ^[a-z0-9][a-z0-9_-]{0,62}$ and values ^vpc-[0-9a-f]{8,17}$. Invalid: ${jsonencode({ for key, rule in var.shared_rules : key => rule.vpc_ids if !(length(rule.vpc_ids) > 0 && alltrue([for vpc_key, id in rule.vpc_ids : can(regex("^[a-z0-9][a-z0-9_-]{0,62}$", vpc_key)) && can(regex("^vpc-[0-9a-f]{8,17}$", id))])) })}."
  }
}

variable "logging" {
  description = "Resolver query logging, on by default for network.vpc_id plus vpc_ids (a stable key to each extra VPC; the key network is reserved). With neither destination_arn nor existing_config_id, the module creates the log group /aws/route53resolver/<application>-<environment>-<name>/query-logs (encrypted with kms_key_arn, retention_in_days default 90) and a query log config. destination_arn sends to a caller S3 bucket, log group or Firehose stream instead (log group and Firehose in this account and Region). existing_config_id (rqlc-<hex>) associates the VPCs with an existing or centrally shared config and creates none. The two are mutually exclusive."
  type = object({
    create             = optional(bool, true)
    destination_arn    = optional(string)
    existing_config_id = optional(string)
    retention_in_days  = optional(number, 90)
    vpc_ids            = optional(map(string), {})
  })
  default  = {}
  nullable = false

  # V14
  validation {
    condition     = !(var.logging.destination_arn != null && var.logging.existing_config_id != null) && (var.logging.create || var.logging.destination_arn == null && var.logging.existing_config_id == null)
    error_message = "logging.destination_arn and logging.existing_config_id are mutually exclusive and need logging.create = true. Got create = ${var.logging.create}, destination_arn = ${jsonencode(var.logging.destination_arn)}, existing_config_id = ${jsonencode(var.logging.existing_config_id)}."
  }

  # V14
  validation {
    condition = var.logging.destination_arn == null ? true : anytrue([
      can(regex("^arn:aws[a-z-]*:s3:::[a-z0-9][a-z0-9.-]{1,61}[a-z0-9](/.*)?$", var.logging.destination_arn)),
      can(regex("^arn:aws[a-z-]*:logs:[a-z0-9-]+:[0-9]{12}:log-group:[._/#A-Za-z0-9-]{1,512}(:\\*)?$", var.logging.destination_arn)),
      can(regex("^arn:aws[a-z-]*:firehose:[a-z0-9-]+:[0-9]{12}:deliverystream/[A-Za-z0-9_.-]{1,64}$", var.logging.destination_arn)),
    ])
    error_message = "logging.destination_arn must be an S3 bucket ARN (arn:<partition>:s3:::<bucket>[/<prefix>]), a CloudWatch Logs log group ARN (arn:<partition>:logs:<region>:<account>:log-group:<name>) or a Firehose delivery stream ARN (arn:<partition>:firehose:<region>:<account>:deliverystream/<name>). Got \"${coalesce(var.logging.destination_arn, "null")}\"."
  }

  # V14
  validation {
    condition     = var.logging.existing_config_id == null ? true : can(regex("^rqlc-[0-9a-f]+$", var.logging.existing_config_id))
    error_message = "logging.existing_config_id must match ^rqlc-[0-9a-f]+$. Got \"${coalesce(var.logging.existing_config_id, "null")}\"."
  }

  # V14
  validation {
    condition     = contains([0, 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, 3653], var.logging.retention_in_days)
    error_message = "logging.retention_in_days must be one of 0 (never expire), 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, 3653. Got ${var.logging.retention_in_days}."
  }

  # V3, V14
  validation {
    condition     = !contains(keys(var.logging.vpc_ids), "network") && alltrue([for key, id in var.logging.vpc_ids : can(regex("^[a-z0-9][a-z0-9_-]{0,62}$", key)) && can(regex("^vpc-[0-9a-f]{8,17}$", id)) && id != var.network.vpc_id]) && length(distinct(values(var.logging.vpc_ids))) == length(var.logging.vpc_ids)
    error_message = "logging.vpc_ids keys must match ^[a-z0-9][a-z0-9_-]{0,62}$ (network is reserved for network.vpc_id) and values must be distinct ^vpc-[0-9a-f]{8,17}$ IDs other than network.vpc_id (${var.network.vpc_id}), which is always logged. Got ${jsonencode(var.logging.vpc_ids)}."
  }
}

variable "alarms" {
  description = "CloudWatch alarms, off by default. Set create = true to create them. disabled skips single alarm keys. Keys per created endpoint (prefix inbound_ or outbound_): <direction>_unhealthy_eni_count, <direction>_healthy_eni_count, <direction>_capacity_status. thresholds overrides a default threshold by key."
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

  # V15
  validation {
    condition = length(setsubtract(setunion(keys(var.alarms.thresholds), var.alarms.disabled), flatten([
      for direction, on in { inbound = var.inbound.create, outbound = var.outbound.create } : on ? ["${direction}_unhealthy_eni_count", "${direction}_healthy_eni_count", "${direction}_capacity_status"] : []
    ]))) == 0
    error_message = "alarms.thresholds and alarms.disabled may only name alarm keys of the created endpoints: ${jsonencode(flatten([
      for direction, on in { inbound = var.inbound.create, outbound = var.outbound.create } : on ? ["${direction}_unhealthy_eni_count", "${direction}_healthy_eni_count", "${direction}_capacity_status"] : []
    ]))}. Got: ${jsonencode(setunion(keys(var.alarms.thresholds), var.alarms.disabled))}."
  }
}
