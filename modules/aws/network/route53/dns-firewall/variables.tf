variable "application" {
  description = "First part of every name <application>-<environment>-<name>-<key>. Letters, digits, _ and -. A change replaces the rule groups, rules and domain lists."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_-]+$", var.application))
    error_message = "application must be non-empty and contain only letters, digits, _ and -. Got \"${var.application}\"."
  }
}

variable "environment" {
  description = "Environment label: sandbox, dev, test, qa, uat, staging, preprod or prod. No default depends on it. A change replaces the rule groups, rules and domain lists."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["sandbox", "dev", "test", "qa", "uat", "staging", "preprod", "prod"], var.environment)
    error_message = "environment must be sandbox, dev, test, qa, uat, staging, preprod or prod. Got \"${var.environment}\"."
  }
}

variable "name" {
  description = "Last fixed part of every name <application>-<environment>-<name>-<key>. Letters, digits, _ and -. A change replaces the rule groups, rules and domain lists."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_-]+$", var.name))
    error_message = "name must be non-empty and contain only letters, digits, _ and -. Got \"${var.name}\"."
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

variable "rule_groups" {
  description = "Rule groups this call creates, by label. rules, by label: priority (lowest first, unique in the group) and action ALERT, BLOCK or ALLOW. Each rule takes exactly one of domains (your own list, the module creates it), domain_list_id (an AWS managed list or a list that exists) or threat (DGA, DICTIONARY_DGA or DNS_TUNNELING, paid Advanced, with confidence LOW, MEDIUM or HIGH). block_response (NODATA by default, NXDOMAIN or OVERRIDE) and block_override only with BLOCK. query_type limits a list rule to one DNS type. trust_redirection = true checks only the first name of a CNAME or DNAME chain."
  type = map(object({
    rules = optional(map(object({
      priority          = number
      action            = string
      domains           = optional(set(string), null)
      domain_list_id    = optional(string, null)
      threat            = optional(string, null)
      confidence        = optional(string, null)
      query_type        = optional(string, null)
      trust_redirection = optional(bool, false)
      block_response    = optional(string, null)
      block_override = optional(object({
        domain = string
        ttl    = number
      }), null)
    })), {})
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in keys(var.rule_groups) : can(regex("^[a-z][a-z0-9-]*$", key)) && length("${var.application}-${var.environment}-${var.name}-${key}") <= 64])
    error_message = "rule_groups keys must start with a lowercase letter and have only lowercase letters, digits and -, and <application>-<environment>-<name>-<key> must be at most 64 characters. Invalid keys: ${join(", ", [for key in keys(var.rule_groups) : key if !(can(regex("^[a-z][a-z0-9-]*$", key)) && length("${var.application}-${var.environment}-${var.name}-${key}") <= 64)])}."
  }

  validation {
    condition     = alltrue([for group in values(var.rule_groups) : group != null])
    error_message = "rule_groups entries must not be null; remove the key instead. Null keys: ${join(", ", [for key, group in var.rule_groups : key if group == null])}."
  }

  validation {
    condition     = length(flatten([for g, group in var.rule_groups : [for k, rule in try(group.rules, {}) : "${g}/${k}" if rule == null]])) == 0
    error_message = "rule_groups[*].rules entries must not be null; remove the key instead. Null: ${join(", ", flatten([for g, group in var.rule_groups : [for k, rule in try(group.rules, {}) : "${g}/${k}" if rule == null]]))}."
  }

  validation {
    condition     = length(flatten([for g, group in var.rule_groups : [for k, rule in try(group.rules, {}) : "${g}/${k}" if !(can(regex("^[a-z][a-z0-9-]*$", k)) && length("${var.application}-${var.environment}-${var.name}-${g}-${k}") <= 64)]])) == 0
    error_message = "rule_groups[*].rules keys must start with a lowercase letter and have only lowercase letters, digits and -, and <application>-<environment>-<name>-<group>-<rule> must be at most 64 characters. Invalid: ${join(", ", flatten([for g, group in var.rule_groups : [for k, rule in try(group.rules, {}) : "${g}/${k}" if !(can(regex("^[a-z][a-z0-9-]*$", k)) && length("${var.application}-${var.environment}-${var.name}-${g}-${k}") <= 64)]]))}."
  }

  validation {
    condition     = length(flatten([for g, group in var.rule_groups : [for k, rule in try(group.rules, {}) : "${g}/${k}" if !try(contains(["ALERT", "BLOCK", "ALLOW"], rule.action), rule == null)]])) == 0
    error_message = "rule_groups[*].rules[*].action must be ALERT, BLOCK or ALLOW. Invalid: ${join(", ", flatten([for g, group in var.rule_groups : [for k, rule in try(group.rules, {}) : "${g}/${k}" if !try(contains(["ALERT", "BLOCK", "ALLOW"], rule.action), rule == null)]]))}."
  }

  validation {
    condition     = length(flatten([for g, group in var.rule_groups : [for k, rule in try(group.rules, {}) : "${g}/${k}" if !try(rule.priority >= 1 && floor(rule.priority) == rule.priority, rule == null)]])) == 0
    error_message = "rule_groups[*].rules[*].priority must be a whole number of 1 or more. Invalid: ${join(", ", flatten([for g, group in var.rule_groups : [for k, rule in try(group.rules, {}) : "${g}/${k}" if !try(rule.priority >= 1 && floor(rule.priority) == rule.priority, rule == null)]]))}."
  }

  validation {
    condition     = alltrue([for group in values(var.rule_groups) : try(length(distinct([for rule in values(group.rules) : rule.priority])) == length(group.rules), true)])
    error_message = "rule_groups[*].rules[*].priority must be unique in its rule group. Groups with a priority used twice: ${join(", ", [for key, group in var.rule_groups : key if !try(length(distinct([for rule in values(group.rules) : rule.priority])) == length(group.rules), true)])}."
  }

  validation {
    condition     = length(flatten([for g, group in var.rule_groups : [for k, rule in try(group.rules, {}) : "${g}/${k}" if !try(length([for given in [rule.domains != null, rule.domain_list_id != null, rule.threat != null] : given if given]) == 1, rule == null)]])) == 0
    error_message = "rule_groups[*].rules[*] needs exactly one of domains, domain_list_id and threat. Invalid: ${join(", ", flatten([for g, group in var.rule_groups : [for k, rule in try(group.rules, {}) : "${g}/${k}" if !try(length([for given in [rule.domains != null, rule.domain_list_id != null, rule.threat != null] : given if given]) == 1, rule == null)]]))}."
  }

  validation {
    condition     = length(flatten([for g, group in var.rule_groups : [for k, rule in try(group.rules, {}) : "${g}/${k}" if !try(rule.domains == null ? true : length(rule.domains) > 0 && alltrue([for domain in rule.domains : length(domain) >= 1 && length(domain) <= 255 && can(regex("^(\\*\\.?)?([A-Za-z0-9-]+(\\.[A-Za-z0-9-]+)*\\.?)?$", domain))]), rule == null)]])) == 0
    error_message = "rule_groups[*].rules[*].domains needs at least one domain. A domain has letters, digits, - and ., may start with *, and is at most 255 characters, such as example.com or *.example.com. Invalid: ${join(", ", flatten([for g, group in var.rule_groups : [for k, rule in try(group.rules, {}) : "${g}/${k}" if !try(rule.domains == null ? true : length(rule.domains) > 0 && alltrue([for domain in rule.domains : length(domain) >= 1 && length(domain) <= 255 && can(regex("^(\\*\\.?)?([A-Za-z0-9-]+(\\.[A-Za-z0-9-]+)*\\.?)?$", domain))]), rule == null)]]))}."
  }

  validation {
    condition     = length(flatten([for g, group in var.rule_groups : [for k, rule in try(group.rules, {}) : "${g}/${k}" if !try(rule.domain_list_id == null ? true : can(regex("^rslvr-fdl-[0-9a-z-]+$", rule.domain_list_id)), rule == null)]])) == 0
    error_message = "rule_groups[*].rules[*].domain_list_id must be the ID of a domain list, rslvr-fdl-... Invalid: ${join(", ", flatten([for g, group in var.rule_groups : [for k, rule in try(group.rules, {}) : "${g}/${k}" if !try(rule.domain_list_id == null ? true : can(regex("^rslvr-fdl-[0-9a-z-]+$", rule.domain_list_id)), rule == null)]]))}."
  }

  validation {
    condition     = alltrue([for group in values(var.rule_groups) : try(length(distinct(compact([for rule in values(group.rules) : rule.domain_list_id]))) == length(compact([for rule in values(group.rules) : rule.domain_list_id])), true)])
    error_message = "rule_groups[*].rules[*].domain_list_id can be used once in a rule group. Groups with a list used twice: ${join(", ", [for key, group in var.rule_groups : key if !try(length(distinct(compact([for rule in values(group.rules) : rule.domain_list_id]))) == length(compact([for rule in values(group.rules) : rule.domain_list_id])), true)])}."
  }

  validation {
    condition     = length(flatten([for g, group in var.rule_groups : [for k, rule in try(group.rules, {}) : "${g}/${k}" if !try(rule.threat == null || contains(["DGA", "DICTIONARY_DGA", "DNS_TUNNELING"], rule.threat), rule == null)]])) == 0
    error_message = "rule_groups[*].rules[*].threat must be DGA, DICTIONARY_DGA or DNS_TUNNELING. Invalid: ${join(", ", flatten([for g, group in var.rule_groups : [for k, rule in try(group.rules, {}) : "${g}/${k}" if !try(rule.threat == null || contains(["DGA", "DICTIONARY_DGA", "DNS_TUNNELING"], rule.threat), rule == null)]]))}."
  }

  validation {
    condition     = length(flatten([for g, group in var.rule_groups : [for k, rule in try(group.rules, {}) : "${g}/${k}" if !try(rule.threat == null ? rule.confidence == null : contains(["LOW", "MEDIUM", "HIGH"], rule.confidence), rule == null)]])) == 0
    error_message = "rule_groups[*].rules[*].confidence must be LOW, MEDIUM or HIGH with threat, and left out without it. Invalid: ${join(", ", flatten([for g, group in var.rule_groups : [for k, rule in try(group.rules, {}) : "${g}/${k}" if !try(rule.threat == null ? rule.confidence == null : contains(["LOW", "MEDIUM", "HIGH"], rule.confidence), rule == null)]]))}."
  }

  validation {
    condition     = length(flatten([for g, group in var.rule_groups : [for k, rule in try(group.rules, {}) : "${g}/${k}" if try(rule.threat != null && rule.action == "ALLOW", false)]])) == 0
    error_message = "rule_groups[*].rules[*].action must be ALERT or BLOCK with threat: AWS has no ALLOW for Advanced rules. Invalid: ${join(", ", flatten([for g, group in var.rule_groups : [for k, rule in try(group.rules, {}) : "${g}/${k}" if try(rule.threat != null && rule.action == "ALLOW", false)]]))}."
  }

  validation {
    condition     = length(flatten([for g, group in var.rule_groups : [for k, rule in try(group.rules, {}) : "${g}/${k}" if !try(rule.query_type == null ? true : rule.threat == null && can(regex("^(A|AAAA|CAA|CNAME|DS|MX|NAPTR|NS|PTR|SOA|SPF|SRV|TXT|TYPE[1-9][0-9]{0,4})$", rule.query_type)) && try(tonumber(trimprefix(rule.query_type, "TYPE")) <= 65534, true), rule == null)]])) == 0
    error_message = "rule_groups[*].rules[*].query_type must be A, AAAA, CAA, CNAME, DS, MX, NAPTR, NS, PTR, SOA, SPF, SRV, TXT or TYPE1 to TYPE65534, and only on a rule with domains or domain_list_id. Invalid: ${join(", ", flatten([for g, group in var.rule_groups : [for k, rule in try(group.rules, {}) : "${g}/${k}" if !try(rule.query_type == null ? true : rule.threat == null && can(regex("^(A|AAAA|CAA|CNAME|DS|MX|NAPTR|NS|PTR|SOA|SPF|SRV|TXT|TYPE[1-9][0-9]{0,4})$", rule.query_type)) && try(tonumber(trimprefix(rule.query_type, "TYPE")) <= 65534, true), rule == null)]]))}."
  }

  validation {
    condition     = length(flatten([for g, group in var.rule_groups : [for k, rule in try(group.rules, {}) : "${g}/${k}" if try(rule.threat != null && rule.trust_redirection, false)]])) == 0
    error_message = "rule_groups[*].rules[*].trust_redirection works only on a rule with domains or domain_list_id. Invalid: ${join(", ", flatten([for g, group in var.rule_groups : [for k, rule in try(group.rules, {}) : "${g}/${k}" if try(rule.threat != null && rule.trust_redirection, false)]]))}."
  }

  validation {
    condition     = length(flatten([for g, group in var.rule_groups : [for k, rule in try(group.rules, {}) : "${g}/${k}" if !try(rule.action == "BLOCK" || (rule.block_response == null && rule.block_override == null), rule == null)]])) == 0
    error_message = "rule_groups[*].rules[*].block_response and block_override work only with action BLOCK. Invalid: ${join(", ", flatten([for g, group in var.rule_groups : [for k, rule in try(group.rules, {}) : "${g}/${k}" if !try(rule.action == "BLOCK" || (rule.block_response == null && rule.block_override == null), rule == null)]]))}."
  }

  validation {
    condition     = length(flatten([for g, group in var.rule_groups : [for k, rule in try(group.rules, {}) : "${g}/${k}" if !try(rule.block_response == null || contains(["NODATA", "NXDOMAIN", "OVERRIDE"], rule.block_response), rule == null)]])) == 0
    error_message = "rule_groups[*].rules[*].block_response must be NODATA, NXDOMAIN or OVERRIDE. Invalid: ${join(", ", flatten([for g, group in var.rule_groups : [for k, rule in try(group.rules, {}) : "${g}/${k}" if !try(rule.block_response == null || contains(["NODATA", "NXDOMAIN", "OVERRIDE"], rule.block_response), rule == null)]]))}."
  }

  validation {
    condition     = length(flatten([for g, group in var.rule_groups : [for k, rule in try(group.rules, {}) : "${g}/${k}" if !try((rule.block_override != null) == (rule.block_response == "OVERRIDE"), rule == null)]])) == 0
    error_message = "rule_groups[*].rules[*] needs block_override with block_response OVERRIDE, and only then. Invalid: ${join(", ", flatten([for g, group in var.rule_groups : [for k, rule in try(group.rules, {}) : "${g}/${k}" if !try((rule.block_override != null) == (rule.block_response == "OVERRIDE"), rule == null)]]))}."
  }

  validation {
    condition     = length(flatten([for g, group in var.rule_groups : [for k, rule in try(group.rules, {}) : "${g}/${k}" if !try(rule.block_override == null ? true : length(rule.block_override.domain) >= 1 && length(rule.block_override.domain) <= 255 && rule.block_override.ttl >= 1 && rule.block_override.ttl <= 604800 && floor(rule.block_override.ttl) == rule.block_override.ttl, rule == null)]])) == 0
    error_message = "rule_groups[*].rules[*].block_override needs a domain of 1 to 255 characters and a ttl of 1 to 604800 whole seconds. Invalid: ${join(", ", flatten([for g, group in var.rule_groups : [for k, rule in try(group.rules, {}) : "${g}/${k}" if !try(rule.block_override == null ? true : length(rule.block_override.domain) >= 1 && length(rule.block_override.domain) <= 255 && rule.block_override.ttl >= 1 && rule.block_override.ttl <= 604800 && floor(rule.block_override.ttl) == rule.block_override.ttl, rule == null)]]))}."
  }
}

variable "associations" {
  description = "Which rule groups filter which VPCs, by label. vpc_id; priority from 100 to 9900, lowest first, unique per VPC; exactly one of rule_group (a key of rule_groups) or rule_group_id (a group that exists, for example one that another account shared through security/ram). mutation_protection = true stops changes and removal until you set it back to false."
  type = map(object({
    vpc_id              = string
    priority            = number
    rule_group          = optional(string, null)
    rule_group_id       = optional(string, null)
    mutation_protection = optional(bool, true)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in keys(var.associations) : can(regex("^[a-z][a-z0-9-]*$", key)) && length("${var.application}-${var.environment}-${var.name}-${key}") <= 64])
    error_message = "associations keys must start with a lowercase letter and have only lowercase letters, digits and -, and <application>-<environment>-<name>-<key> must be at most 64 characters. Invalid keys: ${join(", ", [for key in keys(var.associations) : key if !(can(regex("^[a-z][a-z0-9-]*$", key)) && length("${var.application}-${var.environment}-${var.name}-${key}") <= 64)])}."
  }

  validation {
    condition     = alltrue([for association in values(var.associations) : association != null])
    error_message = "associations entries must not be null; remove the key instead. Null keys: ${join(", ", [for key, association in var.associations : key if association == null])}."
  }

  validation {
    condition     = alltrue([for association in values(var.associations) : try(can(regex("^vpc-[0-9a-f]{8,17}$", association.vpc_id)), association == null)])
    error_message = "associations[*].vpc_id must be a VPC ID, vpc-... Invalid keys: ${join(", ", [for key, association in var.associations : key if !try(can(regex("^vpc-[0-9a-f]{8,17}$", association.vpc_id)), association == null)])}."
  }

  validation {
    condition     = alltrue([for association in values(var.associations) : try(association.priority >= 100 && association.priority <= 9900 && floor(association.priority) == association.priority, association == null)])
    error_message = "associations[*].priority must be a whole number from 100 to 9900. Invalid keys: ${join(", ", [for key, association in var.associations : key if !try(association.priority >= 100 && association.priority <= 9900 && floor(association.priority) == association.priority, association == null)])}."
  }

  validation {
    condition     = alltrue([for association in values(var.associations) : try((association.rule_group != null) != (association.rule_group_id != null), association == null)])
    error_message = "associations[*] needs exactly one of rule_group and rule_group_id. Invalid keys: ${join(", ", [for key, association in var.associations : key if !try((association.rule_group != null) != (association.rule_group_id != null), association == null)])}."
  }

  validation {
    condition     = alltrue([for association in values(var.associations) : try(association.rule_group == null ? true : contains(keys(var.rule_groups), association.rule_group), association == null)])
    error_message = "associations[*].rule_group must be a key of rule_groups. For a group that exists, use rule_group_id. Invalid keys: ${join(", ", [for key, association in var.associations : key if !try(association.rule_group == null ? true : contains(keys(var.rule_groups), association.rule_group), association == null)])}."
  }

  validation {
    condition     = alltrue([for association in values(var.associations) : try(association.rule_group_id == null ? true : can(regex("^rslvr-frg-[0-9a-z-]+$", association.rule_group_id)), association == null)])
    error_message = "associations[*].rule_group_id must be the ID of a rule group, rslvr-frg-..., not its ARN. Invalid keys: ${join(", ", [for key, association in var.associations : key if !try(association.rule_group_id == null ? true : can(regex("^rslvr-frg-[0-9a-z-]+$", association.rule_group_id)), association == null)])}."
  }

  validation {
    condition     = length(distinct([for key, association in var.associations : try("${association.vpc_id}/${association.priority}", key)])) == length(var.associations)
    error_message = "associations[*].priority must be unique for each VPC. Two entries of one VPC have the same priority."
  }

  validation {
    condition     = length(distinct([for key, association in var.associations : try("${association.vpc_id}/${coalesce(association.rule_group, association.rule_group_id)}", key)])) == length(var.associations)
    error_message = "associations can bind one rule group to one VPC once. Two entries name the same VPC and rule group."
  }
}

variable "fail_mode" {
  description = "What a VPC does when DNS Firewall does not answer, by label: vpc_id and mode. closed (AWS default) fails the query with SERVFAIL; open lets it through unfiltered. A VPC that is not listed is not managed. One entry per VPC, in one call only. Removing an entry sets the VPC back to closed."
  type = map(object({
    vpc_id = string
    mode   = optional(string, "closed")
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in keys(var.fail_mode) : can(regex("^[a-z][a-z0-9-]*$", key))])
    error_message = "fail_mode keys must start with a lowercase letter and have only lowercase letters, digits and -. Invalid keys: ${join(", ", [for key in keys(var.fail_mode) : key if !can(regex("^[a-z][a-z0-9-]*$", key))])}."
  }

  validation {
    condition     = alltrue([for entry in values(var.fail_mode) : entry != null])
    error_message = "fail_mode entries must not be null; remove the key instead. Null keys: ${join(", ", [for key, entry in var.fail_mode : key if entry == null])}."
  }

  validation {
    condition     = alltrue([for entry in values(var.fail_mode) : try(can(regex("^vpc-[0-9a-f]{8,17}$", entry.vpc_id)), entry == null)])
    error_message = "fail_mode[*].vpc_id must be a VPC ID, vpc-... Invalid keys: ${join(", ", [for key, entry in var.fail_mode : key if !try(can(regex("^vpc-[0-9a-f]{8,17}$", entry.vpc_id)), entry == null)])}."
  }

  validation {
    condition     = alltrue([for entry in values(var.fail_mode) : try(contains(["open", "closed"], entry.mode), entry == null)])
    error_message = "fail_mode[*].mode must be open or closed. Invalid keys: ${join(", ", [for key, entry in var.fail_mode : key if !try(contains(["open", "closed"], entry.mode), entry == null)])}."
  }

  validation {
    condition     = length(distinct([for key, entry in var.fail_mode : try(entry.vpc_id, key)])) == length(var.fail_mode)
    error_message = "fail_mode can have one entry for each VPC. Two entries name the same vpc_id."
  }
}

variable "alarms" {
  description = "CloudWatch alarms on query counts, off by default: set create = true. No alarm has a default threshold: each exists only with an entry in thresholds, the number of queries in 5 minutes that raises it. Keys: <rule group>_queries, <rule group>_<rule>_matches for a rule with a domain list, <association>_vpc_queries. disabled skips single keys."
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
    error_message = "alarms.sns_topic_arn must be null or an SNS topic ARN. Got \"${coalesce(var.alarms.sns_topic_arn, "null")}\"."
  }

  validation {
    condition     = alltrue([for key in var.alarms.disabled : contains(local.alarm_keys, key)])
    error_message = "alarms.disabled has unknown keys: ${join(", ", [for key in var.alarms.disabled : key if !contains(local.alarm_keys, key)])}. Allowed: ${join(", ", local.alarm_keys)}."
  }

  validation {
    condition     = alltrue([for key in keys(var.alarms.thresholds) : contains(local.alarm_keys, key)])
    error_message = "alarms.thresholds has unknown keys: ${join(", ", [for key in keys(var.alarms.thresholds) : key if !contains(local.alarm_keys, key)])}. Allowed: ${join(", ", local.alarm_keys)}."
  }

  validation {
    condition     = alltrue([for value in values(var.alarms.thresholds) : try(value > 0, false)])
    error_message = "alarms.thresholds must be above 0. Invalid keys: ${join(", ", [for key, value in var.alarms.thresholds : key if !try(value > 0, false)])}."
  }
}

variable "alerts" {
  description = "Messages about matched queries, by label, to an SNS topic, off by default. actions chooses BLOCK, ALERT or both (default). Covers the rule groups that this call creates or associates. AWS sends one event per domain in 6 hours. enabled = false pauses it. The topic and its key must allow events.amazonaws.com."
  type = map(object({
    sns_topic_arn = string
    actions       = optional(set(string), ["ALERT", "BLOCK"])
    enabled       = optional(bool, true)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in keys(var.alerts) : can(regex("^[a-z][a-z0-9-]*$", key)) && length("${var.application}-${var.environment}-${var.name}-dns-firewall-${key}") <= 64])
    error_message = "alerts keys must start with a lowercase letter and have only lowercase letters, digits and -, and <application>-<environment>-<name>-dns-firewall-<key> must be at most 64 characters. Invalid keys: ${join(", ", [for key in keys(var.alerts) : key if !(can(regex("^[a-z][a-z0-9-]*$", key)) && length("${var.application}-${var.environment}-${var.name}-dns-firewall-${key}") <= 64)])}."
  }

  validation {
    condition     = alltrue([for alert in values(var.alerts) : try(can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}$", alert.sns_topic_arn)), false)])
    error_message = "alerts[*].sns_topic_arn must be the ARN of a standard SNS topic. EventBridge cannot send to a FIFO topic. Invalid keys: ${join(", ", [for key, alert in var.alerts : key if !try(can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}$", alert.sns_topic_arn)), false)])}."
  }

  validation {
    condition     = alltrue([for alert in values(var.alerts) : try(length(alert.actions) > 0 && length(setsubtract(alert.actions, ["ALERT", "BLOCK"])) == 0, alert == null)])
    error_message = "alerts[*].actions must have ALERT, BLOCK or both. DNS Firewall sends no event for ALLOW. Invalid keys: ${join(", ", [for key, alert in var.alerts : key if !try(length(alert.actions) > 0 && length(setsubtract(alert.actions, ["ALERT", "BLOCK"])) == 0, alert == null)])}."
  }

  validation {
    condition     = length(var.alerts) == 0 || length(var.rule_groups) + length(var.associations) > 0
    error_message = "alerts need a rule group or an association in this call: they cover only the rule groups of this call."
  }
}
