variable "application" {
  description = "Application name. First part of every rendered name and the Application tag. Letters, digits and hyphens; starts and ends with a letter or digit."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-zA-Z0-9][a-zA-Z0-9-]*[a-zA-Z0-9]$", var.application))
    error_message = "application \"${var.application}\" must match ^[a-zA-Z0-9][a-zA-Z0-9-]*[a-zA-Z0-9]$ (letters, digits and hyphens, no leading or trailing hyphen)."
  }

  validation {
    condition     = !startswith(lower("${var.application}-"), "internal-") && !startswith(lower("${var.application}-"), "sg-")
    error_message = "application \"${var.application}\" makes the rendered name start with \"internal-\" or \"sg-\". AWS rejects load balancer names that start with \"internal-\" and security group names that start with \"sg-\"."
  }
}

variable "environment" {
  description = "Environment label: dev, staging or prod. A label only; no default depends on it."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "environment \"${var.environment}\" is not allowed. Allowed values: dev, staging, prod."
  }
}

variable "name" {
  description = "Name of this load balancer within the application. Letters, digits and hyphens; starts and ends with a letter or digit."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-zA-Z0-9][a-zA-Z0-9-]*[a-zA-Z0-9]$", var.name))
    error_message = "name \"${var.name}\" must match ^[a-zA-Z0-9][a-zA-Z0-9-]*[a-zA-Z0-9]$ (letters, digits and hyphens, no leading or trailing hyphen)."
  }
}

variable "tags" {
  description = "Caller tags, merged under the mandatory tags (Application, Environment, Name, ManagedBy), which always win. At most 46 distinct keys counting the 4 mandatory tags; keys 1 to 128 characters and not starting with aws:; values at most 256 characters."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(setunion(keys(var.tags), ["Application", "Environment", "Name", "ManagedBy"])) <= 46
    error_message = "tags has ${length(setunion(keys(var.tags), ["Application", "Environment", "Name", "ManagedBy"]))} distinct keys with the 4 mandatory tags. Allowed: at most 46 (AWS allows 50 tags per resource; leave room for the stack's default_tags)."
  }

  validation {
    condition     = alltrue([for k in keys(var.tags) : !startswith(lower(k), "aws:")])
    error_message = "tags keys must not start with \"aws:\" (reserved by AWS). Given: ${join(", ", [for k in keys(var.tags) : k if startswith(lower(k), "aws:")])}."
  }

  validation {
    condition     = alltrue([for k, v in var.tags : length(k) >= 1 && length(k) <= 128 && length(v) <= 256])
    error_message = "tags keys must be 1 to 128 characters and values at most 256 characters (Elastic Load Balancing tag limits). Invalid keys: ${join(", ", [for k, v in var.tags : k if !(length(k) >= 1 && length(k) <= 128 && length(v) <= 256)])}."
  }
}

variable "network" {
  description = "Placement of the load balancer: VPC, subnets (subnet_ids or subnet_mappings, exactly one), scheme, IP address type, IPv6 source NAT prefix and secondary IPs per subnet."
  type = object({
    vpc_id     = string
    subnet_ids = optional(list(string))
    subnet_mappings = optional(map(object({
      subnet_id            = string
      allocation_id        = optional(string)
      private_ipv4_address = optional(string)
      ipv6_address         = optional(string)
    })))
    internet_facing          = optional(bool, false)
    ip_address_type          = optional(string, "ipv4")
    ipv6_source_nat_prefix   = optional(bool, false)
    secondary_ips_per_subnet = optional(number, 0)
  })
  nullable = false

  validation {
    condition     = can(regex("^vpc-[0-9a-f]{8,17}$", var.network.vpc_id))
    error_message = "network.vpc_id \"${var.network.vpc_id}\" must be a VPC ID (vpc- followed by 8 to 17 hex characters)."
  }

  validation {
    condition = (var.network.subnet_ids == null) != (var.network.subnet_mappings == null) && (
      length(var.network.subnet_ids == null ? [] : var.network.subnet_ids) + length(var.network.subnet_mappings == null ? {} : var.network.subnet_mappings) > 0
    )
    error_message = "network must set exactly one of subnet_ids or subnet_mappings, and it must not be empty. Given: subnet_ids ${var.network.subnet_ids == null ? "unset" : "set"}, subnet_mappings ${var.network.subnet_mappings == null ? "unset" : "set"}."
  }

  validation {
    condition = alltrue([
      for ids in [concat(
        var.network.subnet_ids == null ? [] : var.network.subnet_ids,
        [for m in values(var.network.subnet_mappings == null ? {} : var.network.subnet_mappings) : m.subnet_id],
      )] : length(distinct(ids)) == length(ids) && alltrue([for id in ids : can(regex("^subnet-[0-9a-f]{8,17}$", id))])
    ])
    error_message = "network subnet IDs must be unique subnet IDs (subnet- followed by 8 to 17 hex characters)."
  }

  validation {
    condition = alltrue([
      for m in values(var.network.subnet_mappings == null ? {} : var.network.subnet_mappings) :
      (m.allocation_id == null || can(regex("^eipalloc-[0-9a-f]{8,17}$", m.allocation_id))) &&
      (m.private_ipv4_address == null || (can(cidrhost("${m.private_ipv4_address}/32", 0)) && !strcontains(coalesce(m.private_ipv4_address, ":"), ":"))) &&
      (m.ipv6_address == null || (can(cidrhost("${m.ipv6_address}/128", 0)) && strcontains(coalesce(m.ipv6_address, "."), ":")))
    ])
    error_message = "network.subnet_mappings: allocation_id must be an Elastic IP allocation ID (eipalloc-...), private_ipv4_address an IPv4 address and ipv6_address an IPv6 address."
  }

  validation {
    condition     = var.network.internet_facing || alltrue([for m in values(var.network.subnet_mappings == null ? {} : var.network.subnet_mappings) : m.allocation_id == null])
    error_message = "network.subnet_mappings: allocation_id (Elastic IP) is allowed only when internet_facing = true. Keys with allocation_id: ${join(", ", [for k, m in(var.network.subnet_mappings == null ? {} : var.network.subnet_mappings) : k if m.allocation_id != null])}."
  }

  validation {
    condition     = !var.network.internet_facing || alltrue([for m in values(var.network.subnet_mappings == null ? {} : var.network.subnet_mappings) : m.private_ipv4_address == null])
    error_message = "network.subnet_mappings: private_ipv4_address is allowed only on an internal load balancer (internet_facing = false). Keys with private_ipv4_address: ${join(", ", [for k, m in(var.network.subnet_mappings == null ? {} : var.network.subnet_mappings) : k if m.private_ipv4_address != null])}."
  }

  validation {
    condition     = var.network.ip_address_type == "dualstack" || alltrue([for m in values(var.network.subnet_mappings == null ? {} : var.network.subnet_mappings) : m.ipv6_address == null])
    error_message = "network.subnet_mappings: ipv6_address is allowed only when ip_address_type = \"dualstack\". Given ip_address_type \"${var.network.ip_address_type}\"."
  }

  validation {
    condition     = contains(["ipv4", "dualstack"], var.network.ip_address_type)
    error_message = "network.ip_address_type \"${var.network.ip_address_type}\" is not allowed. Allowed values: ipv4, dualstack."
  }

  validation {
    condition     = !var.network.ipv6_source_nat_prefix || var.network.ip_address_type == "dualstack"
    error_message = "network.ipv6_source_nat_prefix = true needs ip_address_type = \"dualstack\". Given ip_address_type \"${var.network.ip_address_type}\"."
  }

  validation {
    condition     = var.network.secondary_ips_per_subnet >= 0 && var.network.secondary_ips_per_subnet <= 7 && floor(var.network.secondary_ips_per_subnet) == var.network.secondary_ips_per_subnet
    error_message = "network.secondary_ips_per_subnet ${var.network.secondary_ips_per_subnet} must be a whole number from 0 to 7."
  }
}

variable "security_group" {
  description = "Load balancer security groups. enabled = false creates an NLB with no security group (cannot be added later without replacement). create (null means true) makes a module-owned group with ingress and egress rule maps; additional_ids attaches existing groups."
  type = object({
    enabled        = optional(bool, true)
    create         = optional(bool)
    additional_ids = optional(list(string), [])
    ingress = optional(map(object({
      ip_protocol                  = string
      from_port                    = optional(number)
      to_port                      = optional(number)
      cidr_ipv4                    = optional(string)
      cidr_ipv6                    = optional(string)
      prefix_list_id               = optional(string)
      referenced_security_group_id = optional(string)
      description                  = optional(string)
    })), {})
    egress = optional(map(object({
      ip_protocol                  = string
      from_port                    = optional(number)
      to_port                      = optional(number)
      cidr_ipv4                    = optional(string)
      cidr_ipv6                    = optional(string)
      prefix_list_id               = optional(string)
      referenced_security_group_id = optional(string)
      description                  = optional(string)
    })), {})
    enforce_inbound_rules_on_private_link_traffic = optional(bool)
  })
  default  = {}
  nullable = false

  validation {
    condition     = !var.security_group.enabled || coalesce(var.security_group.create, true) || length(var.security_group.additional_ids) > 0
    error_message = "security_group.enabled = true with create = false needs at least one additional_ids entry. Otherwise the load balancer has no security group."
  }

  validation {
    condition = var.security_group.enabled || (
      var.security_group.create == null &&
      length(var.security_group.additional_ids) == 0 &&
      length(var.security_group.ingress) == 0 &&
      length(var.security_group.egress) == 0 &&
      var.security_group.enforce_inbound_rules_on_private_link_traffic == null
    )
    error_message = "security_group.enabled = false forbids create, additional_ids, ingress, egress and enforce_inbound_rules_on_private_link_traffic. Remove them or set enabled = true."
  }

  validation {
    condition = alltrue([for id in var.security_group.additional_ids : can(regex("^sg-[0-9a-f]{8,17}$", id))]) && (
      length(distinct(var.security_group.additional_ids)) == length(var.security_group.additional_ids)
    )
    error_message = "security_group.additional_ids must be unique security group IDs (sg- followed by 8 to 17 hex characters). Given: ${join(", ", var.security_group.additional_ids)}."
  }

  validation {
    condition     = coalesce(var.security_group.create, true) || (length(var.security_group.ingress) == 0 && length(var.security_group.egress) == 0)
    error_message = "security_group.ingress and egress apply to the module-created group and need create = true (or unset). Manage rules of existing groups where they are owned."
  }

  validation {
    condition = alltrue([
      for r in concat(values(var.security_group.ingress), values(var.security_group.egress)) :
      length([for s in [r.cidr_ipv4, r.cidr_ipv6, r.prefix_list_id, r.referenced_security_group_id] : s if s != null]) == 1
    ])
    error_message = "security_group rules need exactly one of cidr_ipv4, cidr_ipv6, prefix_list_id or referenced_security_group_id. Rules that break this: ${join(", ", concat(
      [for k, r in var.security_group.ingress : "ingress.${k}" if length([for s in [r.cidr_ipv4, r.cidr_ipv6, r.prefix_list_id, r.referenced_security_group_id] : s if s != null]) != 1],
      [for k, r in var.security_group.egress : "egress.${k}" if length([for s in [r.cidr_ipv4, r.cidr_ipv6, r.prefix_list_id, r.referenced_security_group_id] : s if s != null]) != 1],
    ))}."
  }

  validation {
    condition = alltrue([
      for r in concat(values(var.security_group.ingress), values(var.security_group.egress)) :
      (r.cidr_ipv4 == null || (can(cidrnetmask(r.cidr_ipv4)))) &&
      (r.cidr_ipv6 == null || (can(cidrhost(r.cidr_ipv6, 0)) && strcontains(coalesce(r.cidr_ipv6, "."), ":"))) &&
      (r.prefix_list_id == null || can(regex("^pl-[0-9a-f]{8,17}$", r.prefix_list_id))) &&
      (r.referenced_security_group_id == null || can(regex("^sg-[0-9a-f]{8,17}$", r.referenced_security_group_id)))
    ])
    error_message = "security_group rules: cidr_ipv4 must be an IPv4 CIDR, cidr_ipv6 an IPv6 CIDR, prefix_list_id a prefix list ID (pl-...) and referenced_security_group_id a security group ID (sg-...)."
  }

  validation {
    condition = alltrue([
      for r in concat(values(var.security_group.ingress), values(var.security_group.egress)) :
      can(regex("^(tcp|udp|icmp|icmpv6|-1|[0-9]{1,3})$", r.ip_protocol)) && (
        contains(["tcp", "udp", "6", "17"], r.ip_protocol)
        ? (r.from_port != null && r.to_port != null && try(r.from_port >= 0 && r.to_port <= 65535 && r.from_port <= r.to_port, false))
        : (r.ip_protocol != "-1" || (r.from_port == null && r.to_port == null))
      )
    ])
    error_message = "security_group rules: ip_protocol must be tcp, udp, icmp, icmpv6, -1 or a protocol number. tcp and udp need from_port and to_port (0 to 65535, from_port <= to_port); -1 (all traffic) must not set ports."
  }

  validation {
    condition = var.network.internet_facing || alltrue([
      for r in values(var.security_group.ingress) : r.cidr_ipv4 != "0.0.0.0/0" && r.cidr_ipv6 != "::/0"
    ])
    error_message = "security_group.ingress from 0.0.0.0/0 or ::/0 needs network.internet_facing = true. Rules: ${join(", ", [for k, r in var.security_group.ingress : k if r.cidr_ipv4 == "0.0.0.0/0" || r.cidr_ipv6 == "::/0"])}."
  }

  validation {
    condition     = !(var.security_group.enabled && coalesce(var.security_group.create, true)) || length("${var.application}-${var.environment}-${var.name}") <= 255
    error_message = "The rendered security group name \"${var.application}-${var.environment}-${var.name}\" is longer than 255 characters (EC2 CreateSecurityGroup limit)."
  }
}

variable "ha" {
  description = "High availability: multi_az (at least two Availability Zones), cross-zone load balancing, zonal shift and the DNS client routing policy."
  type = object({
    multi_az                  = optional(bool, true)
    cross_zone_enabled        = optional(bool, false)
    zonal_shift_enabled       = optional(bool, false)
    dns_client_routing_policy = optional(string, "any_availability_zone")
  })
  default  = {}
  nullable = false

  validation {
    condition     = contains(["any_availability_zone", "availability_zone_affinity", "partial_availability_zone_affinity"], var.ha.dns_client_routing_policy)
    error_message = "ha.dns_client_routing_policy \"${var.ha.dns_client_routing_policy}\" is not allowed. Allowed values: any_availability_zone, availability_zone_affinity, partial_availability_zone_affinity."
  }

  validation {
    condition     = !var.ha.multi_az || length(local.subnet_ids_by_key) >= 2
    error_message = "ha.multi_az = true needs subnets in at least 2 Availability Zones. Given ${length(local.subnet_ids_by_key)} subnet(s). Add a subnet or set ha.multi_az = false."
  }
}

variable "load_balancer" {
  description = "Load balancer settings. deletion_protection defaults to true; set it to false before a destroy."
  type = object({
    deletion_protection = optional(bool, true)
  })
  default  = {}
  nullable = false
}

variable "access_logs" {
  description = "Access logs to a caller-owned S3 bucket (SSE-S3 or customer managed KMS key). On by default. NLB writes logs only for TLS listeners, so enabled = true needs a TLS listener."
  type = object({
    enabled = optional(bool, true)
    bucket  = optional(string)
    prefix  = optional(string)
  })
  default  = {}
  nullable = false

  validation {
    condition     = !var.access_logs.enabled || var.access_logs.bucket != null
    error_message = "access_logs.enabled = true needs access_logs.bucket. Pass the caller-owned bucket name, or set enabled = false (only for load balancers without TLS listeners)."
  }

  validation {
    condition = var.access_logs.bucket == null || (
      can(regex("^[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]$", var.access_logs.bucket)) &&
      !strcontains(coalesce(var.access_logs.bucket, "-"), "..") &&
      !can(regex("^[0-9]+\\.[0-9]+\\.[0-9]+\\.[0-9]+$", var.access_logs.bucket))
    )
    error_message = "access_logs.bucket \"${coalesce(var.access_logs.bucket, "null")}\" must be an S3 bucket name: 3 to 63 lowercase letters, digits, periods and hyphens, starting and ending with a letter or digit, no \"..\", not an IP address."
  }

  validation {
    condition     = var.access_logs.prefix == null || !strcontains(coalesce(var.access_logs.prefix, "-"), "AWSLogs")
    error_message = "access_logs.prefix \"${coalesce(var.access_logs.prefix, "null")}\" must not contain \"AWSLogs\" (AWS adds that part of the path)."
  }

  validation {
    condition     = !var.access_logs.enabled || anytrue([for l in values(var.listeners) : l.protocol == "TLS"])
    error_message = "access_logs.enabled = true needs at least one TLS listener: Network Load Balancers write access logs only for TLS listeners. Add a TLS listener or set access_logs.enabled = false."
  }
}

variable "listeners" {
  description = "Listeners keyed by stable key. Protocols TCP, TLS, UDP and TCP_UDP. Each forwards to 1 to 5 target_groups keys, with optional source-IP rules on a dualstack load balancer. tags: keys 1 to 128 characters and not starting with aws:, values at most 256 characters."
  type = map(object({
    port                        = number
    protocol                    = string
    ssl_policy                  = optional(string)
    certificate_arn             = optional(string)
    additional_certificate_arns = optional(map(string), {})
    alpn_policy                 = optional(string)
    tcp_idle_timeout_seconds    = optional(number)
    mutual_authentication = optional(object({
      trust_store_arn                  = optional(string)
      advertise_trust_store_ca_names   = optional(bool)
      ignore_client_certificate_expiry = optional(bool)
    }))
    default_action = object({
      target_groups = map(object({
        weight = optional(number, 1)
      }))
      stickiness = optional(object({
        duration = number
      }))
    })
    rules = optional(map(object({
      priority        = number
      ip_address_type = string
      target_groups = map(object({
        weight = optional(number, 1)
      }))
    })), {})
    tags = optional(map(string), {})
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for k in keys(var.listeners) : can(regex("^[a-z][a-z0-9_]{0,30}$", k))])
    error_message = "listeners keys must match ^[a-z][a-z0-9_]{0,30}$. Given: ${join(", ", [for k in keys(var.listeners) : k if !can(regex("^[a-z][a-z0-9_]{0,30}$", k))])}."
  }

  validation {
    condition     = length(var.listeners) <= 50
    error_message = "listeners has ${length(var.listeners)} entries. A Network Load Balancer has at most 50 listeners (non-adjustable quota)."
  }

  validation {
    condition     = alltrue([for l in values(var.listeners) : contains(["TCP", "TLS", "UDP", "TCP_UDP"], l.protocol)])
    error_message = "listeners protocol must be TCP, TLS, UDP or TCP_UDP. QUIC and TCP_QUIC are not supported by this module. Given: ${join(", ", [for k, l in var.listeners : "${k}=${l.protocol}" if !contains(["TCP", "TLS", "UDP", "TCP_UDP"], l.protocol)])}."
  }

  validation {
    condition     = alltrue([for l in values(var.listeners) : l.port >= 1 && l.port <= 65535 && floor(l.port) == l.port])
    error_message = "listeners port must be a whole number from 1 to 65535. Given: ${join(", ", [for k, l in var.listeners : "${k}=${l.port}" if !(l.port >= 1 && l.port <= 65535)])}."
  }

  validation {
    condition     = length(distinct([for l in values(var.listeners) : "${l.protocol}:${l.port}"])) == length(var.listeners)
    error_message = "listeners must not repeat a protocol and port pair. Given pairs: ${join(", ", [for k, l in var.listeners : "${k}=${l.protocol}:${l.port}"])}."
  }

  validation {
    condition     = alltrue([for l in values(var.listeners) : l.protocol != "TLS" || l.certificate_arn != null])
    error_message = "TLS listeners need certificate_arn (an ACM certificate ARN). Missing on: ${join(", ", [for k, l in var.listeners : k if l.protocol == "TLS" && l.certificate_arn == null])}."
  }

  validation {
    condition = alltrue(flatten([
      for l in values(var.listeners) : [
        for arn in concat(l.certificate_arn == null ? [] : [l.certificate_arn], values(l.additional_certificate_arns)) :
        can(regex("^arn:aws[a-z-]*:acm:[a-z0-9-]+:[0-9]{12}:certificate/[0-9a-f-]+$", arn))
      ]
    ]))
    error_message = "listeners certificate_arn and additional_certificate_arns must be ACM certificate ARNs (arn:<partition>:acm:<region>:<account>:certificate/<id>). IAM server certificates are not accepted. Listeners with a wrong ARN: ${join(", ", [for k, l in var.listeners : k if !alltrue([for arn in concat(l.certificate_arn == null ? [] : [l.certificate_arn], values(l.additional_certificate_arns)) : can(regex("^arn:aws[a-z-]*:acm:[a-z0-9-]+:[0-9]{12}:certificate/[0-9a-f-]+$", arn))])])}."
  }

  validation {
    condition     = alltrue([for l in values(var.listeners) : l.ssl_policy == null || contains(local.tls_policies, coalesce(l.ssl_policy, "-"))])
    error_message = "listeners ssl_policy must be one of the TLS 1.2 or TLS 1.3 minimum NLB policies: ${join(", ", local.tls_policies)}. Given: ${join(", ", [for k, l in var.listeners : "${k}=${l.ssl_policy}" if l.ssl_policy != null && !contains(local.tls_policies, coalesce(l.ssl_policy, "-"))])}."
  }

  validation {
    condition = alltrue([
      for l in values(var.listeners) : l.protocol == "TLS" || (
        l.certificate_arn == null && l.ssl_policy == null && l.alpn_policy == null && length(l.additional_certificate_arns) == 0
      )
    ])
    error_message = "certificate_arn, additional_certificate_arns, ssl_policy and alpn_policy are allowed only on TLS listeners. Set on: ${join(", ", [for k, l in var.listeners : "${k} (${l.protocol})" if l.protocol != "TLS" && (l.certificate_arn != null || l.ssl_policy != null || l.alpn_policy != null || length(l.additional_certificate_arns) > 0)])}."
  }

  validation {
    condition     = alltrue([for l in values(var.listeners) : l.alpn_policy == null || contains(["HTTP1Only", "HTTP2Only", "HTTP2Optional", "HTTP2Preferred", "None"], coalesce(l.alpn_policy, "-"))])
    error_message = "listeners alpn_policy must be HTTP1Only, HTTP2Only, HTTP2Optional, HTTP2Preferred or None. Given: ${join(", ", [for k, l in var.listeners : "${k}=${l.alpn_policy}" if l.alpn_policy != null && !contains(["HTTP1Only", "HTTP2Only", "HTTP2Optional", "HTTP2Preferred", "None"], coalesce(l.alpn_policy, "-"))])}."
  }

  validation {
    condition     = alltrue([for l in values(var.listeners) : l.tcp_idle_timeout_seconds == null || l.protocol == "TCP"])
    error_message = "tcp_idle_timeout_seconds is allowed only on TCP listeners (TLS is fixed at 350 seconds, UDP at 120 seconds). Set on: ${join(", ", [for k, l in var.listeners : "${k} (${l.protocol})" if l.tcp_idle_timeout_seconds != null && l.protocol != "TCP"])}."
  }

  validation {
    condition     = alltrue([for l in values(var.listeners) : l.tcp_idle_timeout_seconds == null || try(l.tcp_idle_timeout_seconds >= 60 && l.tcp_idle_timeout_seconds <= 6000, false)])
    error_message = "listeners tcp_idle_timeout_seconds must be from 60 to 6000. Given: ${join(", ", [for k, l in var.listeners : "${k}=${l.tcp_idle_timeout_seconds}" if l.tcp_idle_timeout_seconds != null && !try(l.tcp_idle_timeout_seconds >= 60 && l.tcp_idle_timeout_seconds <= 6000, false)])}."
  }

  validation {
    condition     = alltrue([for l in values(var.listeners) : l.mutual_authentication == null || l.protocol == "TLS"])
    error_message = "mutual_authentication is allowed only on TLS listeners. Set on: ${join(", ", [for k, l in var.listeners : "${k} (${l.protocol})" if l.mutual_authentication != null && l.protocol != "TLS"])}."
  }

  validation {
    condition = alltrue([
      for l in values(var.listeners) : l.mutual_authentication == null || can(regex(
        "^arn:aws[a-z-]*:elasticloadbalancing:[a-z0-9-]+:[0-9]{12}:truststore/[a-zA-Z0-9-]+/[0-9a-f]+$",
        l.mutual_authentication.trust_store_arn
      ))
    ])
    error_message = "mutual_authentication (verify mode) needs trust_store_arn, an ELB trust store ARN (arn:<partition>:elasticloadbalancing:<region>:<account>:truststore/<name>/<id>). advertise_trust_store_ca_names and ignore_client_certificate_expiry also need it. Listeners: ${join(", ", [for k, l in var.listeners : k if l.mutual_authentication != null && !can(regex("^arn:aws[a-z-]*:elasticloadbalancing:[a-z0-9-]+:[0-9]{12}:truststore/[a-zA-Z0-9-]+/[0-9a-f]+$", l.mutual_authentication.trust_store_arn))])}."
  }

  validation {
    condition     = length([for l in values(var.listeners) : l if l.mutual_authentication != null]) <= 2
    error_message = "At most 2 listeners per load balancer can use mutual_authentication in verify mode (non-adjustable quota). Given: ${join(", ", [for k, l in var.listeners : k if l.mutual_authentication != null])}."
  }

  validation {
    condition     = alltrue([for a in flatten([for lk, l in var.listeners : concat([merge(l.default_action, { key = lk, protocol = l.protocol })], [for rk, r in l.rules : merge(r, { key = "${lk}/${rk}", protocol = l.protocol })])]) : length(a.target_groups) >= 1 && length(a.target_groups) <= 5])
    error_message = "Each forward action (default_action or rule) needs 1 to 5 target_groups. Given: ${join(", ", [for a in flatten([for lk, l in var.listeners : concat([merge(l.default_action, { key = lk, protocol = l.protocol })], [for rk, r in l.rules : merge(r, { key = "${lk}/${rk}", protocol = l.protocol })])]) : "${a.key}=${length(a.target_groups)}" if !(length(a.target_groups) >= 1 && length(a.target_groups) <= 5)])}."
  }

  validation {
    condition     = alltrue(flatten([for a in flatten([for lk, l in var.listeners : concat([merge(l.default_action, { key = lk, protocol = l.protocol })], [for rk, r in l.rules : merge(r, { key = "${lk}/${rk}", protocol = l.protocol })])]) : [for tg in values(a.target_groups) : tg.weight >= 0 && tg.weight <= 999 && floor(tg.weight) == tg.weight]]))
    error_message = "Forward target group weights must be whole numbers from 0 to 999. Actions with a bad weight: ${join(", ", [for a in flatten([for lk, l in var.listeners : concat([merge(l.default_action, { key = lk, protocol = l.protocol })], [for rk, r in l.rules : merge(r, { key = "${lk}/${rk}", protocol = l.protocol })])]) : a.key if !alltrue([for tg in values(a.target_groups) : tg.weight >= 0 && tg.weight <= 999])])}."
  }

  validation {
    condition     = alltrue(flatten([for a in flatten([for lk, l in var.listeners : concat([merge(l.default_action, { key = lk, protocol = l.protocol })], [for rk, r in l.rules : merge(r, { key = "${lk}/${rk}", protocol = l.protocol })])]) : [for tk in keys(a.target_groups) : contains(keys(var.target_groups), tk)]]))
    error_message = "Forward actions must name keys of target_groups. Unknown: ${join(", ", flatten([for a in flatten([for lk, l in var.listeners : concat([merge(l.default_action, { key = lk, protocol = l.protocol })], [for rk, r in l.rules : merge(r, { key = "${lk}/${rk}", protocol = l.protocol })])]) : [for tk in keys(a.target_groups) : "${a.key} -> ${tk}" if !contains(keys(var.target_groups), tk)]]))}."
  }

  validation {
    condition = alltrue(flatten([
      for a in flatten([for lk, l in var.listeners : concat([merge(l.default_action, { key = lk, protocol = l.protocol })], [for rk, r in l.rules : merge(r, { key = "${lk}/${rk}", protocol = l.protocol })])]) : [
        for tk in keys(a.target_groups) : try(contains(local.listener_target_protocols[a.protocol][var.target_groups[tk].target_type], var.target_groups[tk].protocol), true)
      ]
    ]))
    error_message = "Listener and target group combinations must follow the AWS NLB table: TCP -> TCP or TCP_UDP (instance, ip) or TCP (alb); TLS -> TCP or TLS (instance, ip); UDP -> UDP or TCP_UDP (instance, ip); TCP_UDP -> TCP_UDP (instance, ip). Not allowed: ${join(", ", flatten([for a in flatten([for lk, l in var.listeners : concat([merge(l.default_action, { key = lk, protocol = l.protocol })], [for rk, r in l.rules : merge(r, { key = "${lk}/${rk}", protocol = l.protocol })])]) : [for tk in keys(a.target_groups) : "${a.key} (${a.protocol}) -> ${tk} (${try(var.target_groups[tk].protocol, "?")}, ${try(var.target_groups[tk].target_type, "?")})" if !try(contains(local.listener_target_protocols[a.protocol][var.target_groups[tk].target_type], var.target_groups[tk].protocol), true)]]))}."
  }

  validation {
    condition = alltrue([
      for a in flatten([for lk, l in var.listeners : concat([merge(l.default_action, { key = lk, protocol = l.protocol })], [for rk, r in l.rules : merge(r, { key = "${lk}/${rk}", protocol = l.protocol })])]) : a.protocol != "TLS" || length(distinct([for tk in keys(a.target_groups) : var.target_groups[tk].protocol if contains(keys(var.target_groups), tk)])) <= 1
    ])
    error_message = "All target groups of one TLS listener action must use the same protocol (all TCP or all TLS). Actions: ${join(", ", [for a in flatten([for lk, l in var.listeners : concat([merge(l.default_action, { key = lk, protocol = l.protocol })], [for rk, r in l.rules : merge(r, { key = "${lk}/${rk}", protocol = l.protocol })])]) : a.key if a.protocol == "TLS" && length(distinct([for tk in keys(a.target_groups) : var.target_groups[tk].protocol if contains(keys(var.target_groups), tk)])) > 1])}."
  }

  validation {
    condition = alltrue([
      for a in flatten([for lk, l in var.listeners : concat([merge(l.default_action, { key = lk, protocol = l.protocol })], [for rk, r in l.rules : merge(r, { key = "${lk}/${rk}", protocol = l.protocol })])]) : length(distinct([for tk in keys(a.target_groups) : var.target_groups[tk].ip_address_type if contains(keys(var.target_groups), tk)])) <= 1
    ])
    error_message = "All target groups of one forward action must share ip_address_type. Actions mixing ipv4 and ipv6: ${join(", ", [for a in flatten([for lk, l in var.listeners : concat([merge(l.default_action, { key = lk, protocol = l.protocol })], [for rk, r in l.rules : merge(r, { key = "${lk}/${rk}", protocol = l.protocol })])]) : a.key if length(distinct([for tk in keys(a.target_groups) : var.target_groups[tk].ip_address_type if contains(keys(var.target_groups), tk)])) > 1])}."
  }

  validation {
    condition     = alltrue([for l in values(var.listeners) : l.default_action.stickiness == null || try(l.default_action.stickiness.duration >= 1 && l.default_action.stickiness.duration <= 604800, false)])
    error_message = "default_action.stickiness.duration must be from 1 to 604800 seconds. Listeners: ${join(", ", [for k, l in var.listeners : k if l.default_action.stickiness != null && !try(l.default_action.stickiness.duration >= 1 && l.default_action.stickiness.duration <= 604800, false)])}."
  }

  validation {
    condition     = alltrue([for l in values(var.listeners) : l.protocol != "TLS" || l.default_action.stickiness == null])
    error_message = "Forward stickiness is not supported on TLS listeners. Remove default_action.stickiness from: ${join(", ", [for k, l in var.listeners : k if l.protocol == "TLS" && l.default_action.stickiness != null])}."
  }

  validation {
    condition = alltrue([
      for a in flatten([for lk, l in var.listeners : concat([merge(l.default_action, { key = lk, protocol = l.protocol })], [for rk, r in l.rules : merge(r, { key = "${lk}/${rk}", protocol = l.protocol })])]) : length(a.target_groups) < 2 || try(a.stickiness, null) != null || !anytrue([for tk in keys(a.target_groups) : try(var.target_groups[tk].stickiness.enabled, false)])
    ])
    error_message = "A forward action with several target groups, one of which has stickiness enabled, must enable stickiness on the action (default_action.stickiness; rules cannot set it). Actions: ${join(", ", [for a in flatten([for lk, l in var.listeners : concat([merge(l.default_action, { key = lk, protocol = l.protocol })], [for rk, r in l.rules : merge(r, { key = "${lk}/${rk}", protocol = l.protocol })])]) : a.key if length(a.target_groups) >= 2 && try(a.stickiness, null) == null && anytrue([for tk in keys(a.target_groups) : try(var.target_groups[tk].stickiness.enabled, false)])])}."
  }

  # Spec O6 and O18 in one rule. O6 rejects every UDP and TCP_UDP listener on dualstack, which
  # includes the O18 case (a UDP listener forwarding to an ipv4 target group), so a separate O18
  # rule could never fail on its own. When the sandbox lifts O6, restore the O18 check here:
  # a.protocol != "UDP" || var.target_groups[tk].ip_address_type != "ipv4" for each action.
  validation {
    condition     = var.network.ip_address_type != "dualstack" || alltrue([for l in values(var.listeners) : !contains(["UDP", "TCP_UDP"], l.protocol)])
    error_message = "UDP and TCP_UDP listeners on a dualstack load balancer are not supported by this module until the sandbox verifies them (the provider and the AWS pages disagree). AWS also never allows a UDP listener on dualstack to forward to an ipv4 target group (AWS NLB listeners page). Listeners: ${join(", ", [for k, l in var.listeners : k if contains(["UDP", "TCP_UDP"], l.protocol)])}."
  }

  validation {
    condition     = var.network.ip_address_type == "dualstack" || alltrue([for l in values(var.listeners) : length(l.rules) == 0])
    error_message = "Listener rules need network.ip_address_type = \"dualstack\" (given \"${var.network.ip_address_type}\"). Listeners with rules: ${join(", ", [for k, l in var.listeners : k if length(l.rules) > 0])}."
  }

  validation {
    condition     = alltrue(flatten([for l in values(var.listeners) : [for r in values(l.rules) : r.priority >= 1 && r.priority <= 50000 && floor(r.priority) == r.priority && contains(["ipv4", "ipv6"], r.ip_address_type)]]))
    error_message = "Listener rules need a whole-number priority from 1 to 50000 and ip_address_type ipv4 or ipv6. Rules: ${join(", ", flatten([for lk, l in var.listeners : [for rk, r in l.rules : "${lk}/${rk} (priority ${r.priority}, ${r.ip_address_type})" if !(r.priority >= 1 && r.priority <= 50000 && contains(["ipv4", "ipv6"], r.ip_address_type))]]))}."
  }

  validation {
    condition     = alltrue([for l in values(var.listeners) : length(distinct([for r in values(l.rules) : r.priority])) == length(l.rules)])
    error_message = "Listener rule priorities must be unique per listener. Listeners with duplicates: ${join(", ", [for k, l in var.listeners : k if length(distinct([for r in values(l.rules) : r.priority])) != length(l.rules)])}."
  }

  validation {
    condition     = sum(concat([0], [for l in values(var.listeners) : length(l.rules)])) <= 100
    error_message = "A Network Load Balancer has at most 100 listener rules (non-adjustable quota). Given ${sum(concat([0], [for l in values(var.listeners) : length(l.rules)]))}."
  }

  validation {
    condition     = alltrue([for l in values(var.listeners) : length(setunion(keys(var.tags), keys(l.tags), ["Application", "Environment", "Name", "ManagedBy"])) <= 46])
    error_message = "tags plus a listener's tags, with the 4 mandatory tags, must have at most 46 distinct keys. Listeners over the limit: ${join(", ", [for k, l in var.listeners : "${k} (${length(setunion(keys(var.tags), keys(l.tags), ["Application", "Environment", "Name", "ManagedBy"]))} keys)" if length(setunion(keys(var.tags), keys(l.tags), ["Application", "Environment", "Name", "ManagedBy"])) > 46])}."
  }

  validation {
    condition     = alltrue(flatten([for l in values(var.listeners) : [for k in keys(l.tags) : !startswith(lower(k), "aws:")]]))
    error_message = "listeners tags keys must not start with \"aws:\" (reserved by AWS). Given: ${join(", ", flatten([for lk, l in var.listeners : [for k in keys(l.tags) : "${lk}: ${k}" if startswith(lower(k), "aws:")]]))}."
  }

  validation {
    condition     = alltrue(flatten([for l in values(var.listeners) : [for k, v in l.tags : length(k) >= 1 && length(k) <= 128 && length(v) <= 256]]))
    error_message = "listeners tags keys must be 1 to 128 characters and values at most 256 characters (Elastic Load Balancing tag limits). Invalid: ${join(", ", flatten([for lk, l in var.listeners : [for k, v in l.tags : "${lk}: ${k}" if !(length(k) >= 1 && length(k) <= 128 && length(v) <= 256)]]))}."
  }
}

variable "target_groups" {
  description = "Target groups keyed by stable key. Target types instance, ip and alb; protocols TCP, TLS, UDP and TCP_UDP. Health checks default to the AWS API defaults (TCP, 30 s, 5 healthy, 2 unhealthy). targets are static attachments keyed by stable string."
  type = map(object({
    protocol               = string
    port                   = number
    target_type            = optional(string, "instance")
    ip_address_type        = optional(string, "ipv4")
    deregistration_delay   = optional(number)
    connection_termination = optional(bool)
    preserve_client_ip     = optional(bool)
    proxy_protocol_v2      = optional(bool)
    stickiness = optional(object({
      enabled = optional(bool, true)
    }))
    cross_zone = optional(string)
    health_check = optional(object({
      protocol            = optional(string, "TCP")
      port                = optional(string, "traffic-port")
      path                = optional(string)
      matcher             = optional(string)
      interval            = optional(number, 30)
      timeout             = optional(number)
      healthy_threshold   = optional(number, 5)
      unhealthy_threshold = optional(number, 2)
    }), {})
    target_health_state = optional(object({
      enable_unhealthy_connection_termination = bool
      unhealthy_draining_interval             = optional(number)
    }))
    target_group_health = optional(object({
      dns_failover = optional(object({
        minimum_healthy_targets_count      = optional(string)
        minimum_healthy_targets_percentage = optional(string)
      }), {})
      unhealthy_state_routing = optional(object({
        minimum_healthy_targets_count      = optional(number)
        minimum_healthy_targets_percentage = optional(string)
      }), {})
    }))
    targets = optional(map(object({
      target_id         = string
      port              = optional(number)
      availability_zone = optional(string)
    })), {})
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for k in keys(var.target_groups) : can(regex("^[a-z][a-z0-9_]{0,30}$", k))])
    error_message = "target_groups keys must match ^[a-z][a-z0-9_]{0,30}$. Given: ${join(", ", [for k in keys(var.target_groups) : k if !can(regex("^[a-z][a-z0-9_]{0,30}$", k))])}."
  }

  validation {
    condition     = alltrue([for tg in values(var.target_groups) : contains(["TCP", "TLS", "UDP", "TCP_UDP"], tg.protocol)])
    error_message = "target_groups protocol must be TCP, TLS, UDP or TCP_UDP. QUIC and TCP_QUIC are not supported by this module. Given: ${join(", ", [for k, tg in var.target_groups : "${k}=${tg.protocol}" if !contains(["TCP", "TLS", "UDP", "TCP_UDP"], tg.protocol)])}."
  }

  validation {
    condition     = alltrue([for tg in values(var.target_groups) : contains(["instance", "ip", "alb"], tg.target_type)])
    error_message = "target_groups target_type must be instance, ip or alb. Network Load Balancers do not support lambda targets. Given: ${join(", ", [for k, tg in var.target_groups : "${k}=${tg.target_type}" if !contains(["instance", "ip", "alb"], tg.target_type)])}."
  }

  validation {
    condition     = alltrue([for tg in values(var.target_groups) : tg.port >= 1 && tg.port <= 65535 && floor(tg.port) == tg.port])
    error_message = "target_groups port must be a whole number from 1 to 65535. Given: ${join(", ", [for k, tg in var.target_groups : "${k}=${tg.port}" if !(tg.port >= 1 && tg.port <= 65535)])}."
  }

  validation {
    condition     = alltrue([for tg in values(var.target_groups) : contains(["ipv4", "ipv6"], tg.ip_address_type)])
    error_message = "target_groups ip_address_type must be ipv4 or ipv6. Given: ${join(", ", [for k, tg in var.target_groups : "${k}=${tg.ip_address_type}" if !contains(["ipv4", "ipv6"], tg.ip_address_type)])}."
  }

  validation {
    condition     = alltrue([for tg in values(var.target_groups) : tg.ip_address_type != "ipv6" || (tg.target_type != "alb" && var.network.ip_address_type == "dualstack")])
    error_message = "target_groups with ip_address_type = ipv6 need a dualstack load balancer (network.ip_address_type, given \"${var.network.ip_address_type}\") and target_type instance or ip. Target groups: ${join(", ", [for k, tg in var.target_groups : k if tg.ip_address_type == "ipv6" && !(tg.target_type != "alb" && var.network.ip_address_type == "dualstack")])}."
  }

  validation {
    condition     = alltrue([for tg in values(var.target_groups) : tg.deregistration_delay == null || try(tg.deregistration_delay >= 0 && tg.deregistration_delay <= 3600, false)])
    error_message = "target_groups deregistration_delay must be from 0 to 3600 seconds. Given: ${join(", ", [for k, tg in var.target_groups : "${k}=${tg.deregistration_delay}" if tg.deregistration_delay != null && !try(tg.deregistration_delay >= 0 && tg.deregistration_delay <= 3600, false)])}."
  }

  validation {
    condition     = alltrue([for tg in values(var.target_groups) : tg.target_type != "alb" || tg.protocol == "TCP"])
    error_message = "target_groups with target_type = alb must use protocol TCP. Given: ${join(", ", [for k, tg in var.target_groups : "${k}=${tg.protocol}" if tg.target_type == "alb" && tg.protocol != "TCP"])}."
  }

  validation {
    condition     = alltrue([for tg in values(var.target_groups) : tg.target_type != "alb" || contains(["HTTP", "HTTPS"], tg.health_check.protocol)])
    error_message = "target_groups with target_type = alb need health_check.protocol HTTP or HTTPS (the default is TCP). Given: ${join(", ", [for k, tg in var.target_groups : "${k}=${tg.health_check.protocol}" if tg.target_type == "alb" && !contains(["HTTP", "HTTPS"], tg.health_check.protocol)])}."
  }

  validation {
    condition = alltrue([
      for tg in values(var.target_groups) : tg.target_type != "alb" || (
        tg.deregistration_delay == null && tg.connection_termination == null && tg.preserve_client_ip == null &&
        tg.proxy_protocol_v2 == null && tg.stickiness == null && tg.cross_zone == null &&
        tg.target_health_state == null && tg.target_group_health == null
      )
    ])
    error_message = "target_groups with target_type = alb must not set deregistration_delay, connection_termination, preserve_client_ip, proxy_protocol_v2, stickiness, cross_zone, target_health_state or target_group_health: AWS always uses the defaults for ALB targets. Target groups: ${join(", ", [for k, tg in var.target_groups : k if tg.target_type == "alb" && !(tg.deregistration_delay == null && tg.connection_termination == null && tg.preserve_client_ip == null && tg.proxy_protocol_v2 == null && tg.stickiness == null && tg.cross_zone == null && tg.target_health_state == null && tg.target_group_health == null)])}."
  }

  validation {
    condition     = alltrue([for tg in values(var.target_groups) : tg.target_type != "alb" || length(tg.targets) == 1])
    error_message = "target_groups with target_type = alb need exactly one target (the Application Load Balancer). Given: ${join(", ", [for k, tg in var.target_groups : "${k}=${length(tg.targets)}" if tg.target_type == "alb" && length(tg.targets) != 1])}."
  }

  validation {
    condition     = alltrue([for tg in values(var.target_groups) : contains(["TCP", "HTTP", "HTTPS"], tg.health_check.protocol)])
    error_message = "target_groups health_check.protocol must be TCP, HTTP or HTTPS. Given: ${join(", ", [for k, tg in var.target_groups : "${k}=${tg.health_check.protocol}" if !contains(["TCP", "HTTP", "HTTPS"], tg.health_check.protocol)])}."
  }

  validation {
    condition     = alltrue([for tg in values(var.target_groups) : contains(["HTTP", "HTTPS"], tg.health_check.protocol) || (tg.health_check.path == null && tg.health_check.matcher == null)])
    error_message = "target_groups health_check.path and matcher need health_check.protocol HTTP or HTTPS. Target groups: ${join(", ", [for k, tg in var.target_groups : k if !contains(["HTTP", "HTTPS"], tg.health_check.protocol) && (tg.health_check.path != null || tg.health_check.matcher != null)])}."
  }

  validation {
    condition = alltrue([
      for tg in values(var.target_groups) : tg.health_check.matcher == null || alltrue([
        for part in split(",", coalesce(tg.health_check.matcher, "200")) : can(regex("^[2-5][0-9]{2}(-[2-5][0-9]{2})?$", trimspace(part)))
      ])
    ])
    error_message = "target_groups health_check.matcher must list HTTP codes or ranges from 200 to 599, for example \"200\", \"200,202\" or \"200-399\". Given: ${join(", ", [for k, tg in var.target_groups : "${k}=${tg.health_check.matcher}" if tg.health_check.matcher != null])}."
  }

  validation {
    condition     = alltrue([for tg in values(var.target_groups) : tg.health_check.path == null || (startswith(coalesce(tg.health_check.path, "/"), "/") && length(coalesce(tg.health_check.path, "/")) <= 1024)])
    error_message = "target_groups health_check.path must start with \"/\" and be at most 1024 characters. Given: ${join(", ", [for k, tg in var.target_groups : "${k}=${tg.health_check.path}" if tg.health_check.path != null])}."
  }

  validation {
    condition = alltrue([
      for tg in values(var.target_groups) :
      tg.health_check.interval >= 5 && tg.health_check.interval <= 300 &&
      (tg.health_check.timeout == null || try(tg.health_check.timeout >= 2 && tg.health_check.timeout <= 120, false)) &&
      tg.health_check.healthy_threshold >= 2 && tg.health_check.healthy_threshold <= 10 &&
      tg.health_check.unhealthy_threshold >= 2 && tg.health_check.unhealthy_threshold <= 10
    ])
    error_message = "target_groups health_check ranges: interval 5 to 300, timeout 2 to 120, healthy_threshold and unhealthy_threshold 2 to 10. Target groups out of range: ${join(", ", [for k, tg in var.target_groups : k if !(tg.health_check.interval >= 5 && tg.health_check.interval <= 300 && (tg.health_check.timeout == null || try(tg.health_check.timeout >= 2 && tg.health_check.timeout <= 120, false)) && tg.health_check.healthy_threshold >= 2 && tg.health_check.healthy_threshold <= 10 && tg.health_check.unhealthy_threshold >= 2 && tg.health_check.unhealthy_threshold <= 10)])}."
  }

  validation {
    condition = alltrue([
      for tg in values(var.target_groups) : tg.health_check.port == "traffic-port" || (
        can(regex("^[0-9]{1,5}$", tg.health_check.port)) && try(tonumber(tg.health_check.port) >= 1 && tonumber(tg.health_check.port) <= 65535, false)
      )
    ])
    error_message = "target_groups health_check.port must be \"traffic-port\" or a port from 1 to 65535. Given: ${join(", ", [for k, tg in var.target_groups : "${k}=${tg.health_check.port}" if tg.health_check.port != "traffic-port"])}."
  }

  validation {
    condition     = alltrue([for tg in values(var.target_groups) : tg.preserve_client_ip != false || !contains(["UDP", "TCP_UDP"], tg.protocol)])
    error_message = "target_groups preserve_client_ip = false is not allowed for UDP or TCP_UDP target groups. Target groups: ${join(", ", [for k, tg in var.target_groups : k if tg.preserve_client_ip == false && contains(["UDP", "TCP_UDP"], tg.protocol)])}."
  }

  validation {
    condition     = alltrue([for tg in values(var.target_groups) : tg.target_health_state == null || contains(["TCP", "TLS"], tg.protocol)])
    error_message = "target_groups target_health_state is allowed only on TCP or TLS target groups. Target groups: ${join(", ", [for k, tg in var.target_groups : "${k} (${tg.protocol})" if tg.target_health_state != null && !contains(["TCP", "TLS"], tg.protocol)])}."
  }

  validation {
    condition = alltrue([
      for tg in values(var.target_groups) : try(tg.target_health_state.unhealthy_draining_interval, null) == null || (
        try(tg.target_health_state.enable_unhealthy_connection_termination, true) == false &&
        try(tg.target_health_state.unhealthy_draining_interval >= 0 && tg.target_health_state.unhealthy_draining_interval <= 360000, false)
      )
    ])
    error_message = "target_groups target_health_state.unhealthy_draining_interval (0 to 360000 seconds) is allowed only when enable_unhealthy_connection_termination = false. Target groups: ${join(", ", [for k, tg in var.target_groups : k if try(tg.target_health_state.unhealthy_draining_interval, null) != null])}."
  }

  validation {
    condition = alltrue([
      for k, tg in var.target_groups : tg.target_group_health == null || (
        can(regex("^(off|[1-9][0-9]*)$", coalesce(tg.target_group_health.dns_failover.minimum_healthy_targets_count, "1"))) &&
        coalesce(tg.target_group_health.unhealthy_state_routing.minimum_healthy_targets_count, 1) >= 1 && floor(coalesce(tg.target_group_health.unhealthy_state_routing.minimum_healthy_targets_count, 1)) == coalesce(tg.target_group_health.unhealthy_state_routing.minimum_healthy_targets_count, 1) &&
        alltrue([for p in [coalesce(tg.target_group_health.dns_failover.minimum_healthy_targets_percentage, "off"), coalesce(tg.target_group_health.unhealthy_state_routing.minimum_healthy_targets_percentage, "off")] : p == "off" || (can(regex("^[0-9]{1,3}$", p)) && try(tonumber(p) >= 1 && tonumber(p) <= 100, false))])
      )
    ])
    error_message = "target_groups target_group_health: dns_failover.minimum_healthy_targets_count is \"off\" or a whole number from 1; unhealthy_state_routing.minimum_healthy_targets_count is a whole number from 1; each minimum_healthy_targets_percentage is \"off\" or 1 to 100."
  }

  validation {
    condition = alltrue([
      for k, tg in var.target_groups : tg.target_group_health == null || (
        try(coalesce(tg.target_group_health.dns_failover.minimum_healthy_targets_count, "1") == "off" || tonumber(coalesce(tg.target_group_health.dns_failover.minimum_healthy_targets_count, "1")) >= coalesce(tg.target_group_health.unhealthy_state_routing.minimum_healthy_targets_count, 1), true) &&
        try(coalesce(tg.target_group_health.dns_failover.minimum_healthy_targets_percentage, "off") == "off" || coalesce(tg.target_group_health.unhealthy_state_routing.minimum_healthy_targets_percentage, "off") == "off" || tonumber(coalesce(tg.target_group_health.dns_failover.minimum_healthy_targets_percentage, "off")) >= tonumber(coalesce(tg.target_group_health.unhealthy_state_routing.minimum_healthy_targets_percentage, "off")), true)
      )
    ])
    error_message = "target_groups target_group_health: when DNS failover and routing failover use the same unit, the DNS failover threshold must be at least the routing threshold (unset fields use the AWS defaults: counts 1, percentages off). Target groups with target_group_health: ${join(", ", [for k, tg in var.target_groups : k if tg.target_group_health != null])}."
  }

  validation {
    condition     = alltrue([for tg in values(var.target_groups) : tg.cross_zone == null || contains(["use_load_balancer_configuration", "true", "false"], coalesce(tg.cross_zone, "-"))])
    error_message = "target_groups cross_zone must be use_load_balancer_configuration, true or false. Given: ${join(", ", [for k, tg in var.target_groups : "${k}=${tg.cross_zone}" if tg.cross_zone != null && !contains(["use_load_balancer_configuration", "true", "false"], coalesce(tg.cross_zone, "-"))])}."
  }

  validation {
    condition     = alltrue([for tg in values(var.target_groups) : tg.stickiness == null || tg.protocol != "TLS"])
    error_message = "target_groups stickiness is not allowed on TLS target groups until the sandbox verifies it (AWS does not support forward stickiness on TLS listeners). Target groups: ${join(", ", [for k, tg in var.target_groups : k if tg.stickiness != null && tg.protocol == "TLS"])}."
  }

  validation {
    condition = alltrue(flatten([
      for tg in values(var.target_groups) : [
        for t in values(tg.targets) : (
          tg.target_type == "instance" ? can(regex("^i-[0-9a-f]{8,17}$", t.target_id)) :
          tg.target_type == "alb" ? can(regex("^arn:aws[a-z-]*:elasticloadbalancing:[a-z0-9-]+:[0-9]{12}:loadbalancer/app/[a-zA-Z0-9-]+/[0-9a-f]+$", t.target_id)) :
          tg.target_type == "ip" ? (
            tg.ip_address_type == "ipv6"
            ? (can(cidrhost("${t.target_id}/128", 0)) && strcontains(t.target_id, ":"))
            : (can(cidrhost("${t.target_id}/32", 0)) && !strcontains(t.target_id, ":"))
          ) : true
        )
      ]
    ]))
    error_message = "target_groups targets target_id must match the target type: an instance ID (i-...) for instance, an IP address of the group's ip_address_type for ip, an Application Load Balancer ARN (loadbalancer/app/...) for alb. Targets: ${join(", ", flatten([for k, tg in var.target_groups : [for tk, t in tg.targets : "${k}/${tk}=${t.target_id}"]]))}."
  }

  validation {
    condition     = alltrue(flatten([for tg in values(var.target_groups) : [for t in values(tg.targets) : t.availability_zone == null || tg.target_type == "ip"]]))
    error_message = "target_groups targets availability_zone is allowed only for ip targets (\"all\" for IP addresses outside the VPC). Targets: ${join(", ", flatten([for k, tg in var.target_groups : [for tk, t in tg.targets : "${k}/${tk}" if t.availability_zone != null && tg.target_type != "ip"]]))}."
  }

  validation {
    condition     = alltrue(flatten([for tg in values(var.target_groups) : [for t in values(tg.targets) : t.port == null || try(t.port >= 1 && t.port <= 65535, false)]]))
    error_message = "target_groups targets port must be from 1 to 65535."
  }
}

variable "alarms" {
  description = "CloudWatch alarms, off by default. Set create = true to create them. disabled skips single alarm keys."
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
    error_message = "alarms.sns_topic_arn \"${coalesce(var.alarms.sns_topic_arn, "null")}\" must be an SNS topic ARN (arn:<partition>:sns:<region>:<account>:<topic>)."
  }

  validation {
    condition     = alltrue([for k in keys(var.alarms.thresholds) : contains(local.alarm_keys, k)])
    error_message = "alarms.thresholds has unknown keys: ${join(", ", [for k in keys(var.alarms.thresholds) : k if !contains(local.alarm_keys, k)])}. Allowed keys: ${join(", ", local.alarm_keys)}."
  }

  validation {
    condition     = alltrue([for k in var.alarms.disabled : contains(local.alarm_keys, k)])
    error_message = "alarms.disabled has unknown keys: ${join(", ", [for k in var.alarms.disabled : k if !contains(local.alarm_keys, k)])}. Allowed keys: ${join(", ", local.alarm_keys)}."
  }

  validation {
    condition     = alltrue([for v in values(var.alarms.thresholds) : v > 0])
    error_message = "alarms.thresholds values must be greater than 0. Given: ${join(", ", [for k, v in var.alarms.thresholds : "${k}=${v}" if v <= 0])}."
  }
}
