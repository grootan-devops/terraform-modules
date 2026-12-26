variable "application" {
  description = "First part of every name <application>-<environment>-<name>. Letters, digits, _ and -. A change makes no new resources, only new names and tags."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_-]+$", var.application))
    error_message = "application must be non-empty and have only letters, digits, _ and -. Got \"${var.application}\"."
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
  description = "Last part of every name <application>-<environment>-<name>. Letters, digits, _ and -."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_-]+$", var.name))
    error_message = "name must be non-empty and have only letters, digits, _ and -. Got \"${var.name}\"."
  }

  validation {
    condition     = length("${var.application}-${var.environment}-${var.name}") <= 52
    error_message = "<application>-<environment>-<name> must be at most 52 characters. Got ${length("${var.application}-${var.environment}-${var.name}")}."
  }
}

variable "tags" {
  description = "Additional tags. At most 46. The governance tags Application, Environment, Name and ManagedBy always win."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(var.tags) <= 46
    error_message = "tags allows at most 46 entries (AWS takes 50 and the module adds 4). Got ${length(var.tags)}."
  }

  validation {
    condition     = length([for key, value in var.tags : key if startswith(lower(key), "aws:") || length(key) > 128 || try(length(value) > 256, true)]) == 0
    error_message = "tags keys must be 1 to 128 characters and must not start with aws:, and values at most 256 characters. Invalid keys: ${join(", ", [for key, value in var.tags : key if startswith(lower(key), "aws:") || length(key) > 128 || try(length(value) > 256, true)])}."
  }
}

variable "endpoints" {
  description = "Resolver endpoints between your VPC and your data centre, by a label. direction: INBOUND lets your data centre ask for names of AWS, OUTBOUND sends queries of rules to your DNS servers, INBOUND_DELEGATION lets your DNS servers hand a subdomain to a private zone. subnet_ids: 2 to 10 subnets of one VPC in different zones, from network/vpc; each is one network interface, paid by the hour. security_group_ids from network/security-group; a change makes a new endpoint. ip_type IPV4, IPV6 or DUALSTACK. protocols Do53, DoH, or DoH-FIPS (only INBOUND). fixed_ips: your own addresses, in the order of subnet_ids. address_metrics and target_metrics (only OUTBOUND) add paid metrics."
  type = map(object({
    direction          = string
    subnet_ids         = list(string)
    security_group_ids = set(string)
    ip_type            = optional(string, "IPV4")
    protocols          = optional(set(string), ["Do53"])
    address_metrics    = optional(bool, false)
    target_metrics     = optional(bool, false)
    fixed_ips = optional(list(object({
      ip   = optional(string, null)
      ipv6 = optional(string, null)
    })), [])
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length([for key, value in var.endpoints : key if !can(regex("^[a-z][a-z0-9-]*$", key)) || length("${var.application}-${var.environment}-${var.name}-${key}") > 64]) == 0
    error_message = "endpoints keys must start with a lowercase letter and have only lowercase letters, digits and -, and <application>-<environment>-<name>-<key> at most 64 characters. Invalid keys: ${join(", ", [for key, value in var.endpoints : key if !can(regex("^[a-z][a-z0-9-]*$", key)) || length("${var.application}-${var.environment}-${var.name}-${key}") > 64])}."
  }

  validation {
    condition     = length([for key, value in var.endpoints : key if !contains(["INBOUND", "OUTBOUND", "INBOUND_DELEGATION"], value.direction)]) == 0
    error_message = "endpoints[*].direction must be INBOUND, OUTBOUND or INBOUND_DELEGATION. Invalid keys: ${join(", ", [for key, value in var.endpoints : key if !contains(["INBOUND", "OUTBOUND", "INBOUND_DELEGATION"], value.direction)])}."
  }

  validation {
    condition     = length([for key, value in var.endpoints : key if length(value.subnet_ids) < 2 || length(value.subnet_ids) > 10]) == 0
    error_message = "endpoints[*].subnet_ids needs 2 to 10 subnets. AWS allows 6 until you ask for more. Invalid keys: ${join(", ", [for key, value in var.endpoints : key if length(value.subnet_ids) < 2 || length(value.subnet_ids) > 10])}."
  }

  validation {
    condition     = length([for key, value in var.endpoints : key if length(value.fixed_ips) == 0 && length(distinct(value.subnet_ids)) != length(value.subnet_ids)]) == 0
    error_message = "endpoints[*].subnet_ids can name a subnet twice only with fixed_ips. Invalid keys: ${join(", ", [for key, value in var.endpoints : key if length(value.fixed_ips) == 0 && length(distinct(value.subnet_ids)) != length(value.subnet_ids)])}."
  }

  validation {
    condition     = length([for key, value in var.endpoints : key if length([for id in value.subnet_ids : id if !can(regex("^subnet-[0-9a-f]{8,17}$", id))]) > 0]) == 0
    error_message = "endpoints[*].subnet_ids must be subnet IDs, subnet-... Invalid keys: ${join(", ", [for key, value in var.endpoints : key if length([for id in value.subnet_ids : id if !can(regex("^subnet-[0-9a-f]{8,17}$", id))]) > 0])}."
  }

  validation {
    condition     = length([for key, value in var.endpoints : key if length(value.security_group_ids) == 0 || length([for id in value.security_group_ids : id if !can(regex("^sg-[0-9a-f]{8,17}$", id))]) > 0]) == 0
    error_message = "endpoints[*].security_group_ids needs at least one security group ID, sg-... Invalid keys: ${join(", ", [for key, value in var.endpoints : key if length(value.security_group_ids) == 0 || length([for id in value.security_group_ids : id if !can(regex("^sg-[0-9a-f]{8,17}$", id))]) > 0])}."
  }

  validation {
    condition     = length([for key, value in var.endpoints : key if !contains(["IPV4", "IPV6", "DUALSTACK"], value.ip_type)]) == 0
    error_message = "endpoints[*].ip_type must be IPV4, IPV6 or DUALSTACK. Invalid keys: ${join(", ", [for key, value in var.endpoints : key if !contains(["IPV4", "IPV6", "DUALSTACK"], value.ip_type)])}."
  }

  validation {
    condition     = length([for key, value in var.endpoints : key if length(value.protocols) == 0 || length(setsubtract(value.protocols, value.direction == "INBOUND" ? ["Do53", "DoH", "DoH-FIPS"] : value.direction == "OUTBOUND" ? ["Do53", "DoH"] : ["Do53"])) > 0 || length(setintersection(value.protocols, ["DoH", "DoH-FIPS"])) == 2]) == 0
    error_message = "endpoints[*].protocols must be Do53, DoH or both. INBOUND also takes DoH-FIPS in place of DoH, and INBOUND_DELEGATION only Do53. Invalid keys: ${join(", ", [for key, value in var.endpoints : key if length(value.protocols) == 0 || length(setsubtract(value.protocols, value.direction == "INBOUND" ? ["Do53", "DoH", "DoH-FIPS"] : value.direction == "OUTBOUND" ? ["Do53", "DoH"] : ["Do53"])) > 0 || length(setintersection(value.protocols, ["DoH", "DoH-FIPS"])) == 2])}."
  }

  validation {
    condition     = length([for key, value in var.endpoints : key if value.target_metrics && value.direction != "OUTBOUND"]) == 0
    error_message = "endpoints[*].target_metrics works only with OUTBOUND. Invalid keys: ${join(", ", [for key, value in var.endpoints : key if value.target_metrics && value.direction != "OUTBOUND"])}."
  }

  validation {
    condition     = length([for key, value in var.endpoints : key if length(value.fixed_ips) > 0 && length(value.fixed_ips) != length(value.subnet_ids) || length([for address in value.fixed_ips : address if(address.ip == null) != (value.ip_type == "IPV6") || (address.ipv6 == null) != (value.ip_type == "IPV4")]) > 0]) == 0
    error_message = "endpoints[*].fixed_ips needs one entry for each subnet: ip with IPV4, ipv6 with IPV6, and both with DUALSTACK. Invalid keys: ${join(", ", [for key, value in var.endpoints : key if length(value.fixed_ips) > 0 && length(value.fixed_ips) != length(value.subnet_ids) || length([for address in value.fixed_ips : address if(address.ip == null) != (value.ip_type == "IPV6") || (address.ipv6 == null) != (value.ip_type == "IPV4")]) > 0])}."
  }

  validation {
    condition     = length([for key, value in var.endpoints : key if length([for address in value.fixed_ips : address if address.ip != null && !can(cidrhost("${address.ip}/32", 0)) || address.ipv6 != null && !can(cidrhost("${address.ipv6}/128", 0))]) > 0]) == 0
    error_message = "endpoints[*].fixed_ips must be valid IPv4 and IPv6 addresses. Invalid keys: ${join(", ", [for key, value in var.endpoints : key if length([for address in value.fixed_ips : address if address.ip != null && !can(cidrhost("${address.ip}/32", 0)) || address.ipv6 != null && !can(cidrhost("${address.ipv6}/128", 0))]) > 0])}."
  }
}

variable "rules" {
  description = "Where the queries of your VPCs go, by a label. FORWARD (default) sends a domain and everything below it to targets, through endpoint, a key of endpoints, or endpoint_id of another call. SYSTEM lets the VPC answer a subdomain itself again. targets are your DNS servers: ip or ipv6, port (53, or 443 with DoH) and protocol Do53 or DoH. vpc_ids are the VPCs of this account that use the rule, by a label. A dot as the domain_name is every domain."
  type = map(object({
    domain_name = string
    type        = optional(string, "FORWARD")
    endpoint    = optional(string, null)
    endpoint_id = optional(string, null)
    vpc_ids     = optional(map(string), {})
    targets = optional(list(object({
      ip       = optional(string, null)
      ipv6     = optional(string, null)
      port     = optional(number, null)
      protocol = optional(string, "Do53")
    })), [])
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length([for key, value in var.rules : key if !can(regex("^[a-z][a-z0-9-]*$", key)) || length("${var.application}-${var.environment}-${var.name}-${key}") > 64]) == 0
    error_message = "rules keys must start with a lowercase letter and have only lowercase letters, digits and -, and <application>-<environment>-<name>-<key> at most 64 characters. Invalid keys: ${join(", ", [for key, value in var.rules : key if !can(regex("^[a-z][a-z0-9-]*$", key)) || length("${var.application}-${var.environment}-${var.name}-${key}") > 64])}."
  }

  validation {
    condition     = length([for key, value in var.rules : key if !can(regex("^(\\.|([A-Za-z0-9_-]{1,63}\\.)*[A-Za-z0-9_-]{1,63}\\.?)$", value.domain_name)) || length(value.domain_name) > 256]) == 0
    error_message = "rules[*].domain_name must be a domain such as corp.example.com, or a single dot for every domain. Invalid keys: ${join(", ", [for key, value in var.rules : key if !can(regex("^(\\.|([A-Za-z0-9_-]{1,63}\\.)*[A-Za-z0-9_-]{1,63}\\.?)$", value.domain_name)) || length(value.domain_name) > 256])}."
  }

  validation {
    condition     = length([for key, value in var.rules : key if !contains(["FORWARD", "SYSTEM"], value.type)]) == 0
    error_message = "rules[*].type must be FORWARD or SYSTEM. AWS makes RECURSIVE rules itself, and the provider cannot make DELEGATE rules. Invalid keys: ${join(", ", [for key, value in var.rules : key if !contains(["FORWARD", "SYSTEM"], value.type)])}."
  }

  validation {
    condition     = length([for key, value in var.rules : key if value.type == "FORWARD" ? (value.endpoint != null) == (value.endpoint_id != null) || length(value.targets) == 0 || length(value.targets) > 6 : value.endpoint != null || value.endpoint_id != null || length(value.targets) > 0]) == 0
    error_message = "rules with FORWARD need exactly one of endpoint and endpoint_id, and 1 to 6 targets. Rules with SYSTEM take none of them. Invalid keys: ${join(", ", [for key, value in var.rules : key if value.type == "FORWARD" ? (value.endpoint != null) == (value.endpoint_id != null) || length(value.targets) == 0 || length(value.targets) > 6 : value.endpoint != null || value.endpoint_id != null || length(value.targets) > 0])}."
  }

  validation {
    condition     = length([for key, value in var.rules : key if !try(value.endpoint == null ? true : var.endpoints[value.endpoint].direction == "OUTBOUND", false)]) == 0
    error_message = "rules[*].endpoint must be a key of endpoints with direction OUTBOUND. Invalid keys: ${join(", ", [for key, value in var.rules : key if !try(value.endpoint == null ? true : var.endpoints[value.endpoint].direction == "OUTBOUND", false)])}."
  }

  validation {
    condition     = length([for key, value in var.rules : key if !try(value.endpoint_id == null ? true : can(regex("^rslvr-out-[0-9a-z]+$", value.endpoint_id)), false)]) == 0
    error_message = "rules[*].endpoint_id must be the ID of an outbound endpoint, rslvr-out-... Invalid keys: ${join(", ", [for key, value in var.rules : key if !try(value.endpoint_id == null ? true : can(regex("^rslvr-out-[0-9a-z]+$", value.endpoint_id)), false)])}."
  }

  validation {
    condition     = length([for key, value in var.rules : key if length([for target in value.targets : target if(target.ip != null) == (target.ipv6 != null) || !contains(["Do53", "DoH"], target.protocol) || !try(target.port == null ? true : target.port >= 1 && target.port <= 65535, false)]) > 0]) == 0
    error_message = "rules[*].targets need exactly one of ip and ipv6, protocol Do53 or DoH, and a port from 1 to 65535. Invalid keys: ${join(", ", [for key, value in var.rules : key if length([for target in value.targets : target if(target.ip != null) == (target.ipv6 != null) || !contains(["Do53", "DoH"], target.protocol) || !try(target.port == null ? true : target.port >= 1 && target.port <= 65535, false)]) > 0])}."
  }

  validation {
    condition     = length([for key, value in var.rules : key if length([for target in value.targets : target if !can(cidrhost(target.ip != null ? "${target.ip}/32" : "${target.ipv6}/128", 0))]) > 0]) == 0
    error_message = "rules[*].targets must have valid addresses, not names. Invalid keys: ${join(", ", [for key, value in var.rules : key if length([for target in value.targets : target if !can(cidrhost(target.ip != null ? "${target.ip}/32" : "${target.ipv6}/128", 0))]) > 0])}."
  }

  validation {
    condition     = length([for key, value in var.rules : key if !try(value.endpoint == null ? true : length([for target in value.targets : target if !contains(var.endpoints[value.endpoint].protocols, target.protocol)]) == 0, true)]) == 0
    error_message = "rules[*].targets use a protocol that the endpoint does not have in protocols. Invalid keys: ${join(", ", [for key, value in var.rules : key if !try(value.endpoint == null ? true : length([for target in value.targets : target if !contains(var.endpoints[value.endpoint].protocols, target.protocol)]) == 0, true)])}."
  }

  validation {
    condition     = length([for key, value in var.rules : key if length([for id in values(value.vpc_ids) : id if !can(regex("^vpc-[0-9a-f]{8,17}$", id))]) > 0 || length(distinct(values(value.vpc_ids))) != length(value.vpc_ids)]) == 0
    error_message = "rules[*].vpc_ids must be VPC IDs, vpc-..., each only once. Invalid keys: ${join(", ", [for key, value in var.rules : key if length([for id in values(value.vpc_ids) : id if !can(regex("^vpc-[0-9a-f]{8,17}$", id))]) > 0 || length(distinct(values(value.vpc_ids))) != length(value.vpc_ids)])}."
  }

  validation {
    condition     = length([for key, value in var.rules : key if length([for vpc in keys(value.vpc_ids) : vpc if !can(regex("^[a-z0-9][a-z0-9-]*$", vpc)) || length("${var.application}-${var.environment}-${var.name}-${key}-${vpc}") > 64]) > 0]) == 0
    error_message = "rules[*].vpc_ids labels must have only lowercase letters, digits and -, and <application>-<environment>-<name>-<rule>-<label> at most 64 characters. Invalid keys: ${join(", ", [for key, value in var.rules : key if length([for vpc in keys(value.vpc_ids) : vpc if !can(regex("^[a-z0-9][a-z0-9-]*$", vpc)) || length("${var.application}-${var.environment}-${var.name}-${key}-${vpc}") > 64]) > 0])}."
  }
}

variable "shared_rules" {
  description = "Rules that another account shared with this one through security/ram, by a label: rule_id, and vpc_ids, the VPCs of this account that use it, by a label."
  type = map(object({
    rule_id = string
    vpc_ids = map(string)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length([for key, value in var.shared_rules : key if !can(regex("^[a-z][a-z0-9-]*$", key)) || contains(keys(var.rules), key)]) == 0
    error_message = "shared_rules keys must start with a lowercase letter, have only lowercase letters, digits and -, and not be a key of rules. Invalid keys: ${join(", ", [for key, value in var.shared_rules : key if !can(regex("^[a-z][a-z0-9-]*$", key)) || contains(keys(var.rules), key)])}."
  }

  validation {
    condition     = length([for key, value in var.shared_rules : key if !can(regex("^rslvr-(rr|autodefined-rr)-[0-9a-z-]+$", value.rule_id))]) == 0
    error_message = "shared_rules[*].rule_id must be the ID of a rule, rslvr-rr-..., not its ARN. Invalid keys: ${join(", ", [for key, value in var.shared_rules : key if !can(regex("^rslvr-(rr|autodefined-rr)-[0-9a-z-]+$", value.rule_id))])}."
  }

  validation {
    condition     = length([for key, value in var.shared_rules : key if length([for id in values(value.vpc_ids) : id if !can(regex("^vpc-[0-9a-f]{8,17}$", id))]) > 0 || length(distinct(values(value.vpc_ids))) != length(value.vpc_ids) || length(value.vpc_ids) == 0]) == 0
    error_message = "shared_rules[*].vpc_ids needs VPC IDs, vpc-..., each only once. Invalid keys: ${join(", ", [for key, value in var.shared_rules : key if length([for id in values(value.vpc_ids) : id if !can(regex("^vpc-[0-9a-f]{8,17}$", id))]) > 0 || length(distinct(values(value.vpc_ids))) != length(value.vpc_ids) || length(value.vpc_ids) == 0])}."
  }

  validation {
    condition     = length([for key, value in var.shared_rules : key if length([for vpc in keys(value.vpc_ids) : vpc if !can(regex("^[a-z0-9][a-z0-9-]*$", vpc)) || length("${var.application}-${var.environment}-${var.name}-${key}-${vpc}") > 64]) > 0]) == 0
    error_message = "shared_rules[*].vpc_ids labels must have only lowercase letters, digits and -, and <application>-<environment>-<name>-<rule>-<label> at most 64 characters. Invalid keys: ${join(", ", [for key, value in var.shared_rules : key if length([for vpc in keys(value.vpc_ids) : vpc if !can(regex("^[a-z0-9][a-z0-9-]*$", vpc)) || length("${var.application}-${var.environment}-${var.name}-${key}-${vpc}") > 64]) > 0])}."
  }
}

variable "vpc_settings" {
  description = "DNS settings of a VPC, by a label. dnssec_validation = true checks the signatures of public domains and refuses a wrong answer. reverse_dns = false stops the automatic names for private addresses, for when your own DNS servers answer them; null leaves the setting alone. List a VPC in one call only."
  type = map(object({
    vpc_id            = string
    dnssec_validation = optional(bool, false)
    reverse_dns       = optional(bool, null)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length([for key, value in var.vpc_settings : key if !can(regex("^[a-z][a-z0-9-]*$", key)) || !can(regex("^vpc-[0-9a-f]{8,17}$", value.vpc_id))]) == 0
    error_message = "vpc_settings keys must start with a lowercase letter and have only lowercase letters, digits and -, and vpc_id must be a VPC ID, vpc-... Invalid keys: ${join(", ", [for key, value in var.vpc_settings : key if !can(regex("^[a-z][a-z0-9-]*$", key)) || !can(regex("^vpc-[0-9a-f]{8,17}$", value.vpc_id))])}."
  }

  validation {
    condition     = length(distinct([for settings in values(var.vpc_settings) : settings.vpc_id])) == length(var.vpc_settings)
    error_message = "vpc_settings can have one entry for each VPC. Two entries name the same vpc_id."
  }
}

variable "query_logs" {
  description = "Log of every DNS query of your VPCs, off by default: set create = true. vpc_ids are the VPCs to log, by a label. The log goes to a new log group with retention_in_days (3), or to destination, as { arn }: a bucket, a Firehose stream or a log group of yours."
  type = object({
    create            = optional(bool, false)
    vpc_ids           = optional(map(string), {})
    retention_in_days = optional(number, 3)
    destination       = optional(object({ arn = string }), null)
  })
  default  = {}
  nullable = false

  validation {
    condition     = length([for id in values(var.query_logs.vpc_ids) : id if !can(regex("^vpc-[0-9a-f]{8,17}$", id))]) == 0 && length(distinct(values(var.query_logs.vpc_ids))) == length(var.query_logs.vpc_ids)
    error_message = "query_logs.vpc_ids must be VPC IDs, vpc-..., each only once."
  }

  validation {
    condition     = contains([0, 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, 3653], var.query_logs.retention_in_days)
    error_message = "query_logs.retention_in_days must be 0 (never expire), 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288 or 3653. Got ${var.query_logs.retention_in_days}."
  }

  validation {
    condition     = var.query_logs.destination == null ? true : can(regex("^arn:aws[a-z-]*:(s3:::[a-z0-9][a-z0-9.-]+(/.*)?|logs:[a-z0-9-]+:[0-9]{12}:log-group:.+|firehose:[a-z0-9-]+:[0-9]{12}:deliverystream/.+)$", var.query_logs.destination.arn))
    error_message = "query_logs.destination.arn must be the ARN of an S3 bucket, a log group or a Firehose stream. Got \"${try(coalesce(var.query_logs.destination.arn, "null"), "null")}\"."
  }
}

variable "shared_query_logs" {
  description = "Query log configurations that another account shared with this one through security/ram, by a label: config_id, and vpc_ids, the VPCs of this account to log, by a label."
  type = map(object({
    config_id = string
    vpc_ids   = map(string)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length([for key, value in var.shared_query_logs : key if !can(regex("^[a-z][a-z0-9-]*$", key)) || key == "own" || !can(regex("^rqlc-[0-9a-z]+$", value.config_id))]) == 0
    error_message = "shared_query_logs keys must start with a lowercase letter, have only lowercase letters, digits and -, and not be own. config_id must be the ID of a configuration, rqlc-... Invalid keys: ${join(", ", [for key, value in var.shared_query_logs : key if !can(regex("^[a-z][a-z0-9-]*$", key)) || key == "own" || !can(regex("^rqlc-[0-9a-z]+$", value.config_id))])}."
  }

  validation {
    condition     = length([for key, value in var.shared_query_logs : key if length([for id in values(value.vpc_ids) : id if !can(regex("^vpc-[0-9a-f]{8,17}$", id))]) > 0 || length(distinct(values(value.vpc_ids))) != length(value.vpc_ids) || length(value.vpc_ids) == 0]) == 0
    error_message = "shared_query_logs[*].vpc_ids needs VPC IDs, vpc-..., each only once. Invalid keys: ${join(", ", [for key, value in var.shared_query_logs : key if length([for id in values(value.vpc_ids) : id if !can(regex("^vpc-[0-9a-f]{8,17}$", id))]) > 0 || length(distinct(values(value.vpc_ids))) != length(value.vpc_ids) || length(value.vpc_ids) == 0])}."
  }
}

variable "encryption" {
  description = "Encryption of the log group of query_logs: customer_key uses kms_key_arn, aws_key uses the key of AWS. Nothing else in this module takes a key."
  type        = string
  default     = "customer_key"
  nullable    = false

  validation {
    condition     = contains(["customer_key", "aws_key"], var.encryption)
    error_message = "encryption must be customer_key or aws_key. Got \"${var.encryption}\"."
  }
}

variable "kms_key_arn" {
  description = "ARN of your KMS key for the log group of query_logs. Needed only when the module makes the log group and encryption is customer_key. Its policy must allow CloudWatch Logs. Create it with security/kms."
  type        = string
  default     = null

  validation {
    condition     = var.kms_key_arn == null ? true : can(regex("^(arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/)(mrk-[0-9a-f]{32}|[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12})$", var.kms_key_arn))
    error_message = "kms_key_arn must be the ARN of a KMS key, not an alias. Got \"${coalesce(var.kms_key_arn, "null")}\"."
  }

  validation {
    condition     = !(var.query_logs.create && var.query_logs.destination == null) || (var.encryption == "customer_key") == (var.kms_key_arn != null)
    error_message = "kms_key_arn is needed with encryption customer_key, and must be left out with aws_key."
  }
}

variable "alarms" {
  description = "CloudWatch alarms for each endpoint, off by default: set create = true. Keys: <endpoint>_unhealthy_addresses (1), <endpoint>_healthy_addresses (fewer than its subnets) and <endpoint>_capacity (1 is 50 percent, 2 is 75 percent). disabled skips single keys, thresholds changes a default."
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
    error_message = "alarms.sns_topic_arn must be null or the ARN of an SNS topic. Got \"${coalesce(var.alarms.sns_topic_arn, "null")}\"."
  }

  validation {
    condition     = length(setsubtract(setunion(var.alarms.disabled, keys(var.alarms.thresholds)), local.alarm_keys)) == 0
    error_message = "alarms.disabled and alarms.thresholds have unknown keys: ${join(", ", setsubtract(setunion(var.alarms.disabled, keys(var.alarms.thresholds)), local.alarm_keys))}. Allowed: ${join(", ", local.alarm_keys)}."
  }

  validation {
    condition     = length([for key, value in var.alarms.thresholds : key if try(value <= 0, true)]) == 0
    error_message = "alarms.thresholds must be above 0. Invalid keys: ${join(", ", [for key, value in var.alarms.thresholds : key if try(value <= 0, true)])}."
  }
}
