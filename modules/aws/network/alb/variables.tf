variable "application" {
  description = "Application name. First part of every rendered name and the Application tag. Letters, digits and hyphens only, no leading or trailing hyphen, because load balancer and target group names allow nothing else."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-zA-Z0-9][a-zA-Z0-9-]*[a-zA-Z0-9]$", var.application))
    error_message = "application is \"${var.application}\". Allowed: ^[a-zA-Z0-9][a-zA-Z0-9-]*[a-zA-Z0-9]$ (letters, digits and hyphens; no underscore; no leading or trailing hyphen)."
  }
}

variable "environment" {
  description = "Environment label: dev, staging or prod. A label only; no default depends on it."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "environment is \"${var.environment}\". Allowed values: dev, staging, prod."
  }
}

variable "name" {
  description = "Name of this load balancer within the application. Rendered as <application>-<environment>-<name>. Letters, digits and hyphens only, no leading or trailing hyphen."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-zA-Z0-9][a-zA-Z0-9-]*[a-zA-Z0-9]$", var.name))
    error_message = "name is \"${var.name}\". Allowed: ^[a-zA-Z0-9][a-zA-Z0-9-]*[a-zA-Z0-9]$ (letters, digits and hyphens; no underscore; no leading or trailing hyphen)."
  }
}

variable "tags" {
  description = "Caller tags merged under the mandatory tags (Application, Environment, Name, ManagedBy), which always win. At most 46, because the four mandatory tags take the rest of the 50-tag limit. Provider default_tags count against the same limit."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(var.tags) <= 46
    error_message = "tags has ${length(var.tags)} entries. Allowed: at most 46 (AWS allows 50 per resource and the module adds 4)."
  }

  validation {
    condition     = alltrue([for key in keys(var.tags) : !startswith(lower(key), "aws:")])
    error_message = "tags keys ${jsonencode([for key in keys(var.tags) : key if startswith(lower(key), "aws:")])} use the reserved aws: prefix. Allowed: keys that do not start with aws: in any casing."
  }
}

variable "network" {
  description = "Where the load balancer lives. vpc_id and subnet_ids are required: at least two subnets, one per Availability Zone, each in vpc_id, /27 or larger, with at least 8 free addresses. internet_facing = false (internal) by default; set true only for a public load balancer. ip_address_type: ipv4 (default), dualstack or dualstack-without-public-ipv4; the dualstack types need subnets with an IPv6 CIDR."
  type = object({
    vpc_id          = string
    subnet_ids      = list(string)
    internet_facing = optional(bool, false)
    ip_address_type = optional(string, "ipv4")
  })
  nullable = false

  validation {
    condition     = can(regex("^vpc-([0-9a-f]{8}|[0-9a-f]{17})$", var.network.vpc_id))
    error_message = "network.vpc_id is \"${var.network.vpc_id}\". Allowed: a VPC ID, vpc- followed by 8 or 17 lowercase hex characters."
  }

  validation {
    condition     = alltrue([for id in var.network.subnet_ids : can(regex("^subnet-([0-9a-f]{8}|[0-9a-f]{17})$", id))])
    error_message = "network.subnet_ids has invalid IDs ${jsonencode([for id in var.network.subnet_ids : id if !can(regex("^subnet-([0-9a-f]{8}|[0-9a-f]{17})$", id))])}. Allowed: subnet IDs, subnet- followed by 8 or 17 lowercase hex characters."
  }

  validation {
    condition     = length(var.network.subnet_ids) >= 2 && length(distinct(var.network.subnet_ids)) == length(var.network.subnet_ids)
    error_message = "network.subnet_ids has ${length(var.network.subnet_ids)} entries, ${length(distinct(var.network.subnet_ids))} unique. Allowed: at least 2 unique subnet IDs, one per Availability Zone."
  }

  validation {
    condition     = contains(["ipv4", "dualstack", "dualstack-without-public-ipv4"], var.network.ip_address_type)
    error_message = "network.ip_address_type is \"${var.network.ip_address_type}\". Allowed values: ipv4, dualstack, dualstack-without-public-ipv4."
  }
}

variable "security_group" {
  description = "Load balancer security groups. create = true (default) creates one group for this load balancer with the ingress and egress rules given here (TCP only). The group starts with no rules, so all traffic is denied until rules are added; add egress to the targets' port and health-check port. existing_ids attaches caller groups in network.vpc_id (never the VPC default group). At least one group in total, at most 5. Ingress from 0.0.0.0/0 or ::/0 needs network.internet_facing = true."
  type = object({
    create       = optional(bool, true)
    existing_ids = optional(list(string), [])
    ingress = optional(map(object({
      from_port                    = number
      to_port                      = number
      description                  = optional(string)
      cidr_ipv4                    = optional(string)
      cidr_ipv6                    = optional(string)
      prefix_list_id               = optional(string)
      referenced_security_group_id = optional(string)
    })), {})
    egress = optional(map(object({
      from_port                    = number
      to_port                      = number
      description                  = optional(string)
      cidr_ipv4                    = optional(string)
      cidr_ipv6                    = optional(string)
      prefix_list_id               = optional(string)
      referenced_security_group_id = optional(string)
    })), {})
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.security_group.create || length(var.security_group.existing_ids) > 0
    error_message = "security_group.create is false and security_group.existing_ids is empty. Allowed: create = true, or at least one ID in existing_ids. An Application Load Balancer needs at least one security group."
  }

  validation {
    condition     = (var.security_group.create ? 1 : 0) + length(var.security_group.existing_ids) <= 5
    error_message = "The load balancer would get ${(var.security_group.create ? 1 : 0) + length(var.security_group.existing_ids)} security groups (create = ${var.security_group.create}, ${length(var.security_group.existing_ids)} existing). Allowed: at most 5."
  }

  validation {
    condition     = alltrue([for id in var.security_group.existing_ids : can(regex("^sg-([0-9a-f]{8}|[0-9a-f]{17})$", id))]) && length(distinct(var.security_group.existing_ids)) == length(var.security_group.existing_ids)
    error_message = "security_group.existing_ids ${jsonencode(var.security_group.existing_ids)} has invalid or repeated IDs. Allowed: unique security group IDs, sg- followed by 8 or 17 lowercase hex characters."
  }

  # EC2 CreateSecurityGroup allows at most 255 characters for GroupName and for GroupDescription
  # (https://docs.aws.amazon.com/AWSEC2/latest/APIReference/API_CreateSecurityGroup.html). Standard 12
  # has no truncation rule for security groups, so the rendered lengths are checked here.
  validation {
    condition     = !var.security_group.create || (length(local.security_group_name) <= 255 && length(local.security_group_description) <= 255)
    error_message = "security_group.create is true and the security group name \"${local.security_group_name}\" has ${length(local.security_group_name)} characters, its description ${length(local.security_group_description)} (application = \"${var.application}\", name = \"${var.name}\"). Allowed: at most 255 characters each (EC2 CreateSecurityGroup), so <application>-<environment>-<name> may have at most 229 characters; shorten application or name."
  }

  validation {
    condition     = var.security_group.create || length(var.security_group.ingress) + length(var.security_group.egress) == 0
    error_message = "security_group.ingress or egress is set while security_group.create = false. Allowed: rules only on the group the module creates; manage rules of existing groups where those groups are defined."
  }

  validation {
    condition     = alltrue([for key in concat(keys(var.security_group.ingress), keys(var.security_group.egress)) : can(regex("^[a-z][a-z0-9_]{0,30}$", key))])
    error_message = "security_group rule keys ${jsonencode([for key in concat(keys(var.security_group.ingress), keys(var.security_group.egress)) : key if !can(regex("^[a-z][a-z0-9_]{0,30}$", key))])} are invalid. Allowed: ^[a-z][a-z0-9_]{0,30}$."
  }

  validation {
    condition = alltrue([
      for rule in concat(values(var.security_group.ingress), values(var.security_group.egress)) :
      (rule.cidr_ipv4 != null ? 1 : 0) + (rule.cidr_ipv6 != null ? 1 : 0) + (rule.prefix_list_id != null ? 1 : 0) + (rule.referenced_security_group_id != null ? 1 : 0) == 1
    ])
    error_message = "security_group rules without exactly one source: ${join(", ", concat(
      [for key, rule in var.security_group.ingress : "ingress.${key}" if(rule.cidr_ipv4 != null ? 1 : 0) + (rule.cidr_ipv6 != null ? 1 : 0) + (rule.prefix_list_id != null ? 1 : 0) + (rule.referenced_security_group_id != null ? 1 : 0) != 1],
      [for key, rule in var.security_group.egress : "egress.${key}" if(rule.cidr_ipv4 != null ? 1 : 0) + (rule.cidr_ipv6 != null ? 1 : 0) + (rule.prefix_list_id != null ? 1 : 0) + (rule.referenced_security_group_id != null ? 1 : 0) != 1]
    ))}. Allowed: exactly one of cidr_ipv4, cidr_ipv6, prefix_list_id, referenced_security_group_id."
  }

  validation {
    condition = alltrue([
      for rule in concat(values(var.security_group.ingress), values(var.security_group.egress)) :
      rule.from_port >= 0 && rule.to_port <= 65535 && rule.from_port <= rule.to_port && floor(rule.from_port) == rule.from_port && floor(rule.to_port) == rule.to_port
    ])
    error_message = "security_group rules with invalid ports: ${join(", ", concat(
      [for key, rule in var.security_group.ingress : "ingress.${key} (${rule.from_port}-${rule.to_port})" if !(rule.from_port >= 0 && rule.to_port <= 65535 && rule.from_port <= rule.to_port && floor(rule.from_port) == rule.from_port && floor(rule.to_port) == rule.to_port)],
      [for key, rule in var.security_group.egress : "egress.${key} (${rule.from_port}-${rule.to_port})" if !(rule.from_port >= 0 && rule.to_port <= 65535 && rule.from_port <= rule.to_port && floor(rule.from_port) == rule.from_port && floor(rule.to_port) == rule.to_port)]
    ))}. Allowed: whole numbers 0 to 65535 with from_port <= to_port (TCP)."
  }

  validation {
    condition = alltrue([
      for rule in concat(values(var.security_group.ingress), values(var.security_group.egress)) :
      (rule.cidr_ipv4 == null ? true : can(cidrnetmask(rule.cidr_ipv4))) &&
      (rule.cidr_ipv6 == null ? true : can(cidrhost(rule.cidr_ipv6, 0)) && strcontains(rule.cidr_ipv6, ":")) &&
      (rule.prefix_list_id == null ? true : can(regex("^pl-([0-9a-f]{8}|[0-9a-f]{17})$", rule.prefix_list_id))) &&
      (rule.referenced_security_group_id == null ? true : can(regex("^sg-([0-9a-f]{8}|[0-9a-f]{17})$", rule.referenced_security_group_id)))
    ])
    error_message = "security_group rules with an invalid source: ${join(", ", concat(
      [for key, rule in var.security_group.ingress : "ingress.${key}" if !((rule.cidr_ipv4 == null ? true : can(cidrnetmask(rule.cidr_ipv4))) && (rule.cidr_ipv6 == null ? true : can(cidrhost(rule.cidr_ipv6, 0)) && strcontains(rule.cidr_ipv6, ":")) && (rule.prefix_list_id == null ? true : can(regex("^pl-([0-9a-f]{8}|[0-9a-f]{17})$", rule.prefix_list_id))) && (rule.referenced_security_group_id == null ? true : can(regex("^sg-([0-9a-f]{8}|[0-9a-f]{17})$", rule.referenced_security_group_id))))],
      [for key, rule in var.security_group.egress : "egress.${key}" if !((rule.cidr_ipv4 == null ? true : can(cidrnetmask(rule.cidr_ipv4))) && (rule.cidr_ipv6 == null ? true : can(cidrhost(rule.cidr_ipv6, 0)) && strcontains(rule.cidr_ipv6, ":")) && (rule.prefix_list_id == null ? true : can(regex("^pl-([0-9a-f]{8}|[0-9a-f]{17})$", rule.prefix_list_id))) && (rule.referenced_security_group_id == null ? true : can(regex("^sg-([0-9a-f]{8}|[0-9a-f]{17})$", rule.referenced_security_group_id))))]
    ))}. Allowed: cidr_ipv4 an IPv4 CIDR, cidr_ipv6 an IPv6 CIDR, prefix_list_id pl-<hex>, referenced_security_group_id sg-<hex>."
  }

  validation {
    condition     = var.network.internet_facing || alltrue([for rule in values(var.security_group.ingress) : rule.cidr_ipv4 != "0.0.0.0/0" && rule.cidr_ipv6 != "::/0"])
    error_message = "security_group.ingress ${jsonencode([for key, rule in var.security_group.ingress : key if rule.cidr_ipv4 == "0.0.0.0/0" || rule.cidr_ipv6 == "::/0"])} allow 0.0.0.0/0 or ::/0 on an internal load balancer (network.internet_facing = false). Allowed: open ingress only with network.internet_facing = true; otherwise use narrower CIDRs, a prefix list or a security group."
  }
}

variable "load_balancer" {
  description = "Load balancer attributes. Defaults: deletion_protection = true (destroy needs a prior apply with false), idle_timeout = 60 (1 to 4000 s), client_keep_alive = 3600 (60 to 604800 s), drop_invalid_header_fields = true, desync_mitigation_mode = defensive (monitor, defensive, strictest), http2_enabled = true, xff_header_processing_mode = append (append, preserve, remove), xff_client_port_enabled = false, preserve_host_header = false, tls_version_and_cipher_suite_headers_enabled = false, waf_fail_open = false, zonal_shift_enabled = false."
  type = object({
    deletion_protection                          = optional(bool, true)
    idle_timeout                                 = optional(number, 60)
    client_keep_alive                            = optional(number, 3600)
    drop_invalid_header_fields                   = optional(bool, true)
    desync_mitigation_mode                       = optional(string, "defensive")
    http2_enabled                                = optional(bool, true)
    xff_header_processing_mode                   = optional(string, "append")
    xff_client_port_enabled                      = optional(bool, false)
    preserve_host_header                         = optional(bool, false)
    tls_version_and_cipher_suite_headers_enabled = optional(bool, false)
    waf_fail_open                                = optional(bool, false)
    zonal_shift_enabled                          = optional(bool, false)
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.load_balancer.idle_timeout >= 1 && var.load_balancer.idle_timeout <= 4000 && floor(var.load_balancer.idle_timeout) == var.load_balancer.idle_timeout
    error_message = "load_balancer.idle_timeout is ${var.load_balancer.idle_timeout}. Allowed: a whole number of seconds from 1 to 4000."
  }

  validation {
    condition     = var.load_balancer.client_keep_alive >= 60 && var.load_balancer.client_keep_alive <= 604800 && floor(var.load_balancer.client_keep_alive) == var.load_balancer.client_keep_alive
    error_message = "load_balancer.client_keep_alive is ${var.load_balancer.client_keep_alive}. Allowed: a whole number of seconds from 60 to 604800."
  }

  validation {
    condition     = contains(["monitor", "defensive", "strictest"], var.load_balancer.desync_mitigation_mode)
    error_message = "load_balancer.desync_mitigation_mode is \"${var.load_balancer.desync_mitigation_mode}\". Allowed values: monitor, defensive, strictest."
  }

  validation {
    condition     = contains(["append", "preserve", "remove"], var.load_balancer.xff_header_processing_mode)
    error_message = "load_balancer.xff_header_processing_mode is \"${var.load_balancer.xff_header_processing_mode}\". Allowed values: append, preserve, remove."
  }
}

variable "access_logs" {
  description = "Access logs, on by default. Required object: pass { bucket = \"<name>\" } or, on purpose, { enabled = false }. bucket is a caller-owned S3 bucket in the module Region. It must use SSE-S3 (Amazon S3 managed keys): ALB access logs do not support SSE-KMS, and the module cannot verify the bucket's encryption. Its policy must allow the statement in the access_logs_bucket_policy_statement_json output. prefix must not contain AWSLogs."
  type = object({
    enabled = optional(bool, true)
    bucket  = optional(string)
    prefix  = optional(string)
  })
  nullable = false

  validation {
    condition     = !var.access_logs.enabled || var.access_logs.bucket != null
    error_message = "access_logs.enabled is true and access_logs.bucket is null. Allowed: a bucket name when enabled = true."
  }

  validation {
    condition     = var.access_logs.bucket == null ? true : can(regex("^[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]$", var.access_logs.bucket))
    error_message = "access_logs.bucket is \"${coalesce(var.access_logs.bucket, "null")}\". Allowed: an S3 bucket name (3 to 63 lowercase letters, digits, dots and hyphens), not an ARN."
  }

  validation {
    condition     = var.access_logs.prefix == null ? true : !strcontains(var.access_logs.prefix, "AWSLogs")
    error_message = "access_logs.prefix is \"${coalesce(var.access_logs.prefix, "null")}\". Allowed: a prefix that does not contain AWSLogs (Elastic Load Balancing adds AWSLogs/<account>/ itself)."
  }
}

variable "connection_logs" {
  description = "Connection logs, off by default. Same bucket rules as access_logs: a caller-owned SSE-S3 bucket in the module Region, a prefix without AWSLogs, and a bucket policy for logdelivery.elasticloadbalancing.amazonaws.com."
  type = object({
    enabled = optional(bool, false)
    bucket  = optional(string)
    prefix  = optional(string)
  })
  default  = {}
  nullable = false

  validation {
    condition     = !var.connection_logs.enabled || var.connection_logs.bucket != null
    error_message = "connection_logs.enabled is true and connection_logs.bucket is null. Allowed: a bucket name when enabled = true."
  }

  validation {
    condition     = var.connection_logs.bucket == null ? true : can(regex("^[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]$", var.connection_logs.bucket))
    error_message = "connection_logs.bucket is \"${coalesce(var.connection_logs.bucket, "null")}\". Allowed: an S3 bucket name (3 to 63 lowercase letters, digits, dots and hyphens), not an ARN."
  }

  validation {
    condition     = var.connection_logs.prefix == null ? true : !strcontains(var.connection_logs.prefix, "AWSLogs")
    error_message = "connection_logs.prefix is \"${coalesce(var.connection_logs.prefix, "null")}\". Allowed: a prefix that does not contain AWSLogs."
  }
}

variable "health_check_logs" {
  description = "Health check logs, off by default. Same bucket rules as access_logs: a caller-owned SSE-S3 bucket in the module Region, a prefix without AWSLogs, and a bucket policy for logdelivery.elasticloadbalancing.amazonaws.com."
  type = object({
    enabled = optional(bool, false)
    bucket  = optional(string)
    prefix  = optional(string)
  })
  default  = {}
  nullable = false

  validation {
    condition     = !var.health_check_logs.enabled || var.health_check_logs.bucket != null
    error_message = "health_check_logs.enabled is true and health_check_logs.bucket is null. Allowed: a bucket name when enabled = true."
  }

  validation {
    condition     = var.health_check_logs.bucket == null ? true : can(regex("^[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]$", var.health_check_logs.bucket))
    error_message = "health_check_logs.bucket is \"${coalesce(var.health_check_logs.bucket, "null")}\". Allowed: an S3 bucket name (3 to 63 lowercase letters, digits, dots and hyphens), not an ARN."
  }

  validation {
    condition     = var.health_check_logs.prefix == null ? true : !strcontains(var.health_check_logs.prefix, "AWSLogs")
    error_message = "health_check_logs.prefix is \"${coalesce(var.health_check_logs.prefix, "null")}\". Allowed: a prefix that does not contain AWSLogs."
  }
}

variable "target_groups" {
  description = "Target groups keyed by a stable key (^[a-z][a-z0-9_]{0,30}$). target_type is instance, ip or lambda. instance and ip groups need protocol (HTTP or HTTPS; no default) and port; lambda groups take neither, have at most one target and get the invoke permission from the module. targets are static registrations keyed by a stable key. See the README for every field, its default and its checks."
  type = map(object({
    target_type                        = string
    protocol                           = optional(string)
    port                               = optional(number)
    protocol_version                   = optional(string)
    ip_address_type                    = optional(string)
    deregistration_delay               = optional(number, 300)
    slow_start                         = optional(number, 0)
    load_balancing_algorithm_type      = optional(string, "round_robin")
    load_balancing_anomaly_mitigation  = optional(string, "off")
    load_balancing_cross_zone_enabled  = optional(string, "use_load_balancer_configuration")
    lambda_multi_value_headers_enabled = optional(bool, false)
    health_check = optional(object({
      enabled             = optional(bool)
      protocol            = optional(string)
      port                = optional(string)
      path                = optional(string)
      matcher             = optional(string)
      interval            = optional(number)
      timeout             = optional(number)
      healthy_threshold   = optional(number, 5)
      unhealthy_threshold = optional(number, 2)
    }), {})
    stickiness = optional(object({
      type            = string
      cookie_duration = optional(number, 86400)
      cookie_name     = optional(string)
    }))
    target_group_health = optional(object({
      dns_failover = optional(object({
        minimum_healthy_targets_count      = optional(string, "off")
        minimum_healthy_targets_percentage = optional(string, "off")
      }))
      unhealthy_state_routing = optional(object({
        minimum_healthy_targets_count      = optional(number, 1)
        minimum_healthy_targets_percentage = optional(string, "off")
      }))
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
    condition     = length(var.target_groups) <= 100 && alltrue([for key in keys(var.target_groups) : can(regex("^[a-z][a-z0-9_]{0,30}$", key))])
    error_message = "target_groups has ${length(var.target_groups)} entries; invalid keys: ${jsonencode([for key in keys(var.target_groups) : key if !can(regex("^[a-z][a-z0-9_]{0,30}$", key))])}. Allowed: at most 100 target groups (AWS limit per Application Load Balancer) with keys matching ^[a-z][a-z0-9_]{0,30}$."
  }

  validation {
    condition     = alltrue([for tg in values(var.target_groups) : contains(["instance", "ip", "lambda"], tg.target_type)])
    error_message = "Invalid target_type: ${join(", ", [for key, tg in var.target_groups : "${key} (${tg.target_type})" if !contains(["instance", "ip", "lambda"], tg.target_type)])}. Allowed values: instance, ip, lambda. An Application Load Balancer cannot target another ALB (alb)."
  }

  validation {
    condition = alltrue([
      for tg in values(var.target_groups) : tg.target_type == "lambda" ? true : (
        tg.protocol == null || tg.port == null ? false : contains(["HTTP", "HTTPS"], tg.protocol) && tg.port >= 1 && tg.port <= 65535 && floor(tg.port) == tg.port
      )
    ])
    error_message = "instance and ip target groups need protocol and port: ${join(", ", [for key, tg in var.target_groups : "${key} (protocol = ${coalesce(tg.protocol, "null")}, port = ${tg.port == null ? "null" : tg.port})" if tg.target_type != "lambda" && (tg.protocol == null || tg.port == null ? true : !(contains(["HTTP", "HTTPS"], tg.protocol) && tg.port >= 1 && tg.port <= 65535 && floor(tg.port) == tg.port))])}. Allowed: protocol HTTP or HTTPS (no default) and a port from 1 to 65535."
  }

  validation {
    condition = alltrue([
      for tg in values(var.target_groups) : tg.target_type != "lambda" ? true : (
        tg.protocol == null && tg.port == null && tg.protocol_version == null && tg.ip_address_type == null && tg.stickiness == null && length(tg.targets) <= 1 &&
        tg.health_check.protocol == null && tg.health_check.port == null &&
        alltrue([for target in values(tg.targets) : target.port == null && target.availability_zone == null])
      )
    ])
    error_message = "Invalid lambda target groups: ${join("; ", [for key, problems in {
      for key, tg in var.target_groups : key => concat(
        [for field, value in {
          protocol                = tg.protocol
          port                    = tg.port
          protocol_version        = tg.protocol_version
          ip_address_type         = tg.ip_address_type
          "stickiness.type"       = try(tg.stickiness.type, null)
          "health_check.protocol" = tg.health_check.protocol
          "health_check.port"     = tg.health_check.port
        } : "${field} = ${jsonencode(value)}" if value != null],
        length(tg.targets) > 1 ? ["targets = ${jsonencode(keys(tg.targets))} (${length(tg.targets)} targets)"] : [],
        flatten([for target_key, target in tg.targets : concat(
          target.port == null ? [] : ["targets.${target_key}.port = ${target.port}"],
          target.availability_zone == null ? [] : ["targets.${target_key}.availability_zone = ${jsonencode(target.availability_zone)}"]
        )])
      ) if tg.target_type == "lambda"
    } : "${key} (${join(", ", problems)})" if length(problems) > 0])}. Allowed for lambda: no protocol, port, protocol_version, ip_address_type, stickiness, health_check.protocol or health_check.port, no target port or availability_zone, and at most one target (AWS limit)."
  }

  validation {
    condition     = alltrue([for tg in values(var.target_groups) : tg.protocol_version == null ? true : contains(["HTTP1", "HTTP2", "GRPC"], tg.protocol_version)])
    error_message = "Invalid protocol_version: ${join(", ", [for key, tg in var.target_groups : "${key} (${tg.protocol_version})" if tg.protocol_version == null ? false : !contains(["HTTP1", "HTTP2", "GRPC"], tg.protocol_version)])}. Allowed values: HTTP1 (default), HTTP2, GRPC."
  }

  validation {
    condition = alltrue([
      for tg in values(var.target_groups) : tg.ip_address_type == null ? true : tg.target_type == "ip" && contains(["ipv4", "ipv6"], tg.ip_address_type)
    ])
    error_message = "Invalid ip_address_type: ${join(", ", [for key, tg in var.target_groups : "${key} (target_type = ${tg.target_type}, ip_address_type = ${tg.ip_address_type})" if tg.ip_address_type == null ? false : !(tg.target_type == "ip" && contains(["ipv4", "ipv6"], tg.ip_address_type))])}. Allowed: ipv4 (default) or ipv6, only with target_type = ip."
  }

  validation {
    condition     = var.network.ip_address_type != "ipv4" || alltrue([for tg in values(var.target_groups) : tg.ip_address_type != "ipv6"])
    error_message = "IPv6 target groups ${jsonencode([for key, tg in var.target_groups : key if tg.ip_address_type == "ipv6"])} need a dualstack load balancer, but network.ip_address_type is \"${var.network.ip_address_type}\". Allowed: network.ip_address_type dualstack or dualstack-without-public-ipv4 with ipv6 target groups."
  }

  validation {
    condition = alltrue([
      for tg in values(var.target_groups) :
      contains(["round_robin", "least_outstanding_requests", "weighted_random"], tg.load_balancing_algorithm_type) &&
      contains(["on", "off"], tg.load_balancing_anomaly_mitigation) &&
      (tg.load_balancing_anomaly_mitigation == "off" || tg.load_balancing_algorithm_type == "weighted_random")
    ])
    error_message = "Invalid load balancing settings: ${join(", ", [for key, tg in var.target_groups : "${key} (algorithm = ${tg.load_balancing_algorithm_type}, anomaly_mitigation = ${tg.load_balancing_anomaly_mitigation})" if !(contains(["round_robin", "least_outstanding_requests", "weighted_random"], tg.load_balancing_algorithm_type) && contains(["on", "off"], tg.load_balancing_anomaly_mitigation) && (tg.load_balancing_anomaly_mitigation == "off" || tg.load_balancing_algorithm_type == "weighted_random"))])}. Allowed: load_balancing_algorithm_type round_robin, least_outstanding_requests or weighted_random; load_balancing_anomaly_mitigation off, or on only with weighted_random."
  }

  validation {
    condition     = alltrue([for tg in values(var.target_groups) : contains(["true", "false", "use_load_balancer_configuration"], tg.load_balancing_cross_zone_enabled)])
    error_message = "Invalid load_balancing_cross_zone_enabled: ${join(", ", [for key, tg in var.target_groups : "${key} (${tg.load_balancing_cross_zone_enabled})" if !contains(["true", "false", "use_load_balancer_configuration"], tg.load_balancing_cross_zone_enabled)])}. Allowed values: \"true\", \"false\", \"use_load_balancer_configuration\" (default)."
  }

  validation {
    condition     = alltrue([for tg in values(var.target_groups) : tg.deregistration_delay >= 0 && tg.deregistration_delay <= 3600 && floor(tg.deregistration_delay) == tg.deregistration_delay])
    error_message = "Invalid deregistration_delay: ${join(", ", [for key, tg in var.target_groups : "${key} (${tg.deregistration_delay})" if !(tg.deregistration_delay >= 0 && tg.deregistration_delay <= 3600 && floor(tg.deregistration_delay) == tg.deregistration_delay)])}. Allowed: a whole number of seconds from 0 to 3600 (default 300)."
  }

  validation {
    condition     = alltrue([for tg in values(var.target_groups) : (tg.slow_start == 0 || (tg.slow_start >= 30 && tg.slow_start <= 900)) && floor(tg.slow_start) == tg.slow_start])
    error_message = "Invalid slow_start: ${join(", ", [for key, tg in var.target_groups : "${key} (${tg.slow_start})" if !((tg.slow_start == 0 || (tg.slow_start >= 30 && tg.slow_start <= 900)) && floor(tg.slow_start) == tg.slow_start)])}. Allowed: 0 (off, default) or a whole number of seconds from 30 to 900."
  }

  validation {
    condition = alltrue([
      for tg in values(var.target_groups) :
      (tg.health_check.protocol == null ? true : contains(["HTTP", "HTTPS"], tg.health_check.protocol)) &&
      (tg.health_check.enabled != false || tg.target_type == "lambda") &&
      (tg.health_check.port == null ? true : tg.health_check.port == "traffic-port" || can(regex("^[0-9]{1,5}$", tg.health_check.port)) && try(tonumber(tg.health_check.port) >= 1 && tonumber(tg.health_check.port) <= 65535, false))
    ])
    error_message = "Invalid health_check protocol, port or enabled: ${join(", ", [for key, tg in var.target_groups : "${key} (protocol = ${coalesce(tg.health_check.protocol, "null")}, port = ${coalesce(tg.health_check.port, "null")}, enabled = ${tg.health_check.enabled == null ? "null" : tg.health_check.enabled}, target_type = ${tg.target_type})" if !((tg.health_check.protocol == null ? true : contains(["HTTP", "HTTPS"], tg.health_check.protocol)) && (tg.health_check.enabled != false || tg.target_type == "lambda") && (tg.health_check.port == null ? true : tg.health_check.port == "traffic-port" || can(regex("^[0-9]{1,5}$", tg.health_check.port)) && try(tonumber(tg.health_check.port) >= 1 && tonumber(tg.health_check.port) <= 65535, false)))])}. Allowed: protocol HTTP or HTTPS (TCP health checks are not supported on Application Load Balancer target groups); port traffic-port or 1 to 65535; enabled = false only for lambda target groups."
  }

  validation {
    condition = alltrue([
      for tg in values(var.target_groups) :
      (tg.health_check.interval == null ? true : tg.health_check.interval >= 5 && tg.health_check.interval <= 300 && floor(tg.health_check.interval) == tg.health_check.interval) &&
      (tg.health_check.timeout == null ? true : tg.health_check.timeout >= 2 && tg.health_check.timeout <= 120 && floor(tg.health_check.timeout) == tg.health_check.timeout) &&
      tg.health_check.healthy_threshold >= 2 && tg.health_check.healthy_threshold <= 10 && floor(tg.health_check.healthy_threshold) == tg.health_check.healthy_threshold &&
      tg.health_check.unhealthy_threshold >= 2 && tg.health_check.unhealthy_threshold <= 10 && floor(tg.health_check.unhealthy_threshold) == tg.health_check.unhealthy_threshold
    ])
    error_message = "Health check values out of range: ${join(", ", [for key, tg in var.target_groups : "${key} (interval = ${tg.health_check.interval == null ? "default" : tg.health_check.interval}, timeout = ${tg.health_check.timeout == null ? "default" : tg.health_check.timeout}, healthy_threshold = ${tg.health_check.healthy_threshold}, unhealthy_threshold = ${tg.health_check.unhealthy_threshold})" if !((tg.health_check.interval == null ? true : tg.health_check.interval >= 5 && tg.health_check.interval <= 300 && floor(tg.health_check.interval) == tg.health_check.interval) && (tg.health_check.timeout == null ? true : tg.health_check.timeout >= 2 && tg.health_check.timeout <= 120 && floor(tg.health_check.timeout) == tg.health_check.timeout) && tg.health_check.healthy_threshold >= 2 && tg.health_check.healthy_threshold <= 10 && floor(tg.health_check.healthy_threshold) == tg.health_check.healthy_threshold && tg.health_check.unhealthy_threshold >= 2 && tg.health_check.unhealthy_threshold <= 10 && floor(tg.health_check.unhealthy_threshold) == tg.health_check.unhealthy_threshold)])}. Allowed: interval 5 to 300 s, timeout 2 to 120 s, healthy_threshold and unhealthy_threshold 2 to 10, all whole numbers."
  }

  # Success codes per the AWS target-group health-check page: 200 to 499 when the protocol version is
  # HTTP1 or HTTP2 (and for Lambda groups, which have none), 0 to 99 for GRPC. A matcher is a code, a
  # range low-high, or a comma-separated list of them.
  validation {
    condition = alltrue([
      for tg in values(var.target_groups) : tg.health_check.matcher == null ? true : alltrue([
        for code in split(",", tg.health_check.matcher) : try(
          can(regex("^[0-9]{1,3}(-[0-9]{1,3})?$", code)) &&
          tonumber(split("-", code)[0]) >= (tg.protocol_version == "GRPC" ? 0 : 200) &&
          tonumber(split("-", code)[length(split("-", code)) - 1]) <= (tg.protocol_version == "GRPC" ? 99 : 499) &&
          tonumber(split("-", code)[0]) <= tonumber(split("-", code)[length(split("-", code)) - 1]),
          false
        )
      ])
    ])
    error_message = "Invalid health_check.matcher: ${join("; ", [for key, bad in {
      for key, tg in var.target_groups : key => [
        for code in split(",", tg.health_check.matcher) : code if !try(
          can(regex("^[0-9]{1,3}(-[0-9]{1,3})?$", code)) &&
          tonumber(split("-", code)[0]) >= (tg.protocol_version == "GRPC" ? 0 : 200) &&
          tonumber(split("-", code)[length(split("-", code)) - 1]) <= (tg.protocol_version == "GRPC" ? 99 : 499) &&
          tonumber(split("-", code)[0]) <= tonumber(split("-", code)[length(split("-", code)) - 1]),
          false
        )
      ] if tg.health_check.matcher != null
    } : "${key} (matcher = ${jsonencode(var.target_groups[key].health_check.matcher)}, protocol_version = ${coalesce(var.target_groups[key].protocol_version, "HTTP1")}, invalid codes ${jsonencode(bad)})" if length(bad) > 0])}. Allowed: codes or ranges low-high, comma-separated, from 200 to 499 for HTTP1 and HTTP2 (and Lambda) target groups and from 0 to 99 for GRPC target groups."
  }

  validation {
    condition = alltrue([
      for tg in values(var.target_groups) : tg.stickiness == null ? true : (
        tg.stickiness.type == "lb_cookie" ? tg.stickiness.cookie_name == null :
        tg.stickiness.type == "app_cookie" ? (tg.stickiness.cookie_name == null ? false : length(tg.stickiness.cookie_name) > 0 && !startswith(tg.stickiness.cookie_name, "AWSALB") && !startswith(tg.stickiness.cookie_name, "AWSALBAPP") && !startswith(tg.stickiness.cookie_name, "AWSALBTG")) :
        false
      ) && tg.stickiness.cookie_duration >= 1 && tg.stickiness.cookie_duration <= 604800
    ])
    error_message = "Invalid stickiness: ${join(", ", [for key, tg in var.target_groups : "${key} (type = ${tg.stickiness.type}, cookie_name = ${coalesce(tg.stickiness.cookie_name, "null")}, cookie_duration = ${tg.stickiness.cookie_duration})" if tg.stickiness == null ? false : !((tg.stickiness.type == "lb_cookie" ? tg.stickiness.cookie_name == null : tg.stickiness.type == "app_cookie" ? (tg.stickiness.cookie_name == null ? false : length(tg.stickiness.cookie_name) > 0 && !startswith(tg.stickiness.cookie_name, "AWSALB") && !startswith(tg.stickiness.cookie_name, "AWSALBAPP") && !startswith(tg.stickiness.cookie_name, "AWSALBTG")) : false) && tg.stickiness.cookie_duration >= 1 && tg.stickiness.cookie_duration <= 604800)])}. Allowed: type lb_cookie (no cookie_name) or app_cookie with a cookie_name that does not start with AWSALB, AWSALBAPP or AWSALBTG; cookie_duration 1 to 604800 s."
  }

  validation {
    condition = alltrue([
      for tg in values(var.target_groups) : tg.target_group_health == null ? true : (
        (tg.target_group_health.dns_failover == null ? true : (
          (tg.target_group_health.dns_failover.minimum_healthy_targets_count == "off" || can(regex("^[1-9][0-9]*$", tg.target_group_health.dns_failover.minimum_healthy_targets_count))) &&
          (tg.target_group_health.dns_failover.minimum_healthy_targets_percentage == "off" || can(regex("^([1-9][0-9]?|100)$", tg.target_group_health.dns_failover.minimum_healthy_targets_percentage)))
        )) &&
        (tg.target_group_health.unhealthy_state_routing == null ? true : (
          tg.target_group_health.unhealthy_state_routing.minimum_healthy_targets_count >= 1 && floor(tg.target_group_health.unhealthy_state_routing.minimum_healthy_targets_count) == tg.target_group_health.unhealthy_state_routing.minimum_healthy_targets_count &&
          (tg.target_group_health.unhealthy_state_routing.minimum_healthy_targets_percentage == "off" || can(regex("^([1-9][0-9]?|100)$", tg.target_group_health.unhealthy_state_routing.minimum_healthy_targets_percentage)))
        ))
      )
    ])
    error_message = "Invalid target_group_health: ${join("; ", [for key, problems in {
      for key, tg in var.target_groups : key => [
        for check in [
          {
            field = "dns_failover.minimum_healthy_targets_count"
            value = try(tg.target_group_health.dns_failover.minimum_healthy_targets_count, null)
            ok    = try(tg.target_group_health.dns_failover.minimum_healthy_targets_count == "off" || can(regex("^[1-9][0-9]*$", tg.target_group_health.dns_failover.minimum_healthy_targets_count)), true)
          },
          {
            field = "dns_failover.minimum_healthy_targets_percentage"
            value = try(tg.target_group_health.dns_failover.minimum_healthy_targets_percentage, null)
            ok    = try(tg.target_group_health.dns_failover.minimum_healthy_targets_percentage == "off" || can(regex("^([1-9][0-9]?|100)$", tg.target_group_health.dns_failover.minimum_healthy_targets_percentage)), true)
          },
          {
            field = "unhealthy_state_routing.minimum_healthy_targets_count"
            value = try(tg.target_group_health.unhealthy_state_routing.minimum_healthy_targets_count, null)
            ok    = try(tg.target_group_health.unhealthy_state_routing.minimum_healthy_targets_count >= 1 && floor(tg.target_group_health.unhealthy_state_routing.minimum_healthy_targets_count) == tg.target_group_health.unhealthy_state_routing.minimum_healthy_targets_count, true)
          },
          {
            field = "unhealthy_state_routing.minimum_healthy_targets_percentage"
            value = try(tg.target_group_health.unhealthy_state_routing.minimum_healthy_targets_percentage, null)
            ok    = try(tg.target_group_health.unhealthy_state_routing.minimum_healthy_targets_percentage == "off" || can(regex("^([1-9][0-9]?|100)$", tg.target_group_health.unhealthy_state_routing.minimum_healthy_targets_percentage)), true)
          },
        ] : "${check.field} = ${jsonencode(check.value)}" if !check.ok
      ] if tg.target_group_health != null
    } : "${key} (${join(", ", problems)})" if length(problems) > 0])}. Allowed: dns_failover.minimum_healthy_targets_count \"off\" or a whole number >= 1; minimum_healthy_targets_percentage \"off\" or 1 to 100; unhealthy_state_routing.minimum_healthy_targets_count a whole number >= 1."
  }

  validation {
    condition = alltrue(flatten([
      for tg in values(var.target_groups) : [
        for key, target in tg.targets : can(regex("^[a-z][a-z0-9_]{0,30}$", key)) && (
          tg.target_type == "instance" ? can(regex("^i-([0-9a-f]{8}|[0-9a-f]{17})$", target.target_id)) :
          tg.target_type == "ip" ? (tg.ip_address_type == "ipv6" ? can(cidrhost("${target.target_id}/128", 0)) && strcontains(target.target_id, ":") : can(cidrnetmask("${target.target_id}/32"))) :
          can(regex("^arn:aws[a-z-]*:lambda:[a-z0-9-]+:[0-9]{12}:function:[A-Za-z0-9_-]{1,64}(:[A-Za-z0-9_-]{1,128})?$", target.target_id))
        )
      ]
    ]))
    error_message = "Invalid targets: ${join(", ", flatten([for tg_key, tg in var.target_groups : [for key, target in tg.targets : "${tg_key}.targets.${key} (${target.target_id}, target_type = ${tg.target_type})" if !(can(regex("^[a-z][a-z0-9_]{0,30}$", key)) && (tg.target_type == "instance" ? can(regex("^i-([0-9a-f]{8}|[0-9a-f]{17})$", target.target_id)) : tg.target_type == "ip" ? (tg.ip_address_type == "ipv6" ? can(cidrhost("${target.target_id}/128", 0)) && strcontains(target.target_id, ":") : can(cidrnetmask("${target.target_id}/32"))) : can(regex("^arn:aws[a-z-]*:lambda:[a-z0-9-]+:[0-9]{12}:function:[A-Za-z0-9_-]{1,64}(:[A-Za-z0-9_-]{1,128})?$", target.target_id))))]]))}. Allowed: keys ^[a-z][a-z0-9_]{0,30}$; target_id an EC2 instance ID (instance), an IPv4 or, with ip_address_type = ipv6, an IPv6 address (ip), or a Lambda function ARN with an optional alias or version (lambda)."
  }

  validation {
    condition = alltrue(flatten([
      for tg in values(var.target_groups) : [
        for target in values(tg.targets) :
        (target.availability_zone == null || tg.target_type == "ip") &&
        (target.port == null ? true : target.port >= 1 && target.port <= 65535 && floor(target.port) == target.port)
      ]
    ]))
    error_message = "Invalid target port or availability_zone: ${join(", ", flatten([for tg_key, tg in var.target_groups : [for key, target in tg.targets : "${tg_key}.targets.${key} (target_type = ${tg.target_type}, availability_zone = ${coalesce(target.availability_zone, "null")}, port = ${target.port == null ? "null" : target.port})" if !((target.availability_zone == null || tg.target_type == "ip") && (target.port == null ? true : target.port >= 1 && target.port <= 65535 && floor(target.port) == target.port))]]))}. Allowed: availability_zone only on ip targets (an AZ name or all, for addresses outside the VPC); port 1 to 65535."
  }
}

variable "listeners" {
  description = "Listeners keyed by a stable key (^[a-z][a-z0-9_]{0,30}$). protocol HTTP or HTTPS. HTTPS needs certificate_arn (ACM, same account and Region) and uses ssl_policy ELBSecurityPolicy-TLS13-1-2-Res-PQ-2025-09 unless another TLS 1.2+/1.3 policy is given. HTTP listeners can only redirect or return a fixed response. Each action is exactly one of forward (target group keys of this module), redirect or fixed_response, optionally after authenticate_cognito (HTTPS only). rules are keyed, each with a required unique priority. See the README for every field, its default and its checks."
  type = map(object({
    port                        = number
    protocol                    = string
    certificate_arn             = optional(string)
    additional_certificate_arns = optional(map(string), {})
    ssl_policy                  = optional(string)
    mutual_authentication = optional(object({
      mode                             = string
      trust_store_arn                  = optional(string)
      advertise_trust_store_ca_names   = optional(string)
      ignore_client_certificate_expiry = optional(bool)
    }))
    response_headers = optional(object({
      server_enabled                   = optional(bool)
      strict_transport_security        = optional(string)
      content_security_policy          = optional(string)
      x_content_type_options           = optional(string)
      x_frame_options                  = optional(string)
      access_control_allow_origin      = optional(string)
      access_control_allow_methods     = optional(string)
      access_control_allow_headers     = optional(string)
      access_control_allow_credentials = optional(string)
      access_control_expose_headers    = optional(string)
      access_control_max_age           = optional(string)
    }), {})
    request_header_names = optional(object({
      mtls_clientcert               = optional(string)
      mtls_clientcert_issuer        = optional(string)
      mtls_clientcert_leaf          = optional(string)
      mtls_clientcert_serial_number = optional(string)
      mtls_clientcert_subject       = optional(string)
      mtls_clientcert_validity      = optional(string)
      tls_cipher_suite              = optional(string)
      tls_version                   = optional(string)
    }), {})
    default_action = object({
      authenticate_cognito = optional(object({
        user_pool_arn                       = string
        user_pool_client_id                 = string
        user_pool_domain                    = string
        on_unauthenticated_request          = optional(string, "authenticate")
        scope                               = optional(string, "openid")
        session_cookie_name                 = optional(string, "AWSELBAuthSessionCookie")
        session_timeout                     = optional(number, 604800)
        authentication_request_extra_params = optional(map(string), {})
      }))
      forward = optional(object({
        target_groups = map(object({
          weight = optional(number, 1)
        }))
        stickiness_duration = optional(number)
      }))
      redirect = optional(object({
        status_code = optional(string, "HTTP_301")
        protocol    = optional(string, "#{protocol}")
        host        = optional(string, "#{host}")
        port        = optional(string, "#{port}")
        path        = optional(string, "/#{path}")
        query       = optional(string, "#{query}")
      }))
      fixed_response = optional(object({
        content_type = string
        status_code  = string
        message_body = optional(string)
      }))
    })
    rules = optional(map(object({
      priority = number
      conditions = object({
        host_header = optional(object({
          values       = optional(set(string), [])
          regex_values = optional(set(string), [])
        }))
        path_pattern = optional(object({
          values       = optional(set(string), [])
          regex_values = optional(set(string), [])
        }))
        http_headers = optional(list(object({
          name         = string
          values       = optional(set(string), [])
          regex_values = optional(set(string), [])
        })), [])
        http_request_method = optional(set(string))
        query_strings = optional(list(object({
          key   = optional(string)
          value = string
        })), [])
        source_ip = optional(set(string))
      })
      action = object({
        authenticate_cognito = optional(object({
          user_pool_arn                       = string
          user_pool_client_id                 = string
          user_pool_domain                    = string
          on_unauthenticated_request          = optional(string, "authenticate")
          scope                               = optional(string, "openid")
          session_cookie_name                 = optional(string, "AWSELBAuthSessionCookie")
          session_timeout                     = optional(number, 604800)
          authentication_request_extra_params = optional(map(string), {})
        }))
        forward = optional(object({
          target_groups = map(object({
            weight = optional(number, 1)
          }))
          stickiness_duration = optional(number)
        }))
        redirect = optional(object({
          status_code = optional(string, "HTTP_301")
          protocol    = optional(string, "#{protocol}")
          host        = optional(string, "#{host}")
          port        = optional(string, "#{port}")
          path        = optional(string, "/#{path}")
          query       = optional(string, "#{query}")
        }))
        fixed_response = optional(object({
          content_type = string
          status_code  = string
          message_body = optional(string)
        }))
      })
      transforms = optional(object({
        host_header_rewrite = optional(object({
          regex   = string
          replace = string
        }))
        url_rewrite = optional(object({
          regex   = string
          replace = string
        }))
      }), {})
    })), {})
  }))
  default  = {}
  nullable = false

  validation {
    condition = alltrue(concat(
      [for key in keys(var.listeners) : can(regex("^[a-z][a-z0-9_]{0,30}$", key))],
      flatten([for listener in values(var.listeners) : [for key in concat(keys(listener.rules), keys(listener.additional_certificate_arns)) : can(regex("^[a-z][a-z0-9_]{0,30}$", key))]])
    ))
    error_message = "Invalid listener, rule or additional certificate keys: ${jsonencode(concat([for key in keys(var.listeners) : key if !can(regex("^[a-z][a-z0-9_]{0,30}$", key))], flatten([for listener_key, listener in var.listeners : [for key in concat(keys(listener.rules), keys(listener.additional_certificate_arns)) : "${listener_key}.${key}" if !can(regex("^[a-z][a-z0-9_]{0,30}$", key))]])))}. Allowed: ^[a-z][a-z0-9_]{0,30}$."
  }

  validation {
    condition = alltrue([
      for listener in values(var.listeners) : contains(["HTTP", "HTTPS"], listener.protocol) && listener.port >= 1 && listener.port <= 65535 && floor(listener.port) == listener.port
    ]) && length(distinct([for listener in values(var.listeners) : listener.port])) == length(var.listeners)
    error_message = "Invalid listener protocol or port: ${jsonencode({ for key, listener in var.listeners : key => "${listener.protocol}:${listener.port}" })}. Allowed: protocol HTTP or HTTPS, port 1 to 65535, each port used by one listener only."
  }

  validation {
    condition     = alltrue([for listener in values(var.listeners) : listener.protocol != "HTTPS" || listener.certificate_arn != null])
    error_message = "HTTPS listeners without certificate_arn: ${jsonencode([for key, listener in var.listeners : key if listener.protocol == "HTTPS" && listener.certificate_arn == null])}. Allowed: every HTTPS listener sets certificate_arn (an ACM certificate in this account and Region)."
  }

  validation {
    condition = alltrue([
      for listener in values(var.listeners) : listener.protocol == "HTTPS" || (
        listener.certificate_arn == null && length(listener.additional_certificate_arns) == 0 && listener.ssl_policy == null && listener.mutual_authentication == null &&
        alltrue([for value in values(listener.request_header_names) : value == null])
      )
    ])
    error_message = "HTTP listeners with TLS settings: ${jsonencode([for key, listener in var.listeners : key if listener.protocol != "HTTPS" && !(listener.certificate_arn == null && length(listener.additional_certificate_arns) == 0 && listener.ssl_policy == null && listener.mutual_authentication == null && alltrue([for value in values(listener.request_header_names) : value == null]))])}. Allowed: certificate_arn, additional_certificate_arns, ssl_policy, mutual_authentication and request_header_names only on HTTPS listeners."
  }

  validation {
    condition = alltrue(flatten([
      for listener in values(var.listeners) : [
        for arn in concat(listener.certificate_arn == null ? [] : [listener.certificate_arn], values(listener.additional_certificate_arns)) :
        can(regex("^arn:aws[a-z-]*:acm:[a-z0-9-]+:[0-9]{12}:certificate/[0-9a-f-]+$", arn))
      ]
    ]))
    error_message = "Invalid certificate ARNs: ${join(", ", flatten([for key, listener in var.listeners : [for arn in concat(listener.certificate_arn == null ? [] : [listener.certificate_arn], values(listener.additional_certificate_arns)) : "${key} (${arn})" if !can(regex("^arn:aws[a-z-]*:acm:[a-z0-9-]+:[0-9]{12}:certificate/[0-9a-f-]+$", arn))]]))}. Allowed: ACM certificate ARNs, arn:<partition>:acm:<region>:<account>:certificate/<id>."
  }

  validation {
    condition = alltrue([
      for listener in values(var.listeners) : listener.ssl_policy == null ? true : can(regex("^ELBSecurityPolicy-TLS13-1-[23]-[A-Za-z0-9-]+$", listener.ssl_policy)) && listener.ssl_policy != "ELBSecurityPolicy-TLS13-1-2-CNSA2-INTEROP3-FIPS-PQ-2026-07"
    ])
    error_message = "Disallowed ssl_policy: ${join(", ", [for key, listener in var.listeners : "${key} (${listener.ssl_policy})" if listener.ssl_policy == null ? false : !(can(regex("^ELBSecurityPolicy-TLS13-1-[23]-[A-Za-z0-9-]+$", listener.ssl_policy)) && listener.ssl_policy != "ELBSecurityPolicy-TLS13-1-2-CNSA2-INTEROP3-FIPS-PQ-2026-07")])}. Allowed: an ELB security policy whose name starts with ELBSecurityPolicy-TLS13-1-2- or ELBSecurityPolicy-TLS13-1-3-, except the backend-only ELBSecurityPolicy-TLS13-1-2-CNSA2-INTEROP3-FIPS-PQ-2026-07. Default ELBSecurityPolicy-TLS13-1-2-Res-PQ-2025-09."
  }

  validation {
    condition     = sum(concat([0], [for listener in values(var.listeners) : length(listener.additional_certificate_arns)])) <= 25
    error_message = "The listeners have ${sum(concat([0], [for listener in values(var.listeners) : length(listener.additional_certificate_arns)]))} additional certificates in total. Allowed: at most 25 per load balancer (AWS default quota, excluding default certificates)."
  }

  validation {
    condition = alltrue([
      for listener in values(var.listeners) : listener.mutual_authentication == null ? true : (
        contains(["off", "passthrough", "verify"], listener.mutual_authentication.mode) &&
        (listener.mutual_authentication.mode == "verify") == (listener.mutual_authentication.trust_store_arn != null) &&
        (listener.mutual_authentication.trust_store_arn == null ? true : can(regex("^arn:aws[a-z-]*:elasticloadbalancing:[a-z0-9-]+:[0-9]{12}:truststore/[A-Za-z0-9-]+/[0-9a-f]+$", listener.mutual_authentication.trust_store_arn)))
      )
    ])
    error_message = "Invalid mutual_authentication mode or trust store: ${join(", ", [for key, listener in var.listeners : "${key} (mode = ${listener.mutual_authentication.mode}, trust_store_arn = ${coalesce(listener.mutual_authentication.trust_store_arn, "null")})" if listener.mutual_authentication == null ? false : !(contains(["off", "passthrough", "verify"], listener.mutual_authentication.mode) && (listener.mutual_authentication.mode == "verify") == (listener.mutual_authentication.trust_store_arn != null) && (listener.mutual_authentication.trust_store_arn == null ? true : can(regex("^arn:aws[a-z-]*:elasticloadbalancing:[a-z0-9-]+:[0-9]{12}:truststore/[A-Za-z0-9-]+/[0-9a-f]+$", listener.mutual_authentication.trust_store_arn))))])}. Allowed: mode off, passthrough or verify; verify needs trust_store_arn (an ELB trust store ARN) and the other modes forbid it."
  }

  validation {
    condition = alltrue([
      for listener in values(var.listeners) : listener.mutual_authentication == null ? true : (
        listener.mutual_authentication.mode == "verify" ? (listener.mutual_authentication.advertise_trust_store_ca_names == null ? true : contains(["on", "off"], listener.mutual_authentication.advertise_trust_store_ca_names)) :
        listener.mutual_authentication.advertise_trust_store_ca_names == null && listener.mutual_authentication.ignore_client_certificate_expiry == null
      )
    ])
    error_message = "advertise_trust_store_ca_names or ignore_client_certificate_expiry set without mode = verify, or with an invalid value: ${jsonencode([for key, listener in var.listeners : key if listener.mutual_authentication == null ? false : !(listener.mutual_authentication.mode == "verify" ? (listener.mutual_authentication.advertise_trust_store_ca_names == null ? true : contains(["on", "off"], listener.mutual_authentication.advertise_trust_store_ca_names)) : listener.mutual_authentication.advertise_trust_store_ca_names == null && listener.mutual_authentication.ignore_client_certificate_expiry == null)])}. Allowed: both only with mode = verify; advertise_trust_store_ca_names on or off."
  }

  validation {
    condition     = length([for listener in values(var.listeners) : listener if try(listener.mutual_authentication.mode, "off") == "verify"]) <= 2
    error_message = "Listeners in mutual_authentication verify mode: ${jsonencode([for key, listener in var.listeners : key if try(listener.mutual_authentication.mode, "off") == "verify"])}. Allowed: at most 2 per load balancer (AWS limit, not adjustable)."
  }

  validation {
    condition = alltrue(flatten([
      for listener in values(var.listeners) : [
        for action in concat([listener.default_action], [for rule in values(listener.rules) : rule.action]) :
        (action.forward != null ? 1 : 0) + (action.redirect != null ? 1 : 0) + (action.fixed_response != null ? 1 : 0) == 1
      ]
    ]))
    error_message = "Actions without exactly one of forward, redirect or fixed_response: ${jsonencode(flatten([for key, listener in var.listeners : concat((listener.default_action.forward != null ? 1 : 0) + (listener.default_action.redirect != null ? 1 : 0) + (listener.default_action.fixed_response != null ? 1 : 0) == 1 ? [] : ["${key}.default_action"], [for rule_key, rule in listener.rules : "${key}.rules.${rule_key}.action" if(rule.action.forward != null ? 1 : 0) + (rule.action.redirect != null ? 1 : 0) + (rule.action.fixed_response != null ? 1 : 0) != 1])]))}. Allowed: exactly one of forward, redirect, fixed_response per action; authenticate_cognito, when set, runs before it."
  }

  # This rule also keeps GRPC target groups behind HTTPS listeners: AWS allows GRPC only with HTTPS
  # listeners, and a non-HTTPS listener here cannot forward at all, so no separate GRPC check is needed.
  validation {
    condition = alltrue(flatten([
      for listener in values(var.listeners) : [
        for action in concat([listener.default_action], [for rule in values(listener.rules) : rule.action]) :
        listener.protocol == "HTTPS" || action.forward == null
      ]
    ]))
    error_message = "HTTP listeners that forward: ${jsonencode([for key, listener in var.listeners : key if listener.protocol != "HTTPS" && anytrue([for action in concat([listener.default_action], [for rule in values(listener.rules) : rule.action]) : action.forward != null])])}. Allowed: HTTP listeners only redirect (for example to HTTPS) or return a fixed response; forward on HTTPS listeners."
  }

  validation {
    condition = alltrue(flatten([
      for listener in values(var.listeners) : [
        for action in concat([listener.default_action], [for rule in values(listener.rules) : rule.action]) :
        listener.protocol == "HTTPS" || action.authenticate_cognito == null
      ]
    ]))
    error_message = "authenticate_cognito on non-HTTPS listeners: ${jsonencode([for key, listener in var.listeners : key if listener.protocol != "HTTPS" && anytrue([for action in concat([listener.default_action], [for rule in values(listener.rules) : rule.action]) : action.authenticate_cognito != null])])}. Allowed: authenticate actions only on HTTPS listeners."
  }

  validation {
    condition = alltrue(flatten([
      for listener in values(var.listeners) : [
        for action in concat([listener.default_action], [for rule in values(listener.rules) : rule.action]) :
        action.forward == null ? true : length(action.forward.target_groups) >= 1 && length(action.forward.target_groups) <= 5
      ]
    ]))
    error_message = "forward actions with ${jsonencode(flatten([for key, listener in var.listeners : [for action in concat([listener.default_action], [for rule in values(listener.rules) : rule.action]) : "${key}: ${length(action.forward.target_groups)} target groups" if action.forward == null ? false : length(action.forward.target_groups) < 1 || length(action.forward.target_groups) > 5]]))}. Allowed: 1 to 5 target groups per forward action (AWS limit, not adjustable)."
  }

  validation {
    condition = alltrue(flatten([
      for listener in values(var.listeners) : [
        for action in concat([listener.default_action], [for rule in values(listener.rules) : rule.action]) :
        action.forward == null ? true : alltrue([for target_group in values(action.forward.target_groups) : target_group.weight >= 0 && target_group.weight <= 999 && floor(target_group.weight) == target_group.weight]) && (action.forward.stickiness_duration == null ? true : action.forward.stickiness_duration >= 1 && action.forward.stickiness_duration <= 604800)
      ]
    ]))
    error_message = "forward actions with invalid weights or stickiness_duration: ${join("; ", [for key, problems in {
      for item in flatten([
        for listener_key, listener in var.listeners : concat(
          [{ key = "${listener_key}.default_action", action = listener.default_action }],
          [for rule_key, rule in listener.rules : { key = "${listener_key}.rules.${rule_key}.action", action = rule.action }]
        )
        ]) : item.key => item.action.forward == null ? [] : concat(
        [for target_group_key, target_group in item.action.forward.target_groups : "forward.target_groups.${target_group_key}.weight = ${target_group.weight}" if !(target_group.weight >= 0 && target_group.weight <= 999 && floor(target_group.weight) == target_group.weight)],
        item.action.forward.stickiness_duration == null ? [] : item.action.forward.stickiness_duration >= 1 && item.action.forward.stickiness_duration <= 604800 ? [] : ["forward.stickiness_duration = ${item.action.forward.stickiness_duration}"]
      )
    } : "${key} (${join(", ", problems)})" if length(problems) > 0])}. Allowed: weight a whole number from 0 to 999; stickiness_duration 1 to 604800 s or null (off)."
  }

  validation {
    condition = alltrue(flatten([
      for listener in values(var.listeners) : [
        for action in concat([listener.default_action], [for rule in values(listener.rules) : rule.action]) :
        action.forward == null ? true : alltrue([for key in keys(action.forward.target_groups) : contains(keys(var.target_groups), key)])
      ]
    ]))
    error_message = "forward actions name unknown target groups: ${jsonencode(distinct(flatten([for listener in values(var.listeners) : [for action in concat([listener.default_action], [for rule in values(listener.rules) : rule.action]) : action.forward == null ? [] : [for key in keys(action.forward.target_groups) : key if !contains(keys(var.target_groups), key)]]])))}. Allowed: keys of target_groups: ${jsonencode(keys(var.target_groups))}."
  }

  validation {
    condition = alltrue(flatten([
      for listener in values(var.listeners) : [
        for action in concat([listener.default_action], [for rule in values(listener.rules) : rule.action]) :
        action.redirect == null ? true : (
          contains(["HTTP_301", "HTTP_302"], action.redirect.status_code) &&
          contains(["HTTP", "HTTPS", "#{protocol}"], action.redirect.protocol) &&
          (action.redirect.port == "#{port}" || can(regex("^[0-9]{1,5}$", action.redirect.port)) && try(tonumber(action.redirect.port) >= 1 && tonumber(action.redirect.port) <= 65535, false)) &&
          startswith(action.redirect.path, "/")
        )
      ]
    ]))
    error_message = "Invalid redirect actions: ${join("; ", [for key, problems in {
      for item in flatten([
        for listener_key, listener in var.listeners : concat(
          [{ key = "${listener_key}.default_action", action = listener.default_action }],
          [for rule_key, rule in listener.rules : { key = "${listener_key}.rules.${rule_key}.action", action = rule.action }]
        )
        ]) : item.key => item.action.redirect == null ? [] : [
        for check in [
          { field = "status_code", ok = contains(["HTTP_301", "HTTP_302"], item.action.redirect.status_code) },
          { field = "protocol", ok = contains(["HTTP", "HTTPS", "#{protocol}"], item.action.redirect.protocol) },
          { field = "port", ok = item.action.redirect.port == "#{port}" || can(regex("^[0-9]{1,5}$", item.action.redirect.port)) && try(tonumber(item.action.redirect.port) >= 1 && tonumber(item.action.redirect.port) <= 65535, false) },
          { field = "path", ok = startswith(item.action.redirect.path, "/") },
        ] : "redirect.${check.field} = ${jsonencode(item.action.redirect[check.field])}" if !check.ok
      ]
    } : "${key} (${join(", ", problems)})" if length(problems) > 0])}. Allowed: status_code HTTP_301 or HTTP_302; protocol HTTP, HTTPS or #{protocol}; port 1 to 65535 or #{port}; path starting with /."
  }

  validation {
    condition = alltrue(flatten([
      for listener in values(var.listeners) : [
        for action in concat([listener.default_action], [for rule in values(listener.rules) : rule.action]) :
        action.fixed_response == null ? true : (
          contains(["text/plain", "text/css", "text/html", "application/javascript", "application/json"], action.fixed_response.content_type) &&
          can(regex("^[245][0-9]{2}$", action.fixed_response.status_code)) &&
          (action.fixed_response.message_body == null ? true : length(action.fixed_response.message_body) <= 1024)
        )
      ]
    ]))
    error_message = "Invalid fixed_response actions: ${join("; ", [for key, problems in {
      for item in flatten([
        for listener_key, listener in var.listeners : concat(
          [{ key = "${listener_key}.default_action", action = listener.default_action }],
          [for rule_key, rule in listener.rules : { key = "${listener_key}.rules.${rule_key}.action", action = rule.action }]
        )
        ]) : item.key => item.action.fixed_response == null ? [] : concat(
        contains(["text/plain", "text/css", "text/html", "application/javascript", "application/json"], item.action.fixed_response.content_type) ? [] : ["fixed_response.content_type = ${jsonencode(item.action.fixed_response.content_type)}"],
        can(regex("^[245][0-9]{2}$", item.action.fixed_response.status_code)) ? [] : ["fixed_response.status_code = ${jsonencode(item.action.fixed_response.status_code)}"],
        item.action.fixed_response.message_body == null ? [] : length(item.action.fixed_response.message_body) <= 1024 ? [] : ["fixed_response.message_body has ${length(item.action.fixed_response.message_body)} characters"]
      )
    } : "${key} (${join(", ", problems)})" if length(problems) > 0])}. Allowed: content_type text/plain, text/css, text/html, application/javascript or application/json; status_code 2XX, 4XX or 5XX; message_body at most 1024 characters."
  }

  validation {
    condition = alltrue(flatten([
      for listener in values(var.listeners) : [
        for action in concat([listener.default_action], [for rule in values(listener.rules) : rule.action]) :
        action.authenticate_cognito == null ? true : (
          can(regex("^arn:aws[a-z-]*:cognito-idp:[a-z0-9-]+:[0-9]{12}:userpool/[a-z0-9-]+_[A-Za-z0-9]+$", action.authenticate_cognito.user_pool_arn)) &&
          length(trimspace(action.authenticate_cognito.user_pool_client_id)) > 0 &&
          length(trimspace(action.authenticate_cognito.user_pool_domain)) > 0 &&
          contains(["deny", "allow", "authenticate"], action.authenticate_cognito.on_unauthenticated_request) &&
          action.authenticate_cognito.session_timeout >= 1 && action.authenticate_cognito.session_timeout <= 604800 &&
          length(action.authenticate_cognito.authentication_request_extra_params) <= 10
        )
      ]
    ]))
    error_message = "Invalid authenticate_cognito actions: ${join("; ", [for key, problems in {
      for item in flatten([
        for listener_key, listener in var.listeners : concat(
          [{ key = "${listener_key}.default_action", action = listener.default_action }],
          [for rule_key, rule in listener.rules : { key = "${listener_key}.rules.${rule_key}.action", action = rule.action }]
        )
        ]) : item.key => item.action.authenticate_cognito == null ? [] : [
        for check in [
          { field = "user_pool_arn", ok = can(regex("^arn:aws[a-z-]*:cognito-idp:[a-z0-9-]+:[0-9]{12}:userpool/[a-z0-9-]+_[A-Za-z0-9]+$", item.action.authenticate_cognito.user_pool_arn)) },
          { field = "user_pool_client_id", ok = length(trimspace(item.action.authenticate_cognito.user_pool_client_id)) > 0 },
          { field = "user_pool_domain", ok = length(trimspace(item.action.authenticate_cognito.user_pool_domain)) > 0 },
          { field = "on_unauthenticated_request", ok = contains(["deny", "allow", "authenticate"], item.action.authenticate_cognito.on_unauthenticated_request) },
          { field = "session_timeout", ok = item.action.authenticate_cognito.session_timeout >= 1 && item.action.authenticate_cognito.session_timeout <= 604800 },
          { field = "authentication_request_extra_params", ok = length(item.action.authenticate_cognito.authentication_request_extra_params) <= 10 },
        ] : "authenticate_cognito.${check.field} = ${jsonencode(item.action.authenticate_cognito[check.field])}" if !check.ok
      ]
    } : "${key} (${join(", ", problems)})" if length(problems) > 0])}. Allowed: user_pool_arn a Cognito user pool ARN; non-empty user_pool_client_id and user_pool_domain; on_unauthenticated_request deny, allow or authenticate; session_timeout 1 to 604800 s; at most 10 authentication_request_extra_params."
  }

  validation {
    condition = alltrue([
      for listener in values(var.listeners) :
      alltrue([for rule in values(listener.rules) : rule.priority >= 1 && rule.priority <= 50000 && floor(rule.priority) == rule.priority]) &&
      length(distinct([for rule in values(listener.rules) : rule.priority])) == length(listener.rules)
    ])
    error_message = "Invalid or repeated rule priorities: ${jsonencode({ for key, listener in var.listeners : key => { for rule_key, rule in listener.rules : rule_key => rule.priority } if !(alltrue([for rule in values(listener.rules) : rule.priority >= 1 && rule.priority <= 50000 && floor(rule.priority) == rule.priority]) && length(distinct([for rule in values(listener.rules) : rule.priority])) == length(listener.rules)) })}. Allowed: whole numbers from 1 to 50000, unique within each listener."
  }

  validation {
    condition = alltrue(flatten([
      for listener in values(var.listeners) : [
        for rule in values(listener.rules) :
        (rule.conditions.host_header == null ? 0 : 1) + (rule.conditions.path_pattern == null ? 0 : 1) + (rule.conditions.http_request_method == null ? 0 : 1) + (rule.conditions.source_ip == null ? 0 : 1) + length(rule.conditions.http_headers) + (length(rule.conditions.query_strings) == 0 ? 0 : 1) >= 1
      ]
    ]))
    error_message = "Rules without conditions: ${jsonencode(flatten([for key, listener in var.listeners : [for rule_key, rule in listener.rules : "${key}.${rule_key}" if(rule.conditions.host_header == null ? 0 : 1) + (rule.conditions.path_pattern == null ? 0 : 1) + (rule.conditions.http_request_method == null ? 0 : 1) + (rule.conditions.source_ip == null ? 0 : 1) + length(rule.conditions.http_headers) + (length(rule.conditions.query_strings) == 0 ? 0 : 1) == 0]]))}. Allowed: at least one of host_header, path_pattern, http_headers, http_request_method, query_strings, source_ip."
  }

  validation {
    condition = alltrue(flatten([
      for listener in values(var.listeners) : [
        for rule in values(listener.rules) :
        (rule.conditions.host_header == null ? 0 : length(rule.conditions.host_header.values) + length(rule.conditions.host_header.regex_values)) +
        (rule.conditions.path_pattern == null ? 0 : length(rule.conditions.path_pattern.values) + length(rule.conditions.path_pattern.regex_values)) +
        (rule.conditions.http_request_method == null ? 0 : length(rule.conditions.http_request_method)) +
        (rule.conditions.source_ip == null ? 0 : length(rule.conditions.source_ip)) +
        sum(concat([0], [for header in rule.conditions.http_headers : length(header.values) + length(header.regex_values)])) +
        length(rule.conditions.query_strings) <= 5
      ]
    ]))
    error_message = "Rules with more than 5 condition values: ${jsonencode(flatten([for key, listener in var.listeners : [for rule_key, rule in listener.rules : "${key}.${rule_key}" if(rule.conditions.host_header == null ? 0 : length(rule.conditions.host_header.values) + length(rule.conditions.host_header.regex_values)) + (rule.conditions.path_pattern == null ? 0 : length(rule.conditions.path_pattern.values) + length(rule.conditions.path_pattern.regex_values)) + (rule.conditions.http_request_method == null ? 0 : length(rule.conditions.http_request_method)) + (rule.conditions.source_ip == null ? 0 : length(rule.conditions.source_ip)) + sum(concat([0], [for header in rule.conditions.http_headers : length(header.values) + length(header.regex_values)])) + length(rule.conditions.query_strings) > 5]]))}. Allowed: at most 5 condition values per rule across all its conditions (AWS limit, not adjustable)."
  }

  validation {
    condition = alltrue(flatten([
      for listener in values(var.listeners) : [
        for rule in values(listener.rules) : concat(
          [for match in concat(rule.conditions.host_header == null ? [] : [rule.conditions.host_header], rule.conditions.path_pattern == null ? [] : [rule.conditions.path_pattern]) : (length(match.values) > 0) != (length(match.regex_values) > 0)],
          [for header in rule.conditions.http_headers : (length(header.values) > 0) != (length(header.regex_values) > 0)],
          [rule.conditions.http_request_method == null ? true : length(rule.conditions.http_request_method) > 0],
          [rule.conditions.source_ip == null ? true : length(rule.conditions.source_ip) > 0]
        )
      ]
    ]))
    error_message = "Rule conditions must set values or regex_values, not both and not neither: ${jsonencode(flatten([for key, listener in var.listeners : [for rule_key, rule in listener.rules : "${key}.${rule_key}" if !alltrue(concat([for match in concat(rule.conditions.host_header == null ? [] : [rule.conditions.host_header], rule.conditions.path_pattern == null ? [] : [rule.conditions.path_pattern]) : (length(match.values) > 0) != (length(match.regex_values) > 0)], [for header in rule.conditions.http_headers : (length(header.values) > 0) != (length(header.regex_values) > 0)], [rule.conditions.http_request_method == null ? true : length(rule.conditions.http_request_method) > 0], [rule.conditions.source_ip == null ? true : length(rule.conditions.source_ip) > 0]))]]))}. Allowed: host_header, path_pattern and each http_headers entry with exactly one of values or regex_values; http_request_method and source_ip non-empty when set."
  }

  validation {
    condition = alltrue([
      for listener in values(var.listeners) :
      (listener.response_headers.x_content_type_options == null ? true : listener.response_headers.x_content_type_options == "nosniff") &&
      (listener.response_headers.access_control_allow_credentials == null ? true : listener.response_headers.access_control_allow_credentials == "true") &&
      (listener.response_headers.x_frame_options == null ? true : can(regex("^(DENY|SAMEORIGIN|ALLOW-FROM https?://.+)$", listener.response_headers.x_frame_options))) &&
      (listener.response_headers.access_control_max_age == null ? true : can(regex("^[0-9]{1,5}$", listener.response_headers.access_control_max_age)) && try(tonumber(listener.response_headers.access_control_max_age) <= 86400, false))
    ])
    error_message = "Invalid response_headers: ${join("; ", [for key, problems in {
      for key, listener in var.listeners : key => [
        for check in [
          { field = "x_content_type_options", ok = listener.response_headers.x_content_type_options == null ? true : listener.response_headers.x_content_type_options == "nosniff" },
          { field = "access_control_allow_credentials", ok = listener.response_headers.access_control_allow_credentials == null ? true : listener.response_headers.access_control_allow_credentials == "true" },
          { field = "x_frame_options", ok = listener.response_headers.x_frame_options == null ? true : can(regex("^(DENY|SAMEORIGIN|ALLOW-FROM https?://.+)$", listener.response_headers.x_frame_options)) },
          { field = "access_control_max_age", ok = listener.response_headers.access_control_max_age == null ? true : can(regex("^[0-9]{1,5}$", listener.response_headers.access_control_max_age)) && try(tonumber(listener.response_headers.access_control_max_age) <= 86400, false) },
        ] : "response_headers.${check.field} = ${jsonencode(listener.response_headers[check.field])}" if !check.ok
      ]
    } : "${key} (${join(", ", problems)})" if length(problems) > 0])}. Allowed: x_content_type_options nosniff; access_control_allow_credentials \"true\"; x_frame_options DENY, SAMEORIGIN or ALLOW-FROM <url>; access_control_max_age 0 to 86400."
  }
}

variable "alarms" {
  description = "CloudWatch alarms, off by default. Set create = true to create them. disabled skips single alarm keys. thresholds overrides a default threshold by key. Keys: elb_5xx, target_5xx, rejected_connections, target_connection_errors, auth_errors (only with an authenticate action), and per target group unhealthy_hosts__<key> (health checks on), target_response_time__<key>, lambda_user_errors__<key> and lambda_internal_errors__<key> (lambda only)."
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
    error_message = "alarms.sns_topic_arn is \"${coalesce(var.alarms.sns_topic_arn, "null")}\". Allowed: null or an SNS topic ARN (arn:<partition>:sns:<region>:<12-digit account>:<topic>)."
  }

  validation {
    condition     = alltrue([for key in keys(var.alarms.thresholds) : contains(keys(local.alarm_catalog), key)])
    error_message = "alarms.thresholds has unknown keys ${jsonencode([for key in keys(var.alarms.thresholds) : key if !contains(keys(local.alarm_catalog), key)])}. Allowed keys for this configuration: ${jsonencode(keys(local.alarm_catalog))}."
  }

  validation {
    condition     = alltrue([for key in var.alarms.disabled : contains(keys(local.alarm_catalog), key)])
    error_message = "alarms.disabled has unknown keys ${jsonencode([for key in var.alarms.disabled : key if !contains(keys(local.alarm_catalog), key)])}. Allowed keys for this configuration: ${jsonencode(keys(local.alarm_catalog))}."
  }
}
