variable "application" {
  description = "First part of every name <application>-<environment>-<name>. It starts with a letter and has only letters, digits, _ and -. **A change makes a new profile: all VPCs lose its DNS settings until the new one is there.**"
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z][A-Za-z0-9_-]*$", var.application))
    error_message = "application must start with a letter and have only letters, digits, _ and -. Got \"${var.application}\"."
  }
}

variable "environment" {
  description = "Environment label: sandbox, dev, test, qa, uat, staging, preprod or prod. No default depends on it. A change makes a new profile."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["sandbox", "dev", "test", "qa", "uat", "staging", "preprod", "prod"], var.environment)
    error_message = "environment must be sandbox, dev, test, qa, uat, staging, preprod or prod. Got \"${var.environment}\"."
  }
}

variable "name" {
  description = "Last part of every name <application>-<environment>-<name>. Letters, digits, _ and -. A change makes a new profile."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_-]+$", var.name))
    error_message = "name must be non-empty and have only letters, digits, _ and -. Got \"${var.name}\"."
  }

  validation {
    condition     = length("${var.application}-${var.environment}-${var.name}") <= 64
    error_message = "<application>-<environment>-<name> must be at most 64 characters. Got ${length("${var.application}-${var.environment}-${var.name}")}."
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

variable "existing_profile" {
  description = "Use a profile that exists, as { id = \"rp-...\" }: one that another account shares with security/ram, or one of another call. The module then makes no profile and only connects the VPCs. It can also add settings, when you own the profile or the share allows it. Null (default) makes a profile. **Changing between the two removes the VPCs from the old one.**"
  type        = object({ id = string })
  default     = null

  validation {
    condition     = var.existing_profile == null ? true : can(regex("^rp-[0-9a-z]+$", var.existing_profile.id))
    error_message = "existing_profile.id must be the ID of a profile, rp-..."
  }
}

variable "vpcs" {
  description = "VPCs that use the profile, by a label: { shop = module.vpc.id }. Up to 1,000. The settings work at once. A VPC may have only one profile through Terraform. Settings that a VPC has itself win over the same ones of the profile."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = alltrue([for id in values(var.vpcs) : can(regex("^vpc-[0-9a-f]{8,17}$", id))])
    error_message = "vpcs must be VPC IDs, vpc-... Got ${jsonencode(var.vpcs)}."
  }

  validation {
    condition     = length(distinct(values(var.vpcs))) == length(var.vpcs)
    error_message = "vpcs names the same VPC twice. Got ${jsonencode(var.vpcs)}."
  }
}

variable "private_zones" {
  description = "Private hosted zones that all VPCs can resolve, by a label, as ARNs: { corp = module.zone.arn } of network/route53/zone."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = alltrue([for arn in values(var.private_zones) : can(regex("^arn:aws[a-z-]*:route53:::hostedzone/[A-Z0-9]+$", arn))])
    error_message = "private_zones must be ARNs of private hosted zones, arn:aws:route53:::hostedzone/Z.... Got ${jsonencode(var.private_zones)}."
  }

  validation {
    condition     = length(distinct(values(var.private_zones))) == length(var.private_zones)
    error_message = "private_zones names the same ARN twice. Got ${jsonencode(var.private_zones)}."
  }
}

variable "resolver_rules" {
  description = "Resolver rules, such as forwarding to your data centre, by a label, as ARNs. rule_arns of network/route53/resolver fits directly."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = alltrue([for arn in values(var.resolver_rules) : can(regex("^arn:aws[a-z-]*:route53resolver:[a-z0-9-]+:[0-9]{12}:resolver-rule/rslvr-rr-[0-9a-z-]+$", arn))])
    error_message = "resolver_rules must be ARNs of Resolver rules, .../resolver-rule/rslvr-rr-.... Got ${jsonencode(var.resolver_rules)}."
  }

  validation {
    condition     = length(distinct(values(var.resolver_rules))) == length(var.resolver_rules)
    error_message = "resolver_rules names the same ARN twice. Got ${jsonencode(var.resolver_rules)}."
  }
}

variable "firewall_rule_groups" {
  description = "DNS Firewall rule groups that filter the queries, by a label: arn, from rule_group_arns of network/route53/dns-firewall, and priority from 100 to 9900, lowest first. At most 5. **A new priority takes the filter away for a moment**, because the provider cannot change it."
  type = map(object({
    arn      = string
    priority = number
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length(var.firewall_rule_groups) <= 5
    error_message = "firewall_rule_groups allows at most 5 groups in one profile. Got ${length(var.firewall_rule_groups)}."
  }

  validation {
    condition     = alltrue([for group in values(var.firewall_rule_groups) : can(regex("^arn:aws[a-z-]*:route53resolver:[a-z0-9-]+:[0-9]{12}:firewall-rule-group/rslvr-frg-[0-9a-z-]+$", group.arn))])
    error_message = "firewall_rule_groups[*].arn must be the ARN of a rule group, .../firewall-rule-group/rslvr-frg-... Got ${jsonencode({ for label, group in var.firewall_rule_groups : label => group.arn })}."
  }

  validation {
    condition     = alltrue([for group in values(var.firewall_rule_groups) : try(group.priority >= 100 && group.priority <= 9900 && floor(group.priority) == group.priority, false)])
    error_message = "firewall_rule_groups[*].priority must be a whole number from 100 to 9900. Got ${jsonencode({ for label, group in var.firewall_rule_groups : label => group.priority })}."
  }

  validation {
    condition     = length(distinct([for group in values(var.firewall_rule_groups) : group.priority])) == length(var.firewall_rule_groups) && length(distinct([for group in values(var.firewall_rule_groups) : group.arn])) == length(var.firewall_rule_groups)
    error_message = "firewall_rule_groups needs another priority and another arn for each entry."
  }
}

variable "vpc_endpoints" {
  description = "Interface endpoints that all VPCs find by their private DNS name, by a label, as ARNs. arns of network/vpc-endpoint fits, when it has only interface endpoints. The VPCs also need a network path to the endpoint, such as network/transit-gateway/hub."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = alltrue([for arn in values(var.vpc_endpoints) : can(regex("^arn:aws[a-z-]*:ec2:[a-z0-9-]+:[0-9]{12}:vpc-endpoint/vpce-[0-9a-f]+$", arn))])
    error_message = "vpc_endpoints must be ARNs of interface VPC endpoints, .../vpc-endpoint/vpce-.... Got ${jsonencode(var.vpc_endpoints)}."
  }

  validation {
    condition     = length(distinct(values(var.vpc_endpoints))) == length(var.vpc_endpoints)
    error_message = "vpc_endpoints names the same ARN twice. Got ${jsonencode(var.vpc_endpoints)}."
  }
}

variable "query_log_configs" {
  description = "Resolver query log configurations that log the queries of all VPCs, by a label, as ARNs: { all = module.resolver.query_log_config_arn } of network/route53/resolver. At most 2."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = alltrue([for arn in values(var.query_log_configs) : can(regex("^arn:aws[a-z-]*:route53resolver:[a-z0-9-]+:[0-9]{12}:resolver-query-log-config/rqlc-[0-9a-z-]+$", arn))])
    error_message = "query_log_configs must be ARNs of query log configurations, .../resolver-query-log-config/rqlc-.... Got ${jsonencode(var.query_log_configs)}."
  }

  validation {
    condition     = length(distinct(values(var.query_log_configs))) == length(var.query_log_configs)
    error_message = "query_log_configs names the same ARN twice. Got ${jsonencode(var.query_log_configs)}."
  }

  validation {
    condition     = length(var.query_log_configs) <= 2
    error_message = "query_log_configs allows at most 2 in one profile. Got ${length(var.query_log_configs)}."
  }
}
