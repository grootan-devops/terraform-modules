variable "application" {
  description = "Application the firewall belongs to. Used in every rendered name and in the Application tag. 1 to 32 lowercase letters, digits or hyphens; starts and ends with a letter or digit."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9]([a-z0-9-]{0,30}[a-z0-9])?$", var.application))
    error_message = "application must be 1 to 32 lowercase letters, digits or hyphens and start and end with a letter or digit. Got \"${var.application}\"."
  }
}

variable "environment" {
  description = "Environment label: dev, staging or prod. A label only; no default or setting in this module depends on it."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "environment must be one of dev, staging or prod. Got \"${var.environment}\"."
  }
}

variable "name" {
  description = "Name of this firewall within the application. Rendered as <application>-<environment>-<name>. 1 to 32 lowercase letters, digits or hyphens; starts and ends with a letter or digit."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9]([a-z0-9-]{0,30}[a-z0-9])?$", var.name))
    error_message = "name must be 1 to 32 lowercase letters, digits or hyphens and start and end with a letter or digit. Got \"${var.name}\"."
  }
}

variable "kms_key_arn" {
  description = "ARN (or key ID) of the customer managed symmetric KMS key that encrypts the firewall, the firewall policy, every rule group and every CloudWatch Logs log group this module creates. Required. Create the key with security/kms at the root of your stack and pass its arn. The module passes the key ARN it reads back to every resource."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-)?[0-9a-f-]+$", var.kms_key_arn)) || can(regex("^[0-9a-f-]{36}$|^mrk-[0-9a-f]{32}$", var.kms_key_arn))
    error_message = "kms_key_arn must be a KMS key ARN or key ID. Aliases and AWS managed keys are not accepted."
  }
}

variable "firewall" {
  description = "The VPC-attached firewall. vpc_id and subnet_mappings (one dedicated firewall subnet per Availability Zone, keyed by a stable label such as the AZ letter) are required. Protection flags default to on for deletion and subnet changes."
  type = object({
    vpc_id = string
    subnet_mappings = map(object({
      subnet_id       = string
      ip_address_type = optional(string, "IPV4")
    }))
    description                       = optional(string, null)
    delete_protection                 = optional(bool, true)
    subnet_change_protection          = optional(bool, true)
    firewall_policy_change_protection = optional(bool, false)
    enabled_analysis_types            = optional(set(string), [])
  })
  nullable = false

  validation {
    condition     = can(regex("^vpc-([0-9a-f]{8}|[0-9a-f]{17})$", var.firewall.vpc_id))
    error_message = "firewall.vpc_id must be a VPC ID such as vpc-0123456789abcdef0. Got \"${var.firewall.vpc_id}\"."
  }

  validation {
    condition     = length(var.firewall.subnet_mappings) > 0
    error_message = "firewall.subnet_mappings must name at least one subnet. Network Firewall creates one endpoint in each mapped subnet."
  }

  validation {
    condition     = alltrue([for k, m in var.firewall.subnet_mappings : can(regex("^subnet-([0-9a-f]{8}|[0-9a-f]{17})$", m.subnet_id))])
    error_message = "Every firewall.subnet_mappings[*].subnet_id must be a subnet ID such as subnet-0123456789abcdef0. Invalid entries: ${join(", ", [for k, m in var.firewall.subnet_mappings : "${k}=${m.subnet_id}" if !can(regex("^subnet-([0-9a-f]{8}|[0-9a-f]{17})$", m.subnet_id))])}."
  }

  validation {
    condition     = length(distinct([for m in values(var.firewall.subnet_mappings) : m.subnet_id])) == length(var.firewall.subnet_mappings)
    error_message = "firewall.subnet_mappings must not map the same subnet twice. Got subnet IDs: ${join(", ", [for m in values(var.firewall.subnet_mappings) : m.subnet_id])}."
  }

  validation {
    condition     = alltrue([for m in values(var.firewall.subnet_mappings) : contains(["IPV4", "DUALSTACK"], m.ip_address_type)])
    error_message = "firewall.subnet_mappings[*].ip_address_type must be IPV4 or DUALSTACK. Got: ${join(", ", distinct([for m in values(var.firewall.subnet_mappings) : m.ip_address_type]))}."
  }

  validation {
    condition     = length(setsubtract(var.firewall.enabled_analysis_types, ["TLS_SNI", "HTTP_HOST"])) == 0
    error_message = "firewall.enabled_analysis_types allows only TLS_SNI and HTTP_HOST. Got: ${join(", ", var.firewall.enabled_analysis_types)}."
  }

  validation {
    condition     = var.firewall.description == null ? true : length(var.firewall.description) <= 512
    error_message = "firewall.description must be at most 512 characters."
  }
}

variable "ha" {
  description = "High availability. min_availability_zones is the smallest number of subnet mappings (each in its own Availability Zone) the module accepts. Default 2; set 1 only for a stack that accepts a single-AZ firewall."
  type = object({
    min_availability_zones = optional(number, 2)
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.ha.min_availability_zones >= 1 && floor(var.ha.min_availability_zones) == var.ha.min_availability_zones
    error_message = "ha.min_availability_zones must be a whole number of at least 1. Got ${var.ha.min_availability_zones}."
  }

  validation {
    condition     = length(var.firewall.subnet_mappings) >= var.ha.min_availability_zones
    error_message = "firewall.subnet_mappings has ${length(var.firewall.subnet_mappings)} subnet(s) but ha.min_availability_zones is ${var.ha.min_availability_zones}. Map one firewall subnet in each of at least ${var.ha.min_availability_zones} Availability Zones, or lower ha.min_availability_zones."
  }
}

variable "policy" {
  description = "Firewall policy: stateless and stateful default actions, stateful engine options, HOME_NET, an optional TLS inspection configuration and references to rule groups this module does not own (shared or AWS managed). Rule groups the module creates are attached automatically from rule_groups."
  type = object({
    description                       = optional(string, null)
    stateless_default_action          = optional(string, "aws:forward_to_sfe")
    stateless_fragment_default_action = optional(string, "aws:forward_to_sfe")
    stateful_rule_order               = optional(string, "STRICT_ORDER")
    stateful_default_actions          = optional(set(string), ["aws:drop_established", "aws:alert_established"])
    stream_exception_policy           = optional(string, "DROP")
    tcp_idle_timeout_seconds          = optional(number, 350)
    home_net_cidrs                    = optional(set(string), [])
    tls_inspection_configuration_arn  = optional(string, null)
    stateful_rule_group_references = optional(map(object({
      arn             = string
      priority        = optional(number, null)
      override_action = optional(string, null)
    })), {})
    stateless_rule_group_references = optional(map(object({
      arn      = string
      priority = number
    })), {})
  })
  default  = {}
  nullable = false

  validation {
    condition = alltrue([
      for a in [var.policy.stateless_default_action, var.policy.stateless_fragment_default_action] :
      contains(["aws:pass", "aws:drop", "aws:forward_to_sfe"], a)
    ])
    error_message = "policy.stateless_default_action and policy.stateless_fragment_default_action must each be aws:pass, aws:drop or aws:forward_to_sfe. Got \"${var.policy.stateless_default_action}\" and \"${var.policy.stateless_fragment_default_action}\"."
  }

  validation {
    condition     = contains(["STRICT_ORDER", "DEFAULT_ACTION_ORDER"], var.policy.stateful_rule_order)
    error_message = "policy.stateful_rule_order must be STRICT_ORDER or DEFAULT_ACTION_ORDER. Got \"${var.policy.stateful_rule_order}\"."
  }

  validation {
    condition = length(setsubtract(var.policy.stateful_default_actions, [
      "aws:drop_strict", "aws:drop_established", "aws:drop_established_app_layer",
      "aws:alert_strict", "aws:alert_established", "aws:alert_established_app_layer",
    ])) == 0
    error_message = "policy.stateful_default_actions allows aws:drop_strict, aws:drop_established, aws:drop_established_app_layer, aws:alert_strict, aws:alert_established and aws:alert_established_app_layer. Got: ${join(", ", var.policy.stateful_default_actions)}."
  }

  validation {
    condition     = var.policy.stateful_rule_order == "STRICT_ORDER" || length(var.policy.stateful_default_actions) == 0
    error_message = "policy.stateful_default_actions can only be set when policy.stateful_rule_order is STRICT_ORDER. Set stateful_default_actions = [] for DEFAULT_ACTION_ORDER. Got: ${join(", ", var.policy.stateful_default_actions)}."
  }

  validation {
    condition     = length([for a in var.policy.stateful_default_actions : a if startswith(a, "aws:drop_")]) <= 1
    error_message = "policy.stateful_default_actions may hold at most one drop action. Got: ${join(", ", var.policy.stateful_default_actions)}."
  }

  validation {
    condition = !(
      length(setintersection(var.policy.stateful_default_actions, ["aws:drop_established", "aws:alert_established"])) > 0 &&
      length(setintersection(var.policy.stateful_default_actions, ["aws:drop_established_app_layer", "aws:alert_established_app_layer"])) > 0
    )
    error_message = "policy.stateful_default_actions cannot mix the established actions (aws:drop_established, aws:alert_established) with the application-layer established actions (aws:drop_established_app_layer, aws:alert_established_app_layer). Got: ${join(", ", var.policy.stateful_default_actions)}."
  }

  validation {
    condition     = contains(["DROP", "CONTINUE", "REJECT"], var.policy.stream_exception_policy)
    error_message = "policy.stream_exception_policy must be DROP, CONTINUE or REJECT. Got \"${var.policy.stream_exception_policy}\"."
  }

  validation {
    condition     = var.policy.tcp_idle_timeout_seconds >= 60 && var.policy.tcp_idle_timeout_seconds <= 6000 && floor(var.policy.tcp_idle_timeout_seconds) == var.policy.tcp_idle_timeout_seconds
    error_message = "policy.tcp_idle_timeout_seconds must be a whole number from 60 to 6000. Got ${var.policy.tcp_idle_timeout_seconds}."
  }

  validation {
    condition     = alltrue([for c in var.policy.home_net_cidrs : can(cidrhost(c, 0))])
    error_message = "policy.home_net_cidrs must hold IPv4 or IPv6 CIDR blocks. Invalid: ${join(", ", [for c in var.policy.home_net_cidrs : c if !can(cidrhost(c, 0))])}."
  }

  validation {
    condition     = var.policy.tls_inspection_configuration_arn == null ? true : can(regex("^arn:aws[a-z-]*:network-firewall:[a-z0-9-]+:[0-9]{12}:tls-configuration/[A-Za-z0-9-]+$", var.policy.tls_inspection_configuration_arn))
    error_message = "policy.tls_inspection_configuration_arn must be a Network Firewall TLS inspection configuration ARN (arn:<partition>:network-firewall:<region>:<account>:tls-configuration/<name>)."
  }

  validation {
    condition     = alltrue([for r in values(var.policy.stateful_rule_group_references) : can(regex("^arn:aws[a-z-]*:network-firewall:[a-z0-9-]+:([0-9]{12}|aws-managed):stateful-rulegroup/[A-Za-z0-9-]+$", r.arn))])
    error_message = "Every policy.stateful_rule_group_references[*].arn must be a stateful rule group ARN in your account or AWS managed (arn:<partition>:network-firewall:<region>:<account|aws-managed>:stateful-rulegroup/<name>). Invalid keys: ${join(", ", [for k, r in var.policy.stateful_rule_group_references : k if !can(regex("^arn:aws[a-z-]*:network-firewall:[a-z0-9-]+:([0-9]{12}|aws-managed):stateful-rulegroup/[A-Za-z0-9-]+$", r.arn))])}."
  }

  validation {
    condition     = alltrue([for r in values(var.policy.stateless_rule_group_references) : can(regex("^arn:aws[a-z-]*:network-firewall:[a-z0-9-]+:([0-9]{12}|aws-managed):stateless-rulegroup/[A-Za-z0-9-]+$", r.arn))])
    error_message = "Every policy.stateless_rule_group_references[*].arn must be a stateless rule group ARN (arn:<partition>:network-firewall:<region>:<account|aws-managed>:stateless-rulegroup/<name>). Invalid keys: ${join(", ", [for k, r in var.policy.stateless_rule_group_references : k if !can(regex("^arn:aws[a-z-]*:network-firewall:[a-z0-9-]+:([0-9]{12}|aws-managed):stateless-rulegroup/[A-Za-z0-9-]+$", r.arn))])}."
  }

  validation {
    condition     = alltrue([for r in values(var.policy.stateful_rule_group_references) : r.override_action == null ? true : r.override_action == "DROP_TO_ALERT"])
    error_message = "policy.stateful_rule_group_references[*].override_action must be null or DROP_TO_ALERT (managed rule groups only)."
  }

  validation {
    condition = alltrue([
      for r in values(var.policy.stateful_rule_group_references) :
      var.policy.stateful_rule_order == "STRICT_ORDER" ? (r.priority == null ? false : r.priority >= 0 && r.priority <= 65535 && floor(r.priority) == r.priority) : r.priority == null
    ])
    error_message = "With policy.stateful_rule_order = STRICT_ORDER every policy.stateful_rule_group_references entry needs a whole-number priority from 0 to 65535; with DEFAULT_ACTION_ORDER priority must be null. Rule order: ${var.policy.stateful_rule_order}."
  }

  validation {
    condition     = alltrue([for r in values(var.policy.stateless_rule_group_references) : r.priority >= 1 && r.priority <= 65535 && floor(r.priority) == r.priority])
    error_message = "Every policy.stateless_rule_group_references[*].priority must be a whole number from 1 to 65535."
  }

  validation {
    condition     = var.policy.description == null ? true : length(var.policy.description) <= 512
    error_message = "policy.description must be at most 512 characters."
  }
}

variable "rule_groups" {
  description = "Rule groups the module creates and attaches to the policy, keyed by a short stable label (1 to 40 lowercase letters, digits or hyphens). Each group sets type (STATEFUL or STATELESS), capacity (fixed at creation; a change replaces the group) and exactly one rules source: rules_string (Suricata), domain_list or stateful_rules (5-tuple) for STATEFUL, stateless_rules for STATELESS."
  type = map(object({
    type         = string
    capacity     = number
    priority     = optional(number, null)
    description  = optional(string, null)
    rules_string = optional(string, null)
    domain_list = optional(object({
      generated_rules_type = string
      target_types         = set(string)
      targets              = set(string)
    }), null)
    stateful_rules = optional(list(object({
      action           = string
      protocol         = string
      source           = optional(string, "ANY")
      source_port      = optional(string, "ANY")
      direction        = optional(string, "FORWARD")
      destination      = optional(string, "ANY")
      destination_port = optional(string, "ANY")
      sid              = number
      rule_options     = optional(map(set(string)), {})
    })), null)
    stateless_rules = optional(list(object({
      priority     = number
      action       = string
      protocols    = optional(set(number), [])
      sources      = optional(set(string), [])
      destinations = optional(set(string), [])
      source_ports = optional(list(object({
        from_port = number
        to_port   = optional(number, null)
      })), [])
      destination_ports = optional(list(object({
        from_port = number
        to_port   = optional(number, null)
      })), [])
      tcp_flags = optional(list(object({
        flags = set(string)
        masks = optional(set(string), [])
      })), [])
    })), null)
    ip_sets   = optional(map(set(string)), {})
    port_sets = optional(map(set(string)), {})
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for k in keys(var.rule_groups) : can(regex("^[a-z0-9]([a-z0-9-]{0,38}[a-z0-9])?$", k))])
    error_message = "rule_groups keys must be 1 to 40 lowercase letters, digits or hyphens and start and end with a letter or digit. Invalid: ${join(", ", [for k in keys(var.rule_groups) : k if !can(regex("^[a-z0-9]([a-z0-9-]{0,38}[a-z0-9])?$", k))])}."
  }

  validation {
    condition     = alltrue([for g in values(var.rule_groups) : contains(["STATEFUL", "STATELESS"], g.type)])
    error_message = "rule_groups[*].type must be STATEFUL or STATELESS. Invalid keys: ${join(", ", [for k, g in var.rule_groups : k if !contains(["STATEFUL", "STATELESS"], g.type)])}."
  }

  validation {
    condition     = alltrue([for g in values(var.rule_groups) : g.capacity >= 1 && g.capacity <= 30000 && floor(g.capacity) == g.capacity])
    error_message = "rule_groups[*].capacity must be a whole number from 1 to 30000 (the Network Firewall maximum for stateful and stateless rule groups). Invalid keys: ${join(", ", [for k, g in var.rule_groups : "${k}=${g.capacity}" if !(g.capacity >= 1 && g.capacity <= 30000 && floor(g.capacity) == g.capacity)])}."
  }

  validation {
    condition = alltrue([
      for g in values(var.rule_groups) : (
        g.type == "STATELESS"
        ? (g.stateless_rules != null && g.rules_string == null && g.domain_list == null && g.stateful_rules == null)
        : (g.stateless_rules == null && length(compact([
          g.rules_string == null ? "" : "rules_string",
          g.domain_list == null ? "" : "domain_list",
          g.stateful_rules == null ? "" : "stateful_rules",
        ])) == 1)
      )
    ])
    error_message = "Each rule group needs exactly one rules source that matches its type: stateless_rules for STATELESS; one of rules_string, domain_list or stateful_rules for STATEFUL. Invalid keys: ${join(", ", [for k, g in var.rule_groups : k if !(g.type == "STATELESS" ? (g.stateless_rules != null && g.rules_string == null && g.domain_list == null && g.stateful_rules == null) : (g.stateless_rules == null && length(compact([g.rules_string == null ? "" : "a", g.domain_list == null ? "" : "b", g.stateful_rules == null ? "" : "c"])) == 1))])}."
  }

  validation {
    condition     = alltrue([for g in values(var.rule_groups) : g.type == "STATEFUL" || (length(g.ip_sets) == 0 && length(g.port_sets) == 0)])
    error_message = "rule_groups[*].ip_sets and port_sets (rule variables) apply only to STATEFUL rule groups. Invalid keys: ${join(", ", [for k, g in var.rule_groups : k if !(g.type == "STATEFUL" || (length(g.ip_sets) == 0 && length(g.port_sets) == 0))])}."
  }

  validation {
    condition = alltrue(flatten([
      for g in values(var.rule_groups) : [
        for n, defs in merge(g.ip_sets, g.port_sets) : can(regex("^[A-Za-z][A-Za-z0-9_]{0,31}$", n)) && length(defs) > 0
      ]
    ]))
    error_message = "rule_groups[*].ip_sets and port_sets keys must be 1 to 32 letters, digits or underscores starting with a letter, and each set must hold at least one entry."
  }

  validation {
    condition = alltrue(flatten([
      for g in values(var.rule_groups) : [for defs in values(g.ip_sets) : [for c in defs : can(cidrhost(c, 0))]]
    ]))
    error_message = "rule_groups[*].ip_sets values must be IPv4 or IPv6 CIDR blocks."
  }

  validation {
    condition = alltrue(flatten([
      for g in values(var.rule_groups) : [
        for defs in values(g.port_sets) : [
          for p in defs : can(regex("^[0-9]{1,5}(:[0-9]{1,5})?$", p)) && alltrue([for n in split(":", p) : tonumber(n) <= 65535])
        ]
      ]
    ]))
    error_message = "rule_groups[*].port_sets values must be a port (443) or a port range (1024:65535) from 0 to 65535."
  }

  validation {
    condition = alltrue([
      for g in values(var.rule_groups) : g.rules_string == null ? true : (
        length(trimspace(g.rules_string)) > 0 &&
        length(g.rules_string) <= 2000000 &&
        alltrue([for line in split("\n", g.rules_string) : length(line) <= 8192])
      )
    ])
    error_message = "rule_groups[*].rules_string must be a non-empty Suricata rules string of at most 2,000,000 characters with no rule longer than 8,192 characters (Network Firewall quotas)."
  }

  validation {
    condition = alltrue([
      for g in values(var.rule_groups) : g.domain_list == null ? true : (
        contains(["ALLOWLIST", "DENYLIST", "REJECTLIST", "ALERTLIST"], g.domain_list.generated_rules_type) &&
        length(g.domain_list.target_types) > 0 &&
        length(setsubtract(g.domain_list.target_types, ["TLS_SNI", "HTTP_HOST"])) == 0 &&
        length(g.domain_list.targets) > 0
      )
    ])
    error_message = "rule_groups[*].domain_list needs generated_rules_type ALLOWLIST, DENYLIST, REJECTLIST or ALERTLIST, target_types from TLS_SNI and HTTP_HOST (at least one), and at least one target domain."
  }

  validation {
    condition = alltrue(flatten([
      for g in values(var.rule_groups) : [
        for r in(g.stateful_rules == null ? [] : g.stateful_rules) : (
          contains(["ALERT", "DROP", "PASS", "REJECT"], r.action) &&
          contains(["IP", "TCP", "UDP", "ICMP", "HTTP", "FTP", "TLS", "SMB", "DNS", "DCERPC", "SSH", "SMTP", "IMAP", "MSN", "KRB5", "IKEV2", "TFTP", "NTP", "DHCP"], r.protocol) &&
          contains(["ANY", "FORWARD"], r.direction)
        )
      ]
    ]))
    error_message = "rule_groups[*].stateful_rules[*] needs action ALERT, DROP, PASS or REJECT; protocol IP, TCP, UDP, ICMP, HTTP, FTP, TLS, SMB, DNS, DCERPC, SSH, SMTP, IMAP, MSN, KRB5, IKEV2, TFTP, NTP or DHCP; and direction ANY or FORWARD."
  }

  validation {
    condition = alltrue(flatten([
      for g in values(var.rule_groups) : [
        for r in(g.stateful_rules == null ? [] : g.stateful_rules) : [
          for a in [r.source, r.destination] : a == "ANY" || can(regex("^\\$[A-Za-z][A-Za-z0-9_]*$", a)) || can(cidrhost(a, 0))
        ]
      ]
    ]))
    error_message = "rule_groups[*].stateful_rules[*].source and destination must be ANY, a rule variable such as $HOME_NET, or an IPv4 or IPv6 CIDR block."
  }

  validation {
    condition = alltrue(flatten([
      for g in values(var.rule_groups) : [
        for r in(g.stateful_rules == null ? [] : g.stateful_rules) : [
          for p in [r.source_port, r.destination_port] : can(regex("^(ANY|\\$[A-Za-z][A-Za-z0-9_]*|!?[0-9]{1,5}(:[0-9]{0,5})?|!?\\[[0-9:, !]+\\])$", p))
        ]
      ]
    ]))
    error_message = "rule_groups[*].stateful_rules[*].source_port and destination_port must be ANY, a port variable such as $HTTP_PORTS, a port (443), a range (1024:65535) or a bracketed list ([80,443])."
  }

  validation {
    condition = alltrue([
      for g in values(var.rule_groups) : g.stateful_rules == null ? true : (
        length(g.stateful_rules) > 0 &&
        alltrue([for r in g.stateful_rules : r.sid >= 1 && floor(r.sid) == r.sid && !contains(keys(r.rule_options), "sid")]) &&
        length(distinct([for r in g.stateful_rules : r.sid])) == length(g.stateful_rules)
      )
    ])
    error_message = "rule_groups[*].stateful_rules must hold at least one rule, each with a unique whole-number sid of at least 1 within its group. Set the sid in sid, not in rule_options."
  }

  validation {
    condition = alltrue([
      for g in values(var.rule_groups) : g.stateless_rules == null ? true : (
        length(g.stateless_rules) > 0 &&
        length(distinct([for r in g.stateless_rules : r.priority])) == length(g.stateless_rules) &&
        alltrue([
          for r in g.stateless_rules :
          contains(["aws:pass", "aws:drop", "aws:forward_to_sfe"], r.action) && r.priority >= 1 && r.priority <= 65535 && floor(r.priority) == r.priority
        ])
      )
    ])
    error_message = "rule_groups[*].stateless_rules must hold at least one rule; each needs action aws:pass, aws:drop or aws:forward_to_sfe and a whole-number priority from 1 to 65535 that is unique within its group."
  }

  validation {
    condition = alltrue(flatten([
      for g in values(var.rule_groups) : [
        for r in(g.stateless_rules == null ? [] : g.stateless_rules) : concat(
          [for p in r.protocols : p >= 0 && p <= 255 && floor(p) == p],
          [for a in setunion(r.sources, r.destinations) : can(cidrhost(a, 0))],
          [for p in concat(r.source_ports, r.destination_ports) : p.from_port >= 0 && p.from_port <= 65535 && (p.to_port == null ? true : p.to_port >= p.from_port && p.to_port <= 65535)],
          [for f in r.tcp_flags : length(f.flags) > 0 && length(setsubtract(setunion(f.flags, f.masks), ["FIN", "SYN", "RST", "PSH", "ACK", "URG", "ECE", "CWR"])) == 0 && (length(f.masks) == 0 || length(setsubtract(f.flags, f.masks)) == 0)],
        )
      ]
    ]))
    error_message = "rule_groups[*].stateless_rules[*] match settings are invalid: protocols must be IANA numbers 0 to 255, sources and destinations CIDR blocks, ports 0 to 65535 with from_port <= to_port, and tcp_flags flags and masks from FIN, SYN, RST, PSH, ACK, URG, ECE, CWR (flags must be a subset of masks when masks is set)."
  }

  validation {
    condition = alltrue([
      for g in values(var.rule_groups) : (
        g.stateful_rules != null ? g.capacity >= length(g.stateful_rules) : (
          g.stateless_rules != null ? g.capacity >= sum(concat([0], [
            for r in g.stateless_rules :
            max(1, length(r.protocols)) * max(1, length(r.sources)) * max(1, length(r.destinations)) * max(1, length(r.source_ports)) * max(1, length(r.destination_ports)) * max(1, length(r.tcp_flags))
          ])) : true
        )
      )
    ])
    error_message = "rule_groups[*].capacity is below what the rules need. A stateful 5-tuple group needs at least one unit per rule; a stateless group needs the sum, over its rules, of the product of the number of entries in each match setting (an empty setting counts 1). Capacity cannot change after creation, so leave room to grow."
  }

  validation {
    condition = alltrue([
      for g in values(var.rule_groups) : (
        g.type == "STATELESS"
        ? (g.priority == null ? false : g.priority >= 1 && g.priority <= 65535 && floor(g.priority) == g.priority)
        : (var.policy.stateful_rule_order == "STRICT_ORDER" ? (g.priority == null ? false : g.priority >= 0 && g.priority <= 65535 && floor(g.priority) == g.priority) : g.priority == null)
      )
    ])
    error_message = "rule_groups[*].priority: STATELESS groups need a whole-number priority from 1 to 65535; STATEFUL groups need a priority from 0 to 65535 when policy.stateful_rule_order is STRICT_ORDER and must leave it null with DEFAULT_ACTION_ORDER (rule order: ${var.policy.stateful_rule_order}). Invalid keys: ${join(", ", [for k, g in var.rule_groups : k if !(g.type == "STATELESS" ? g.priority != null : (var.policy.stateful_rule_order == "STRICT_ORDER" ? g.priority != null : g.priority == null))])}."
  }

  validation {
    condition     = length(concat([for g in values(var.rule_groups) : g.priority if g.type == "STATELESS"], [for r in values(var.policy.stateless_rule_group_references) : r.priority])) == length(distinct(concat([for g in values(var.rule_groups) : g.priority if g.type == "STATELESS"], [for r in values(var.policy.stateless_rule_group_references) : r.priority])))
    error_message = "Stateless rule group priorities must be unique across rule_groups and policy.stateless_rule_group_references."
  }

  validation {
    condition     = var.policy.stateful_rule_order != "STRICT_ORDER" || length(concat([for g in values(var.rule_groups) : g.priority if g.type == "STATEFUL"], [for r in values(var.policy.stateful_rule_group_references) : r.priority])) == length(distinct(concat([for g in values(var.rule_groups) : g.priority if g.type == "STATEFUL"], [for r in values(var.policy.stateful_rule_group_references) : r.priority])))
    error_message = "With STRICT_ORDER, stateful rule group priorities must be unique across rule_groups and policy.stateful_rule_group_references."
  }

  validation {
    condition = (
      length([for g in values(var.rule_groups) : g if g.type == "STATEFUL"]) + length(var.policy.stateful_rule_group_references) <= 20 &&
      length([for g in values(var.rule_groups) : g if g.type == "STATELESS"]) + length(var.policy.stateless_rule_group_references) <= 20
    )
    error_message = "A firewall policy holds at most 20 stateful and 20 stateless rule groups (Network Firewall quota). Got ${length([for g in values(var.rule_groups) : g if g.type == "STATEFUL"]) + length(var.policy.stateful_rule_group_references)} stateful and ${length([for g in values(var.rule_groups) : g if g.type == "STATELESS"]) + length(var.policy.stateless_rule_group_references)} stateless, counting rule_groups and policy references."
  }

  validation {
    condition = (
      sum(concat([0], [for g in values(var.rule_groups) : g.capacity if g.type == "STATEFUL"])) <= 30000 &&
      sum(concat([0], [for g in values(var.rule_groups) : g.capacity if g.type == "STATELESS"])) <= 30000
    )
    error_message = "The module's rule groups reserve more than 30,000 capacity units of one type in the policy (Network Firewall quota: 30,000 stateful and 30,000 stateless rules per policy). Lower rule_groups[*].capacity."
  }

  validation {
    condition     = alltrue([for g in values(var.rule_groups) : g.description == null ? true : length(g.description) <= 512])
    error_message = "rule_groups[*].description must be at most 512 characters."
  }
}

variable "logging" {
  description = "Firewall logging, on by default. destinations is keyed by log type (ALERT, FLOW, TLS). CloudWatchLogs (the default) makes the module create one log group per log type, encrypted with kms_key_arn. S3 and KinesisDataFirehose name a bucket or delivery stream that the caller owns and encrypts with a customer managed KMS key."
  type = object({
    create                      = optional(bool, true)
    retention_in_days           = optional(number, 365)
    enable_monitoring_dashboard = optional(bool, false)
    destinations = optional(map(object({
      type                 = optional(string, "CloudWatchLogs")
      bucket_name          = optional(string, null)
      prefix               = optional(string, null)
      delivery_stream_name = optional(string, null)
    })), { ALERT = {}, FLOW = {} })
  })
  default  = {}
  nullable = false

  validation {
    condition     = length(setsubtract(keys(var.logging.destinations), ["ALERT", "FLOW", "TLS"])) == 0
    error_message = "logging.destinations keys must be log types ALERT, FLOW or TLS. Got: ${join(", ", keys(var.logging.destinations))}."
  }

  validation {
    condition     = !var.logging.create || length(var.logging.destinations) > 0
    error_message = "logging.create is true but logging.destinations is empty. Add at least one of ALERT, FLOW or TLS, or set logging.create = false."
  }

  validation {
    condition     = alltrue([for d in values(var.logging.destinations) : contains(["CloudWatchLogs", "S3", "KinesisDataFirehose"], d.type)])
    error_message = "logging.destinations[*].type must be CloudWatchLogs, S3 or KinesisDataFirehose. Got: ${join(", ", distinct([for d in values(var.logging.destinations) : d.type]))}."
  }

  validation {
    condition = alltrue([
      for d in values(var.logging.destinations) : (
        d.type == "S3" ? (d.bucket_name != null && d.delivery_stream_name == null) : (
          d.type == "KinesisDataFirehose" ? (d.delivery_stream_name != null && d.bucket_name == null && d.prefix == null) : (d.bucket_name == null && d.prefix == null && d.delivery_stream_name == null)
        )
      )
    ])
    error_message = "logging.destinations: S3 needs bucket_name (and optional prefix) only; KinesisDataFirehose needs delivery_stream_name only; CloudWatchLogs takes none of bucket_name, prefix or delivery_stream_name (the module creates the log group). Log types with wrong fields: ${join(", ", [for k, d in var.logging.destinations : k if !(d.type == "S3" ? (d.bucket_name != null && d.delivery_stream_name == null) : (d.type == "KinesisDataFirehose" ? (d.delivery_stream_name != null && d.bucket_name == null && d.prefix == null) : (d.bucket_name == null && d.prefix == null && d.delivery_stream_name == null)))])}."
  }

  validation {
    condition = alltrue([
      for d in values(var.logging.destinations) : (
        (d.bucket_name == null ? true : can(regex("^[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]$", d.bucket_name))) &&
        (d.prefix == null ? true : !startswith(d.prefix, "/") && length(d.prefix) > 0 && length(d.prefix) <= 512)
      )
    ])
    error_message = "logging.destinations[*].bucket_name must be an S3 bucket name (3 to 63 lowercase letters, digits, dots or hyphens) and prefix must be 1 to 512 characters that do not start with a slash."
  }

  validation {
    condition     = alltrue([for d in values(var.logging.destinations) : d.delivery_stream_name == null ? true : can(regex("^[a-zA-Z0-9._-]{1,64}$", d.delivery_stream_name))])
    error_message = "logging.destinations[*].delivery_stream_name must be a Firehose stream name of 1 to 64 letters, digits, dots, underscores or hyphens."
  }

  validation {
    condition     = contains([1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, 3653], var.logging.retention_in_days)
    error_message = "logging.retention_in_days must be a CloudWatch Logs retention value: 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288 or 3653. Got ${var.logging.retention_in_days}."
  }
}

variable "alarms" {
  description = "CloudWatch alarms, off by default. Set create = true to create them. disabled skips single alarm keys. Keys: other_dropped_packets, invalid_dropped_packets, stream_exception_policy_packets."
  type = object({
    create        = optional(bool, false)
    sns_topic_arn = optional(string, null)
    disabled      = optional(set(string), [])
    thresholds    = optional(map(number), {})
  })
  default  = {}
  nullable = false

  validation {
    condition     = length(setsubtract(var.alarms.disabled, ["other_dropped_packets", "invalid_dropped_packets", "stream_exception_policy_packets"])) == 0
    error_message = "alarms.disabled has unknown keys: ${join(", ", setsubtract(var.alarms.disabled, ["other_dropped_packets", "invalid_dropped_packets", "stream_exception_policy_packets"]))}. Allowed: other_dropped_packets, invalid_dropped_packets, stream_exception_policy_packets."
  }

  validation {
    condition     = length(setsubtract(keys(var.alarms.thresholds), ["other_dropped_packets", "invalid_dropped_packets", "stream_exception_policy_packets"])) == 0
    error_message = "alarms.thresholds has unknown keys: ${join(", ", setsubtract(keys(var.alarms.thresholds), ["other_dropped_packets", "invalid_dropped_packets", "stream_exception_policy_packets"]))}. Allowed: other_dropped_packets, invalid_dropped_packets, stream_exception_policy_packets."
  }

  validation {
    condition     = alltrue([for v in values(var.alarms.thresholds) : v >= 0])
    error_message = "alarms.thresholds values must be 0 or greater (packet counts per 5 minutes)."
  }

  validation {
    condition     = var.alarms.sns_topic_arn == null ? true : can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}(\\.fifo)?$", var.alarms.sns_topic_arn))
    error_message = "alarms.sns_topic_arn must be an SNS topic ARN (arn:<partition>:sns:<region>:<account>:<topic>)."
  }
}

variable "tags" {
  description = "Additional tags for every resource that accepts tags. Merged before the mandatory tags (Application, Environment, Name, ManagedBy), which cannot be overridden."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(setunion(keys(var.tags), ["Application", "Environment", "Name", "ManagedBy"])) <= 46
    error_message = "tags plus the four mandatory tags must total 46 or fewer keys, leaving headroom under the AWS limit of 50 for provider default_tags. Got ${length(setunion(keys(var.tags), ["Application", "Environment", "Name", "ManagedBy"]))}."
  }

  validation {
    condition     = alltrue([for k, v in var.tags : length(k) >= 1 && length(k) <= 128 && length(v) <= 256 && !startswith(lower(k), "aws:")])
    error_message = "tags keys must be 1 to 128 characters and must not start with aws:; values must be at most 256 characters."
  }
}
