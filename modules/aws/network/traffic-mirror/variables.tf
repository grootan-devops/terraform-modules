variable "application" {
  description = "First part of the name <application>-<environment>-<name>, used in the Name tags and alarm names."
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
  description = "Last part of the name <application>-<environment>-<name>, used in the Name tags and alarm names."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_.-]+$", var.name))
    error_message = "name must be non-empty and contain only letters, digits and _ . -. Got \"${var.name}\"."
  }

  validation {
    condition     = length(var.application) + length(var.environment) + length(var.name) + 2 <= 180
    error_message = "The name <application>-<environment>-<name> must be at most 180 characters, which leaves room for the keys. Got ${length(var.application) + length(var.environment) + length(var.name) + 2}."
  }
}

variable "tags" {
  description = "Additional tags. At most 46. The governance tags Application, Environment, Name and ManagedBy always win."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(var.tags) <= 46
    error_message = "tags has ${length(var.tags)} entries. Allowed: at most 46 (AWS allows 50 per resource and the module adds 4)."
  }

  validation {
    condition     = alltrue([for key in keys(var.tags) : !startswith(lower(key), "aws:")])
    error_message = "tags keys must not start with aws:, which AWS reserves."
  }
}

variable "targets" {
  description = "Mirror targets by your key: where the copied packets go. Each has exactly one of network_interface_id, network_load_balancer_arn (with a UDP 4789 listener) or gateway_load_balancer_endpoint_id. description is optional. Every change replaces the target."
  type = map(object({
    network_interface_id              = optional(string)
    network_load_balancer_arn         = optional(string)
    gateway_load_balancer_endpoint_id = optional(string)
    description                       = optional(string)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in keys(var.targets) : can(regex("^[a-z][a-z0-9-]{0,62}$", key))])
    error_message = "targets keys must match ^[a-z][a-z0-9-]{0,62}$: a letter first, then lower case letters, digits and hyphens."
  }

  validation {
    condition = alltrue([
      for target in values(var.targets) : length([
        for value in [target.network_interface_id, target.network_load_balancer_arn, target.gateway_load_balancer_endpoint_id] : value if value != null
      ]) == 1
    ])
    error_message = "Each target needs exactly one of network_interface_id, network_load_balancer_arn or gateway_load_balancer_endpoint_id."
  }

  validation {
    condition = alltrue([
      for target in values(var.targets) :
      (target.network_interface_id == null ? true : can(regex("^eni-[0-9a-f]+$", target.network_interface_id))) &&
      (target.network_load_balancer_arn == null ? true : can(regex("^arn:aws[a-z-]*:elasticloadbalancing:[a-z0-9-]+:[0-9]{12}:loadbalancer/net/.+$", target.network_load_balancer_arn))) &&
      (target.gateway_load_balancer_endpoint_id == null ? true : can(regex("^vpce-[0-9a-f]+$", target.gateway_load_balancer_endpoint_id)))
    ])
    error_message = "targets need network_interface_id as eni-..., network_load_balancer_arn as the ARN of a Network Load Balancer, or gateway_load_balancer_endpoint_id as vpce-...."
  }
}

variable "filters" {
  description = "Mirror filters by your key: which packets are copied. A filter without rules and without network_services copies nothing. ingress_rules and egress_rules are maps by your key of rule_number, rule_action (accept or reject), source_cidr_block, destination_cidr_block, protocol (number), source_port_range and destination_port_range (from_port, to_port; only TCP 6 and UDP 17) and description. network_services can hold amazon-dns. At most 10 rules in a filter."
  type = map(object({
    description      = optional(string)
    network_services = optional(set(string), [])
    ingress_rules = optional(map(object({
      rule_number            = number
      rule_action            = string
      source_cidr_block      = string
      destination_cidr_block = string
      protocol               = optional(number)
      source_port_range = optional(object({
        from_port = number
        to_port   = optional(number)
      }))
      destination_port_range = optional(object({
        from_port = number
        to_port   = optional(number)
      }))
      description = optional(string)
    })), {})
    egress_rules = optional(map(object({
      rule_number            = number
      rule_action            = string
      source_cidr_block      = string
      destination_cidr_block = string
      protocol               = optional(number)
      source_port_range = optional(object({
        from_port = number
        to_port   = optional(number)
      }))
      destination_port_range = optional(object({
        from_port = number
        to_port   = optional(number)
      }))
      description = optional(string)
    })), {})
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in keys(var.filters) : can(regex("^[a-z][a-z0-9-]{0,62}$", key))])
    error_message = "filters keys must match ^[a-z][a-z0-9-]{0,62}$: a letter first, then lower case letters, digits and hyphens."
  }

  validation {
    condition     = alltrue(flatten([for filter in values(var.filters) : [for service in filter.network_services : service == "amazon-dns"]]))
    error_message = "filters network_services can hold only amazon-dns."
  }

  validation {
    condition     = alltrue([for filter in values(var.filters) : length(filter.ingress_rules) + length(filter.egress_rules) <= 10])
    error_message = "A filter can have at most 10 rules, ingress and egress together."
  }

  validation {
    condition = alltrue(flatten([
      for filter in values(var.filters) : [
        for rules in [filter.ingress_rules, filter.egress_rules] : length(distinct([for rule in values(rules) : rule.rule_number])) == length(rules)
      ]
    ]))
    error_message = "rule_number must be different for each rule of one direction of a filter."
  }

  validation {
    condition = alltrue(flatten([
      for filter in values(var.filters) : [
        for rule in concat(values(filter.ingress_rules), values(filter.egress_rules)) : try(rule.rule_number >= 1 && floor(rule.rule_number) == rule.rule_number, false) && contains(["accept", "reject"], rule.rule_action)
      ]
    ]))
    error_message = "Each rule needs a whole rule_number of 1 or more, and rule_action accept or reject."
  }

  validation {
    condition = alltrue(flatten([
      for filter in values(var.filters) : [
        for rule in concat(values(filter.ingress_rules), values(filter.egress_rules)) : rule.protocol == null ? true : rule.protocol >= 1 && rule.protocol <= 255 && floor(rule.protocol) == rule.protocol
      ]
    ]))
    error_message = "protocol is a number from 1 to 255, such as 6 for TCP and 17 for UDP. Leave it out for every protocol."
  }

  validation {
    condition = alltrue(flatten([
      for filter in values(var.filters) : [
        for rule in concat(values(filter.ingress_rules), values(filter.egress_rules)) : rule.source_port_range == null && rule.destination_port_range == null ? true : try(contains([6, 17], rule.protocol), false)
      ]
    ]))
    error_message = "source_port_range and destination_port_range need protocol 6 (TCP) or 17 (UDP)."
  }

  validation {
    condition = alltrue(flatten([
      for filter in values(var.filters) : [
        for rule in concat(values(filter.ingress_rules), values(filter.egress_rules)) : [
          for range in [rule.source_port_range, rule.destination_port_range] : range == null ? true : try(
            range.from_port >= 1 && range.from_port <= 65535 && floor(range.from_port) == range.from_port &&
            coalesce(range.to_port, range.from_port) >= range.from_port && coalesce(range.to_port, range.from_port) <= 65535 && floor(coalesce(range.to_port, range.from_port)) == coalesce(range.to_port, range.from_port),
            false
          )
        ]
      ]
    ]))
    error_message = "Port ranges need ports from 1 to 65535, and to_port not lower than from_port."
  }

  validation {
    condition = alltrue(flatten([
      for filter in values(var.filters) : [
        for rule in concat(values(filter.ingress_rules), values(filter.egress_rules)) : try(
          cidrsubnet(rule.source_cidr_block, 0, 0) == rule.source_cidr_block &&
          cidrsubnet(rule.destination_cidr_block, 0, 0) == rule.destination_cidr_block &&
          strcontains(rule.source_cidr_block, ":") == strcontains(rule.destination_cidr_block, ":"),
          false
        )
      ]
    ]))
    error_message = "source_cidr_block and destination_cidr_block must be network ranges such as 10.0.0.0/16 or ::/0, both IPv4 or both IPv6."
  }
}

variable "sessions" {
  description = "Mirror sessions by your key: copy the packets of one network interface. network_interface_id is the source (a change replaces the session). session_number (1 to 32766) orders the sessions of one interface, at most 3. Give target (a key of targets) or target_id, and filter (a key of filters) or filter_id. packet_length copies only the first bytes; virtual_network_id is the VXLAN ID. source_instance = { id } names the instance of the interface, for the alarms."
  type = map(object({
    network_interface_id = string
    session_number       = number
    target               = optional(string)
    target_id            = optional(string)
    filter               = optional(string)
    filter_id            = optional(string)
    packet_length        = optional(number)
    virtual_network_id   = optional(number)
    description          = optional(string)
    source_instance      = optional(object({ id = string }))
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in keys(var.sessions) : can(regex("^[a-z][a-z0-9-]{0,62}$", key))])
    error_message = "sessions keys must match ^[a-z][a-z0-9-]{0,62}$: a letter first, then lower case letters, digits and hyphens."
  }

  validation {
    condition     = alltrue([for session in values(var.sessions) : (session.target == null) != (session.target_id == null)])
    error_message = "Each session needs exactly one of target (a key of targets) or target_id."
  }

  validation {
    condition     = alltrue([for session in values(var.sessions) : (session.filter == null) != (session.filter_id == null)])
    error_message = "Each session needs exactly one of filter (a key of filters) or filter_id."
  }

  validation {
    condition = alltrue([
      for session in values(var.sessions) :
      (session.target == null ? true : contains(keys(var.targets), session.target)) &&
      (session.filter == null ? true : contains(keys(var.filters), session.filter))
    ])
    error_message = "sessions target and filter must be keys of targets and filters. For one from outside this call use target_id or filter_id."
  }

  validation {
    condition = alltrue([
      for session in values(var.sessions) :
      can(regex("^eni-[0-9a-f]+$", session.network_interface_id)) &&
      (session.target_id == null ? true : can(regex("^tmt-[0-9a-f]+$", session.target_id))) &&
      (session.filter_id == null ? true : can(regex("^tmf-[0-9a-f]+$", session.filter_id))) &&
      (session.source_instance == null ? true : can(regex("^i-[0-9a-f]+$", session.source_instance.id)))
    ])
    error_message = "sessions need network_interface_id as eni-..., target_id as tmt-..., filter_id as tmf-... and source_instance.id as i-...."
  }

  validation {
    condition     = alltrue([for session in values(var.sessions) : try(session.session_number >= 1 && session.session_number <= 32766 && floor(session.session_number) == session.session_number, false)])
    error_message = "session_number must be a whole number from 1 to 32766."
  }

  validation {
    condition = alltrue([
      for session in values(var.sessions) : length([for other in values(var.sessions) : 1 if other.network_interface_id == session.network_interface_id]) <= 3
    ])
    error_message = "One network interface can be the source of at most 3 sessions."
  }

  validation {
    condition     = length(distinct([for session in values(var.sessions) : "${session.network_interface_id}/${session.session_number}"])) == length(var.sessions)
    error_message = "session_number must be different for each session of one network interface."
  }

  validation {
    condition = alltrue([
      for session in values(var.sessions) : !contains([for target in values(var.targets) : target.network_interface_id if target.network_interface_id != null], session.network_interface_id)
    ])
    error_message = "A network interface that is a target cannot be the source of a session."
  }

  validation {
    condition     = alltrue([for session in values(var.sessions) : session.packet_length == null ? true : session.packet_length >= 35 && session.packet_length <= 8500 && floor(session.packet_length) == session.packet_length])
    error_message = "packet_length must be a whole number from 35 to 8500. Leave it out to copy whole packets."
  }

  validation {
    condition     = alltrue([for session in values(var.sessions) : session.virtual_network_id == null ? true : session.virtual_network_id >= 1 && session.virtual_network_id <= 16777215 && floor(session.virtual_network_id) == session.virtual_network_id])
    error_message = "virtual_network_id must be a whole number from 1 to 16777215."
  }
}

variable "alarms" {
  description = "CloudWatch alarms, off by default, for sessions with source_instance: mirrored traffic that was dropped because the other traffic of the instance came first. Keys are <session>_skipped_in and <session>_skipped_out, in bytes over 5 minutes."
  type = object({
    create        = optional(bool, false)
    sns_topic_arn = optional(string, null)
    disabled      = optional(set(string), [])
    thresholds    = optional(map(number), {})
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.alarms.sns_topic_arn == null ? true : can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}$", var.alarms.sns_topic_arn))
    error_message = "alarms.sns_topic_arn must be the ARN of a standard SNS topic. Got \"${coalesce(var.alarms.sns_topic_arn, "null")}\"."
  }

  validation {
    condition     = length(setsubtract(setunion(keys(var.alarms.thresholds), var.alarms.disabled), local.alarm_keys)) == 0
    error_message = "alarms.thresholds and alarms.disabled allow only these keys: ${join(", ", local.alarm_keys)}. Unknown: ${join(", ", setsubtract(setunion(keys(var.alarms.thresholds), var.alarms.disabled), local.alarm_keys))}."
  }

  validation {
    condition     = alltrue([for threshold in values(var.alarms.thresholds) : try(threshold >= 0, false)])
    error_message = "alarms.thresholds values must be 0 or more."
  }
}
