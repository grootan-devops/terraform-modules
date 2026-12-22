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
  description = "Name of this mirroring set within the application and environment. The rendered name is <application>-<environment>-<name>."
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

variable "targets" {
  description = "Mirror targets, keyed by a stable name. Each sets exactly one of: network_load_balancer_arn, network_interface_id, gateway_load_balancer_endpoint_id."
  type = map(object({
    description                       = optional(string)
    network_load_balancer_arn         = optional(string)
    network_interface_id              = optional(string)
    gateway_load_balancer_endpoint_id = optional(string)
  }))
  default = {}

  validation {
    condition     = alltrue([for t in values(var.targets) : length([for v in [t.network_load_balancer_arn, t.network_interface_id, t.gateway_load_balancer_endpoint_id] : v if v != null]) == 1])
    error_message = "Each target must set exactly one of network_load_balancer_arn, network_interface_id or gateway_load_balancer_endpoint_id."
  }

  validation {
    condition     = alltrue([for t in values(var.targets) : t.network_load_balancer_arn == null || can(regex("^arn:aws[a-z-]*:elasticloadbalancing:[a-z0-9-]+:[0-9]{12}:loadbalancer/net/", t.network_load_balancer_arn))])
    error_message = "targets.*.network_load_balancer_arn must be a Network Load Balancer ARN."
  }

  validation {
    condition     = alltrue([for t in values(var.targets) : t.network_interface_id == null || can(regex("^eni-[0-9a-f]{8,17}$", t.network_interface_id))])
    error_message = "targets.*.network_interface_id must be an ENI ID (eni-...)."
  }

  validation {
    condition     = alltrue([for t in values(var.targets) : t.gateway_load_balancer_endpoint_id == null || can(regex("^vpce-[0-9a-f]{8,17}$", t.gateway_load_balancer_endpoint_id))])
    error_message = "targets.*.gateway_load_balancer_endpoint_id must be a VPC endpoint ID (vpce-...)."
  }
}

variable "filters" {
  description = <<-EOT
    Traffic mirror filters, keyed by a stable name. The AWS default action is reject: a packet is mirrored only when an accept rule matches it. Every filter must define at least one rule. inbound_rules map to ingress and outbound_rules to egress. Rule numbers are unique per direction. network_services may hold amazon-dns.
  EOT
  type = map(object({
    description      = optional(string)
    network_services = optional(list(string), [])
    inbound_rules = optional(map(object({
      rule_number            = number
      rule_action            = string
      protocol               = optional(number)
      source_cidr_block      = string
      destination_cidr_block = string
      description            = optional(string)
      source_port_range      = optional(object({ from_port = number, to_port = number }))
      destination_port_range = optional(object({ from_port = number, to_port = number }))
    })), {})
    outbound_rules = optional(map(object({
      rule_number            = number
      rule_action            = string
      protocol               = optional(number)
      source_cidr_block      = string
      destination_cidr_block = string
      description            = optional(string)
      source_port_range      = optional(object({ from_port = number, to_port = number }))
      destination_port_range = optional(object({ from_port = number, to_port = number }))
    })), {})
  }))
  default = {}

  validation {
    condition     = alltrue([for f in values(var.filters) : length(f.inbound_rules) + length(f.outbound_rules) > 0])
    error_message = "Every filter must define at least one inbound or outbound rule. A filter with no rules mirrors nothing, and the module does not create an allow-all filter."
  }

  validation {
    condition     = alltrue([for f in values(var.filters) : length(distinct([for r in values(f.inbound_rules) : r.rule_number])) == length(f.inbound_rules) && length(distinct([for r in values(f.outbound_rules) : r.rule_number])) == length(f.outbound_rules)])
    error_message = "rule_number must be unique per direction within each filter."
  }

  validation {
    condition     = alltrue([for f in values(var.filters) : alltrue([for r in concat(values(f.inbound_rules), values(f.outbound_rules)) : contains(["accept", "reject"], r.rule_action) && r.rule_number >= 1 && r.rule_number <= 32766])])
    error_message = "Each rule needs rule_action accept or reject and a rule_number from 1 to 32766."
  }

  validation {
    condition     = alltrue([for f in values(var.filters) : alltrue([for r in concat(values(f.inbound_rules), values(f.outbound_rules)) : can(cidrnetmask(r.source_cidr_block)) && can(cidrnetmask(r.destination_cidr_block))])])
    error_message = "Rule source_cidr_block and destination_cidr_block must be IPv4 CIDRs."
  }

  validation {
    condition     = alltrue([for f in values(var.filters) : alltrue([for s in f.network_services : s == "amazon-dns"])])
    error_message = "filters.*.network_services may only hold \"amazon-dns\"."
  }
}

variable "sessions" {
  description = "Mirror sessions, keyed by a stable name. network_interface_id is the source ENI. target and filter are keys of targets and filters. session_number is unique per source ENI."
  type = map(object({
    description          = optional(string)
    network_interface_id = string
    target               = string
    filter               = string
    session_number       = number
    packet_length        = optional(number)
    virtual_network_id   = optional(number)
  }))
  default = {}

  validation {
    condition     = alltrue([for s in values(var.sessions) : can(regex("^eni-[0-9a-f]{8,17}$", s.network_interface_id))])
    error_message = "sessions.*.network_interface_id must be an ENI ID (eni-...)."
  }

  validation {
    condition     = alltrue([for s in values(var.sessions) : s.session_number >= 1 && s.session_number <= 32766])
    error_message = "sessions.*.session_number must be from 1 to 32766."
  }

  validation {
    condition     = length(distinct([for s in values(var.sessions) : "${s.network_interface_id}/${s.session_number}"])) == length(var.sessions)
    error_message = "session_number must be unique per source network_interface_id."
  }
}
