variable "application" {
  description = "Application name. First part of every rendered name (<application>-<environment>-<name>). Letters, digits and hyphens, no leading or trailing hyphen."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-zA-Z0-9]([a-zA-Z0-9-]*[a-zA-Z0-9])?$", var.application))
    error_message = "application \"${var.application}\" is invalid. Allowed: letters, digits and hyphens, no leading or trailing hyphen (^[a-zA-Z0-9]([a-zA-Z0-9-]*[a-zA-Z0-9])?$). Underscores are not allowed because the value is part of the load balancer and target group names."
  }

  validation {
    condition     = !startswith("${var.application}-", "internal-")
    error_message = "application \"${var.application}\" renders a load balancer name that starts with \"internal-\", which Elastic Load Balancing rejects. Choose an application value other than \"internal\" or \"internal-*\"."
  }
}

variable "environment" {
  description = "Deployment environment label. One of dev, staging or prod. A label only: no default or check depends on it."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "environment \"${var.environment}\" is invalid. Allowed: dev, staging, prod."
  }
}

variable "name" {
  description = "Workload name. Last part of every rendered name (<application>-<environment>-<name>). Letters, digits and hyphens, no leading or trailing hyphen."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-zA-Z0-9]([a-zA-Z0-9-]*[a-zA-Z0-9])?$", var.name))
    error_message = "name \"${var.name}\" is invalid. Allowed: letters, digits and hyphens, no leading or trailing hyphen (^[a-zA-Z0-9]([a-zA-Z0-9-]*[a-zA-Z0-9])?$). Underscores are not allowed because the value is part of the load balancer and target group names."
  }
}

variable "tags" {
  description = "Extra tags for every taggable resource. Governance tags (Application, Environment, Name, ManagedBy) win on a key collision. At most 46 entries; keys must not start with the reserved aws: prefix."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(var.tags) <= 46
    error_message = "tags has ${length(var.tags)} entries. Allowed: at most 46, leaving room for the stack's default_tags under the AWS limit of 50."
  }

  validation {
    condition     = alltrue([for key in keys(var.tags) : !startswith(lower(key), "aws:")])
    error_message = "tags keys ${jsonencode([for key in keys(var.tags) : key if startswith(lower(key), "aws:")])} use the reserved aws: prefix. Allowed: keys that do not start with aws: in any casing."
  }
}

variable "network" {
  description = "Where the Gateway Load Balancer runs. vpc_id and subnet_ids (one subnet per Availability Zone, in vpc_id, owned by the caller account) are required. ip_address_type is ipv4 (default) or dualstack. A GWLB has no scheme and no security groups."
  type = object({
    vpc_id          = string
    subnet_ids      = list(string)
    ip_address_type = optional(string, "ipv4")
  })
  nullable = false

  validation {
    condition     = can(regex("^vpc-[0-9a-f]{8,17}$", var.network.vpc_id))
    error_message = "network.vpc_id \"${var.network.vpc_id}\" is invalid. Allowed: a VPC ID matching ^vpc-[0-9a-f]{8,17}$."
  }

  validation {
    condition     = length(var.network.subnet_ids) >= 1 && alltrue([for id in var.network.subnet_ids : can(regex("^subnet-[0-9a-f]{8,17}$", id))])
    error_message = "network.subnet_ids ${jsonencode(var.network.subnet_ids)} is invalid. Allowed: at least one subnet ID, each matching ^subnet-[0-9a-f]{8,17}$."
  }

  validation {
    condition     = length(distinct(var.network.subnet_ids)) == length(var.network.subnet_ids)
    error_message = "network.subnet_ids ${jsonencode(var.network.subnet_ids)} has duplicate entries. Allowed: each subnet ID once."
  }

  validation {
    condition     = contains(["ipv4", "dualstack"], var.network.ip_address_type)
    error_message = "network.ip_address_type \"${var.network.ip_address_type}\" is invalid. Allowed: ipv4, dualstack."
  }
}

variable "ha" {
  description = "High availability. multi_az (default true) requires at least two subnets in different Availability Zones. cross_zone_enabled (default false, the AWS default) sets enable_cross_zone_load_balancing."
  type = object({
    multi_az           = optional(bool, true)
    cross_zone_enabled = optional(bool, false)
  })
  default  = {}
  nullable = false

  validation {
    condition     = !var.ha.multi_az || length(var.network.subnet_ids) >= 2
    error_message = "ha.multi_az is true but network.subnet_ids has ${length(var.network.subnet_ids)} subnet. Allowed: at least 2 subnets in different Availability Zones, or set ha.multi_az = false."
  }
}

variable "load_balancer" {
  description = "Load balancer settings. deletion_protection_enabled defaults to true; set it to false before a planned destroy or replacement."
  type = object({
    deletion_protection_enabled = optional(bool, true)
  })
  default  = {}
  nullable = false
}

variable "target_groups" {
  description = "GENEVE target groups keyed by a stable key (^[a-z][a-z0-9_]{0,30}$). At least one. Protocol GENEVE and port 6081 are fixed. Health check defaults are the AWS GENEVE defaults (TCP, port 80, interval 10, timeout 5, thresholds 5 and 2); path (\"/\") and matcher (\"200-399\") apply only with HTTP or HTTPS. stickiness null means 5-tuple."
  type = map(object({
    target_type          = optional(string, "instance")
    deregistration_delay = optional(number, 300)
    target_failover      = optional(string, "no_rebalance")
    stickiness = optional(object({
      type = string
    }))
    health_check = optional(object({
      protocol            = optional(string, "TCP")
      port                = optional(number, 80)
      path                = optional(string)
      matcher             = optional(string)
      interval            = optional(number, 10)
      timeout             = optional(number, 5)
      healthy_threshold   = optional(number, 5)
      unhealthy_threshold = optional(number, 2)
    }), {})
  }))
  nullable = false

  validation {
    condition     = length(var.target_groups) >= 1
    error_message = "target_groups is empty. Allowed: at least one target group."
  }

  validation {
    condition     = alltrue([for key in keys(var.target_groups) : can(regex("^[a-z][a-z0-9_]{0,30}$", key))])
    error_message = "target_groups keys ${jsonencode([for key in keys(var.target_groups) : key if !can(regex("^[a-z][a-z0-9_]{0,30}$", key))])} are invalid. Allowed: ^[a-z][a-z0-9_]{0,30}$."
  }

  validation {
    condition     = alltrue([for tg in values(var.target_groups) : contains(["instance", "ip"], tg.target_type)])
    error_message = "target_groups target_type values ${jsonencode({ for key, tg in var.target_groups : key => tg.target_type if !contains(["instance", "ip"], tg.target_type) })} are invalid. Allowed: instance, ip."
  }

  validation {
    condition     = alltrue([for tg in values(var.target_groups) : tg.deregistration_delay >= 0 && tg.deregistration_delay <= 3600 && floor(tg.deregistration_delay) == tg.deregistration_delay])
    error_message = "target_groups deregistration_delay values ${jsonencode({ for key, tg in var.target_groups : key => tg.deregistration_delay if !(tg.deregistration_delay >= 0 && tg.deregistration_delay <= 3600 && floor(tg.deregistration_delay) == tg.deregistration_delay) })} are invalid. Allowed: whole seconds from 0 to 3600."
  }

  validation {
    condition     = alltrue([for tg in values(var.target_groups) : contains(["rebalance", "no_rebalance"], tg.target_failover)])
    error_message = "target_groups target_failover values ${jsonencode({ for key, tg in var.target_groups : key => tg.target_failover if !contains(["rebalance", "no_rebalance"], tg.target_failover) })} are invalid. Allowed: rebalance, no_rebalance."
  }

  validation {
    condition     = alltrue([for tg in values(var.target_groups) : tg.stickiness == null ? true : contains(["source_ip_dest_ip", "source_ip_dest_ip_proto"], tg.stickiness.type)])
    error_message = "target_groups stickiness types ${jsonencode({ for key, tg in var.target_groups : key => tg.stickiness.type if tg.stickiness != null ? !contains(["source_ip_dest_ip", "source_ip_dest_ip_proto"], tg.stickiness.type) : false })} are invalid. Allowed: source_ip_dest_ip (2-tuple), source_ip_dest_ip_proto (3-tuple), or stickiness = null (5-tuple)."
  }

  validation {
    condition     = alltrue([for tg in values(var.target_groups) : contains(["TCP", "HTTP", "HTTPS"], tg.health_check.protocol)])
    error_message = "target_groups health_check.protocol values ${jsonencode({ for key, tg in var.target_groups : key => tg.health_check.protocol if !contains(["TCP", "HTTP", "HTTPS"], tg.health_check.protocol) })} are invalid. Allowed: TCP, HTTP, HTTPS."
  }

  validation {
    condition     = alltrue([for tg in values(var.target_groups) : tg.health_check.port >= 1 && tg.health_check.port <= 65535 && floor(tg.health_check.port) == tg.health_check.port])
    error_message = "target_groups health_check.port values ${jsonencode({ for key, tg in var.target_groups : key => tg.health_check.port if !(tg.health_check.port >= 1 && tg.health_check.port <= 65535 && floor(tg.health_check.port) == tg.health_check.port) })} are invalid. Allowed: whole numbers from 1 to 65535."
  }

  validation {
    condition     = alltrue([for tg in values(var.target_groups) : tg.health_check.interval >= 5 && tg.health_check.interval <= 300 && floor(tg.health_check.interval) == tg.health_check.interval])
    error_message = "target_groups health_check.interval values ${jsonencode({ for key, tg in var.target_groups : key => tg.health_check.interval if !(tg.health_check.interval >= 5 && tg.health_check.interval <= 300 && floor(tg.health_check.interval) == tg.health_check.interval) })} are invalid. Allowed: whole seconds from 5 to 300."
  }

  validation {
    condition     = alltrue([for tg in values(var.target_groups) : tg.health_check.timeout >= 2 && tg.health_check.timeout <= 120 && floor(tg.health_check.timeout) == tg.health_check.timeout])
    error_message = "target_groups health_check.timeout values ${jsonencode({ for key, tg in var.target_groups : key => tg.health_check.timeout if !(tg.health_check.timeout >= 2 && tg.health_check.timeout <= 120 && floor(tg.health_check.timeout) == tg.health_check.timeout) })} are invalid. Allowed: whole seconds from 2 to 120."
  }

  validation {
    condition     = alltrue([for tg in values(var.target_groups) : tg.health_check.interval >= tg.health_check.timeout])
    error_message = "target_groups health checks ${jsonencode({ for key, tg in var.target_groups : key => { interval = tg.health_check.interval, timeout = tg.health_check.timeout } if tg.health_check.interval < tg.health_check.timeout })} have interval below timeout. Allowed: interval >= timeout."
  }

  validation {
    condition = alltrue([for tg in values(var.target_groups) : alltrue([
      for value in [tg.health_check.healthy_threshold, tg.health_check.unhealthy_threshold] : value >= 2 && value <= 10 && floor(value) == value
    ])])
    error_message = "target_groups health check thresholds ${jsonencode({ for key, tg in var.target_groups : key => { healthy_threshold = tg.health_check.healthy_threshold, unhealthy_threshold = tg.health_check.unhealthy_threshold } })} are invalid. Allowed: healthy_threshold and unhealthy_threshold are whole numbers from 2 to 10."
  }

  validation {
    condition     = alltrue([for tg in values(var.target_groups) : contains(["HTTP", "HTTPS"], tg.health_check.protocol) || (tg.health_check.path == null && tg.health_check.matcher == null)])
    error_message = "target_groups ${jsonencode([for key, tg in var.target_groups : key if !(contains(["HTTP", "HTTPS"], tg.health_check.protocol) || (tg.health_check.path == null && tg.health_check.matcher == null))])} set health_check.path or health_check.matcher with protocol TCP. Allowed: path and matcher only with HTTP or HTTPS."
  }

  validation {
    condition     = alltrue([for tg in values(var.target_groups) : tg.health_check.path == null ? true : (startswith(tg.health_check.path, "/") && length(tg.health_check.path) <= 1024)])
    error_message = "target_groups health_check.path values ${jsonencode({ for key, tg in var.target_groups : key => tg.health_check.path if tg.health_check.path != null ? !(startswith(tg.health_check.path, "/") && length(tg.health_check.path) <= 1024) : false })} are invalid. Allowed: a path that starts with / and has at most 1024 characters."
  }

  validation {
    condition = alltrue([for tg in values(var.target_groups) : tg.health_check.matcher == null ? true : alltrue([
      for part in split(",", tg.health_check.matcher) : can(regex("^[0-9]{3}(-[0-9]{3})?$", part)) ? (
        alltrue([for code in split("-", part) : tonumber(code) >= 200 && tonumber(code) <= 399]) &&
        tonumber(split("-", part)[0]) <= tonumber(split("-", part)[length(split("-", part)) - 1])
      ) : false
    ])])
    error_message = "target_groups health_check.matcher values ${jsonencode({ for key, tg in var.target_groups : key => tg.health_check.matcher if tg.health_check.matcher != null })} include an invalid entry. Allowed: HTTP codes or ranges inside 200-399, comma separated, for example \"200\", \"200,202\" or \"200-299\"."
  }
}

variable "listener" {
  description = "The single GWLB listener (AWS allows one per GWLB). Always created. target_group is a key of target_groups. tcp_idle_timeout_seconds is 60 to 6000, or null for the AWS default of 350; it must stay null when that target group sets stickiness. No protocol or port: a GWLB listener has none."
  type = object({
    target_group             = string
    tcp_idle_timeout_seconds = optional(number)
  })
  nullable = false

  validation {
    condition     = contains(keys(var.target_groups), var.listener.target_group)
    error_message = "listener.target_group \"${var.listener.target_group}\" is not a key of target_groups. Allowed: ${jsonencode(keys(var.target_groups))}."
  }

  validation {
    condition     = var.listener.tcp_idle_timeout_seconds == null ? true : (var.listener.tcp_idle_timeout_seconds >= 60 && var.listener.tcp_idle_timeout_seconds <= 6000 && floor(var.listener.tcp_idle_timeout_seconds) == var.listener.tcp_idle_timeout_seconds)
    error_message = "listener.tcp_idle_timeout_seconds ${coalesce(var.listener.tcp_idle_timeout_seconds, 0)} is invalid. Allowed: whole seconds from 60 to 6000, or null for the AWS default of 350."
  }

  validation {
    condition     = var.listener.tcp_idle_timeout_seconds == null || try(var.target_groups[var.listener.target_group].stickiness, null) == null
    error_message = "listener.tcp_idle_timeout_seconds is set while target group \"${var.listener.target_group}\" uses ${jsonencode(try(var.target_groups[var.listener.target_group].stickiness.type, null))} stickiness. Allowed: null with 2-tuple or 3-tuple stickiness (AWS keeps the default idle timeout), or set stickiness = null."
  }
}

variable "attachments" {
  description = "Static target registrations keyed by a stable key (^[a-z][a-z0-9_]{0,63}$). target_group is a key of target_groups. target_id is an instance ID for instance groups, or, for ip groups, an IPv4 address inside one of the VPC's IPv4 CIDR blocks or a private range (RFC 1918 or RFC 6598). availability_zone only with ip groups. Leave empty for Auto Scaling appliances and pass target_group_arns to the Auto Scaling group."
  type = map(object({
    target_group      = string
    target_id         = string
    availability_zone = optional(string)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in keys(var.attachments) : can(regex("^[a-z][a-z0-9_]{0,63}$", key))])
    error_message = "attachments keys ${jsonencode([for key in keys(var.attachments) : key if !can(regex("^[a-z][a-z0-9_]{0,63}$", key))])} are invalid. Allowed: ^[a-z][a-z0-9_]{0,63}$."
  }

  validation {
    condition     = alltrue([for attachment in values(var.attachments) : contains(keys(var.target_groups), attachment.target_group)])
    error_message = "attachments ${jsonencode({ for key, attachment in var.attachments : key => attachment.target_group if !contains(keys(var.target_groups), attachment.target_group) })} name target groups that do not exist. Allowed: ${jsonencode(keys(var.target_groups))}."
  }

  # An ip target is a dotted-quad IPv4 address inside one of local.ip_target_cidrs (the VPC's IPv4
  # CIDR blocks, RFC 1918 and RFC 6598). The address is inside a CIDR when masking it with the CIDR's
  # prefix length gives the CIDR's network address.
  validation {
    condition = alltrue([for attachment in values(var.attachments) : !contains(keys(var.target_groups), attachment.target_group) ? true : (
      var.target_groups[attachment.target_group].target_type == "instance" ?
      can(regex("^i-[0-9a-f]{8,17}$", attachment.target_id)) :
      (
        can(regex("^((25[0-5]|2[0-4][0-9]|1[0-9]{2}|[1-9]?[0-9])\\.){3}(25[0-5]|2[0-4][0-9]|1[0-9]{2}|[1-9]?[0-9])$", attachment.target_id)) &&
        anytrue([for cidr in local.ip_target_cidrs : try(cidrhost("${attachment.target_id}/${split("/", cidr)[1]}", 0) == cidrhost(cidr, 0), false)])
      )
    )])
    error_message = "attachments target_id values ${jsonencode({ for key, attachment in var.attachments : key => { target_group = attachment.target_group, target_id = attachment.target_id } })} include an invalid entry. Allowed: an instance ID (^i-[0-9a-f]{8,17}$) for instance target groups; for ip target groups an IPv4 address inside the VPC ${var.network.vpc_id} or a private range, that is inside one of ${jsonencode(local.ip_target_cidrs)}."
  }

  validation {
    condition = alltrue([for attachment in values(var.attachments) : attachment.availability_zone == null ? true : (
      !contains(keys(var.target_groups), attachment.target_group) ? true : var.target_groups[attachment.target_group].target_type == "ip"
    )])
    error_message = "attachments ${jsonencode([for key, attachment in var.attachments : key if attachment.availability_zone != null])} set availability_zone. Allowed: availability_zone only on attachments to ip target groups."
  }
}

variable "endpoint_service" {
  description = "VPC endpoint service in front of the GWLB, so consumer VPCs can create Gateway Load Balancer endpoints. create defaults to true. acceptance_required defaults to true. allowed_principals maps a stable label to an IAM principal ARN (account root, role or user); \"*\" is rejected. supported_ip_address_types is null (AWS default) or a set of ipv4 and ipv6; ipv6 needs network.ip_address_type = dualstack."
  type = object({
    create                     = optional(bool, true)
    acceptance_required        = optional(bool, true)
    allowed_principals         = optional(map(string), {})
    supported_ip_address_types = optional(set(string))
  })
  default  = {}
  nullable = false

  # "*" has its own rule and message. The ARN rule below skips "*", so this is the only check that
  # rejects it (the unit test reject_wildcard_principal fails if this rule is removed).
  validation {
    condition     = !contains(values(var.endpoint_service.allowed_principals), "*")
    error_message = "endpoint_service.allowed_principals ${jsonencode([for label, arn in var.endpoint_service.allowed_principals : label if arn == "*"])} use the wildcard principal \"*\". With auto-accept that makes the GWLB endpoint service public. Allowed: explicit IAM principal ARNs."
  }

  validation {
    condition     = alltrue([for arn in values(var.endpoint_service.allowed_principals) : arn == "*" || can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:(root|user/.+|role/.+)$", arn))])
    error_message = "endpoint_service.allowed_principals values ${jsonencode({ for label, arn in var.endpoint_service.allowed_principals : label => arn if !(arn == "*" || can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:(root|user/.+|role/.+)$", arn))) })} are invalid. Allowed: ^arn:aws[a-z-]*:iam::[0-9]{12}:(root|user/.+|role/.+)$."
  }

  validation {
    condition     = var.endpoint_service.create || length(var.endpoint_service.allowed_principals) == 0
    error_message = "endpoint_service.allowed_principals has ${length(var.endpoint_service.allowed_principals)} entries while endpoint_service.create is false. Allowed: an empty map when the endpoint service is not created."
  }

  validation {
    condition     = var.endpoint_service.supported_ip_address_types == null ? true : (length(var.endpoint_service.supported_ip_address_types) >= 1 && length(setsubtract(var.endpoint_service.supported_ip_address_types, ["ipv4", "ipv6"])) == 0)
    error_message = "endpoint_service.supported_ip_address_types ${jsonencode(var.endpoint_service.supported_ip_address_types)} is invalid. Allowed: null, or a non-empty set of ipv4 and ipv6."
  }

  validation {
    condition     = var.endpoint_service.supported_ip_address_types == null ? true : (!contains(var.endpoint_service.supported_ip_address_types, "ipv6") || var.network.ip_address_type == "dualstack")
    error_message = "endpoint_service.supported_ip_address_types includes ipv6 while network.ip_address_type is \"${var.network.ip_address_type}\". Allowed: ipv6 only with network.ip_address_type = \"dualstack\"."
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
    condition     = var.alarms.sns_topic_arn == null ? true : can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}(\\.fifo)?$", var.alarms.sns_topic_arn))
    error_message = "alarms.sns_topic_arn \"${coalesce(var.alarms.sns_topic_arn, "null")}\" is invalid. Allowed: null or an SNS topic ARN (^arn:aws[a-z-]*:sns:<region>:<account>:<topic>$)."
  }

  validation {
    condition     = length(setsubtract(keys(var.alarms.thresholds), local.alarm_keys)) == 0
    error_message = "alarms.thresholds keys ${jsonencode(setsubtract(keys(var.alarms.thresholds), local.alarm_keys))} are unknown. Allowed: ${jsonencode(local.alarm_keys)}."
  }

  validation {
    condition     = length(setsubtract(var.alarms.disabled, local.alarm_keys)) == 0
    error_message = "alarms.disabled keys ${jsonencode(setsubtract(var.alarms.disabled, local.alarm_keys))} are unknown. Allowed: ${jsonencode(local.alarm_keys)}."
  }

  validation {
    condition     = alltrue([for value in values(var.alarms.thresholds) : value >= 0])
    error_message = "alarms.thresholds ${jsonencode({ for key, value in var.alarms.thresholds : key => value if value < 0 })} are negative. Allowed: thresholds of 0 or more."
  }
}
