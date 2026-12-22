variable "application" {
  description = "Application name. First part of the rendered name and the Application tag. Letters, digits and hyphens; starts and ends with a letter or digit."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-zA-Z0-9]([a-zA-Z0-9-]*[a-zA-Z0-9])?$", var.application))
    error_message = "application \"${var.application}\" must match ^[a-zA-Z0-9]([a-zA-Z0-9-]*[a-zA-Z0-9])?$ (letters, digits and hyphens, no leading or trailing hyphen)."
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
  description = "Name of this accelerator within the application. Letters, digits and hyphens; starts and ends with a letter or digit. The rendered name <application>-<environment>-<name> is at most 64 characters."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-zA-Z0-9]([a-zA-Z0-9-]*[a-zA-Z0-9])?$", var.name))
    error_message = "name \"${var.name}\" must match ^[a-zA-Z0-9]([a-zA-Z0-9-]*[a-zA-Z0-9])?$ (letters, digits and hyphens, no leading or trailing hyphen)."
  }

  validation {
    condition     = length("${var.application}-${var.environment}-${var.name}") <= 64
    error_message = "The rendered accelerator name \"${var.application}-${var.environment}-${var.name}\" has ${length("${var.application}-${var.environment}-${var.name}")} characters. Allowed: at most 64 (Global Accelerator CreateAccelerator Name limit). Shorten application or name."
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
    error_message = "tags keys must be 1 to 128 characters and values at most 256 characters. Invalid keys: ${join(", ", [for k, v in var.tags : k if !(length(k) >= 1 && length(k) <= 128 && length(v) <= 256)])}."
  }
}

variable "accelerator" {
  description = "Accelerator settings: enabled, ip_address_type (IPV4 or DUAL_STACK) and ip_addresses (one or two BYOIP IPv4 addresses from your own pool; empty lets AWS assign the static IPs). Changing ip_addresses replaces the accelerator and its static IPs."
  type = object({
    enabled         = optional(bool, true)
    ip_address_type = optional(string, "IPV4")
    ip_addresses    = optional(list(string), [])
  })
  default  = {}
  nullable = false

  validation {
    condition     = contains(["IPV4", "DUAL_STACK"], var.accelerator.ip_address_type)
    error_message = "accelerator.ip_address_type \"${var.accelerator.ip_address_type}\" is not allowed. Allowed values: IPV4, DUAL_STACK."
  }

  validation {
    condition = length(var.accelerator.ip_addresses) <= 2 && alltrue([
      for ip in var.accelerator.ip_addresses : can(regex("^((25[0-5]|2[0-4][0-9]|1[0-9]{2}|[1-9]?[0-9])\\.){3}(25[0-5]|2[0-4][0-9]|1[0-9]{2}|[1-9]?[0-9])$", ip))
    ])
    error_message = "accelerator.ip_addresses ${jsonencode(var.accelerator.ip_addresses)} is not allowed. Allowed: an empty list, or one or two IPv4 addresses from a BYOIP pool."
  }
}

variable "flow_logs" {
  description = "Flow logs to an S3 bucket the caller owns. On by default: set s3_bucket, or set enabled = false to opt out. s3_prefix defaults to the rendered name. The bucket must allow delivery.logs.amazonaws.com (see the flow_logs_bucket_policy_json output)."
  type = object({
    enabled   = optional(bool, true)
    s3_bucket = optional(string)
    s3_prefix = optional(string)
  })
  default  = {}
  nullable = false

  validation {
    condition     = !var.flow_logs.enabled || var.flow_logs.s3_bucket != null
    error_message = "flow_logs.enabled is true (the default) but flow_logs.s3_bucket is null. Set flow_logs.s3_bucket to a bucket you own, or set flow_logs.enabled = false to opt out of flow logs."
  }

  validation {
    condition     = var.flow_logs.s3_bucket == null || (can(regex("^[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]$", coalesce(var.flow_logs.s3_bucket, "x"))) && !strcontains(coalesce(var.flow_logs.s3_bucket, "x"), ".."))
    error_message = "flow_logs.s3_bucket \"${coalesce(var.flow_logs.s3_bucket, "null")}\" is not a valid S3 bucket name. Allowed: 3 to 63 lowercase letters, digits, hyphens and periods, starting and ending with a letter or digit, no \"..\". Pass the bucket name, not its ARN."
  }

  validation {
    condition     = var.flow_logs.s3_prefix == null || can(regex("^[^/].{0,253}[^/]$|^[^/]$", coalesce(var.flow_logs.s3_prefix, "x")))
    error_message = "flow_logs.s3_prefix \"${coalesce(var.flow_logs.s3_prefix, "null")}\" is not allowed. Allowed: null (the rendered name) or 1 to 255 characters that do not start or end with \"/\" (a leading or trailing slash gives a double slash in the log path)."
  }
}

variable "listeners" {
  description = "Listeners keyed by a stable key. Each has a protocol (TCP or UDP), client_affinity (NONE or SOURCE_IP), 1 to 10 port_ranges and endpoint_groups keyed by AWS Region name. Each endpoint group has endpoints keyed by a stable key (arn of an ALB, NLB, EC2 instance or Elastic IP allocation, weight 0 to 255, client_ip_preservation_enabled, attachment_arn for cross-account endpoints), health_check (used for EC2 instance and Elastic IP endpoints only), traffic_dial_percentage and port_overrides. See the README for every field and its checks."
  type = map(object({
    protocol        = string
    client_affinity = optional(string, "NONE")
    port_ranges = list(object({
      from_port = number
      to_port   = number
    }))
    endpoint_groups = map(object({
      endpoints = optional(map(object({
        arn                            = string
        weight                         = optional(number, 128)
        client_ip_preservation_enabled = optional(bool)
        attachment_arn                 = optional(string)
      })), {})
      health_check = optional(object({
        protocol         = optional(string, "TCP")
        port             = optional(number)
        path             = optional(string)
        interval_seconds = optional(number, 30)
        threshold_count  = optional(number, 3)
      }), {})
      traffic_dial_percentage = optional(number, 100)
      port_overrides = optional(list(object({
        listener_port = number
        endpoint_port = number
      })), [])
    }))
  }))
  nullable = false

  validation {
    condition     = length(var.listeners) >= 1 && length(var.listeners) <= 10
    error_message = "listeners has ${length(var.listeners)} entries. Allowed: 1 to 10 (Global Accelerator default quota of listeners per accelerator)."
  }

  validation {
    condition     = alltrue([for k in keys(var.listeners) : can(regex("^[a-z0-9][a-z0-9_-]{0,62}$", k))])
    error_message = "listeners keys ${jsonencode([for k in keys(var.listeners) : k if !can(regex("^[a-z0-9][a-z0-9_-]{0,62}$", k))])} are invalid. Allowed: ^[a-z0-9][a-z0-9_-]{0,62}$."
  }

  validation {
    condition     = alltrue([for l in values(var.listeners) : contains(["TCP", "UDP"], l.protocol)])
    error_message = "listeners protocol is not allowed for ${jsonencode([for k, l in var.listeners : k if !contains(["TCP", "UDP"], l.protocol)])}. Allowed values: TCP, UDP."
  }

  validation {
    condition     = alltrue([for l in values(var.listeners) : contains(["NONE", "SOURCE_IP"], l.client_affinity)])
    error_message = "listeners client_affinity is not allowed for ${jsonencode([for k, l in var.listeners : k if !contains(["NONE", "SOURCE_IP"], l.client_affinity)])}. Allowed values: NONE, SOURCE_IP."
  }

  validation {
    condition     = alltrue([for l in values(var.listeners) : length(l.port_ranges) >= 1 && length(l.port_ranges) <= 10])
    error_message = "listeners ${jsonencode([for k, l in var.listeners : k if !(length(l.port_ranges) >= 1 && length(l.port_ranges) <= 10)])} have a port_ranges count outside 1 to 10 (CreateListener PortRanges limit)."
  }

  validation {
    condition = alltrue(flatten([
      for l in values(var.listeners) : [
        for p in l.port_ranges : p.from_port >= 1 && p.from_port <= 65535 && p.to_port >= 1 && p.to_port <= 65535 && floor(p.from_port) == p.from_port && floor(p.to_port) == p.to_port
      ]
    ]))
    error_message = "listeners port_ranges ${jsonencode(flatten([for k, l in var.listeners : [for p in l.port_ranges : "${k}: ${p.from_port}-${p.to_port}" if !(p.from_port >= 1 && p.from_port <= 65535 && p.to_port >= 1 && p.to_port <= 65535 && floor(p.from_port) == p.from_port && floor(p.to_port) == p.to_port)]]))} are out of range. Allowed: whole numbers from 1 to 65535."
  }

  validation {
    condition     = alltrue(flatten([for l in values(var.listeners) : [for p in l.port_ranges : p.from_port <= p.to_port]]))
    error_message = "listeners port_ranges ${jsonencode(flatten([for k, l in var.listeners : [for p in l.port_ranges : "${k}: ${p.from_port}-${p.to_port}" if p.from_port > p.to_port]]))} have from_port greater than to_port. Allowed: from_port <= to_port."
  }

  validation {
    condition = alltrue(flatten([
      for a in flatten([for k, l in var.listeners : [for i, p in l.port_ranges : { id = "${k}[${i}]", protocol = l.protocol, from = p.from_port, to = p.to_port }]]) : [
        for b in flatten([for k, l in var.listeners : [for i, p in l.port_ranges : { id = "${k}[${i}]", protocol = l.protocol, from = p.from_port, to = p.to_port }]]) :
        a.id == b.id || a.protocol != b.protocol || a.to < b.from || b.to < a.from
      ]
    ]))
    error_message = "listeners port_ranges overlap for the same protocol: ${jsonencode(distinct(flatten([for a in flatten([for k, l in var.listeners : [for i, p in l.port_ranges : { id = "${k}[${i}]", protocol = l.protocol, from = p.from_port, to = p.to_port }]]) : [for b in flatten([for k, l in var.listeners : [for i, p in l.port_ranges : { id = "${k}[${i}]", protocol = l.protocol, from = p.from_port, to = p.to_port }]]) : join(" and ", sort([a.id, b.id])) if !(a.id == b.id || a.protocol != b.protocol || a.to < b.from || b.to < a.from)]])))}. Allowed: port ranges unique per protocol across the accelerator."
  }

  validation {
    condition     = alltrue([for l in values(var.listeners) : length(l.endpoint_groups) >= 1])
    error_message = "listeners ${jsonencode([for k, l in var.listeners : k if length(l.endpoint_groups) < 1])} have no endpoint_groups. Allowed: at least one endpoint group per listener."
  }

  validation {
    condition     = sum(concat([0], [for l in values(var.listeners) : length(l.endpoint_groups)])) <= 42
    error_message = "listeners have ${sum(concat([0], [for l in values(var.listeners) : length(l.endpoint_groups)]))} endpoint groups in total. Allowed: at most 42 per accelerator across all listeners (Global Accelerator quota, not adjustable)."
  }

  validation {
    condition     = alltrue(flatten([for l in values(var.listeners) : [for r in keys(l.endpoint_groups) : can(regex("^[a-z]{2}(-[a-z]+)+-[0-9]+$", r))]]))
    error_message = "listeners endpoint_groups keys ${jsonencode(flatten([for k, l in var.listeners : [for r in keys(l.endpoint_groups) : "${k}/${r}" if !can(regex("^[a-z]{2}(-[a-z]+)+-[0-9]+$", r))]]))} are not AWS Region names. Key each endpoint group by its Region, for example us-east-1."
  }

  validation {
    condition     = alltrue(flatten([for l in values(var.listeners) : [for g in values(l.endpoint_groups) : length(g.endpoints) <= 10]]))
    error_message = "endpoint groups ${jsonencode(flatten([for k, l in var.listeners : [for r, g in l.endpoint_groups : "${k}/${r}" if length(g.endpoints) > 10]]))} have more than 10 endpoints. Allowed: at most 10 (CreateEndpointGroup EndpointConfigurations limit)."
  }

  validation {
    condition = alltrue(flatten([
      for l in values(var.listeners) : [
        for g in values(l.endpoint_groups) : [
          for e in values(g.endpoints) : can(regex("^arn:aws[a-z-]*:(elasticloadbalancing:[a-z0-9-]+:[0-9]{12}:loadbalancer/(app|net)/[A-Za-z0-9-]{1,32}/[0-9a-f]{16}|ec2:[a-z0-9-]+:[0-9]{12}:(instance/i-[0-9a-f]{8,17}|elastic-ip/eipalloc-[0-9a-f]{8,17}))$", e.arn))
        ]
      ]
    ]))
    error_message = "endpoint arn values ${jsonencode(flatten([for k, l in var.listeners : [for r, g in l.endpoint_groups : [for ek, e in g.endpoints : "${k}/${r}/${ek}: ${e.arn}" if !can(regex("^arn:aws[a-z-]*:(elasticloadbalancing:[a-z0-9-]+:[0-9]{12}:loadbalancer/(app|net)/[A-Za-z0-9-]{1,32}/[0-9a-f]{16}|ec2:[a-z0-9-]+:[0-9]{12}:(instance/i-[0-9a-f]{8,17}|elastic-ip/eipalloc-[0-9a-f]{8,17}))$", e.arn))]]]))} are not supported. Allowed: an Application or Network Load Balancer ARN (loadbalancer/app/ or loadbalancer/net/), an EC2 instance ARN (instance/i-...) or an Elastic IP ARN (elastic-ip/eipalloc-...)."
  }

  validation {
    condition = alltrue(flatten([
      for l in values(var.listeners) : [
        for r, g in l.endpoint_groups : [
          for e in values(g.endpoints) : try(split(":", e.arn)[3], "") == r
        ]
      ]
    ]))
    error_message = "endpoints ${jsonencode(flatten([for k, l in var.listeners : [for r, g in l.endpoint_groups : [for ek, e in g.endpoints : "${k}/${r}/${ek} is in ${try(split(":", e.arn)[3], "?")}" if try(split(":", e.arn)[3], "") != r]]]))} are not in their endpoint group's Region. Allowed: every endpoint ARN in the Region the endpoint group is keyed by."
  }

  validation {
    condition = alltrue(flatten([
      for l in values(var.listeners) : [
        for g in values(l.endpoint_groups) : length(distinct([for e in values(g.endpoints) : e.arn])) == length(g.endpoints)
      ]
    ]))
    error_message = "endpoint groups ${jsonencode(flatten([for k, l in var.listeners : [for r, g in l.endpoint_groups : "${k}/${r}" if length(distinct([for e in values(g.endpoints) : e.arn])) != length(g.endpoints)]]))} list the same endpoint arn more than once. Allowed: each endpoint once per endpoint group."
  }

  validation {
    condition = alltrue(flatten([
      for l in values(var.listeners) : [
        for g in values(l.endpoint_groups) : [
          for e in values(g.endpoints) : e.weight >= 0 && e.weight <= 255 && floor(e.weight) == e.weight
        ]
      ]
    ]))
    error_message = "endpoint weights ${jsonencode(flatten([for k, l in var.listeners : [for r, g in l.endpoint_groups : [for ek, e in g.endpoints : "${k}/${r}/${ek}: ${e.weight}" if !(e.weight >= 0 && e.weight <= 255 && floor(e.weight) == e.weight)]]]))} are out of range. Allowed: whole numbers from 0 to 255 (default 128; 0 stops traffic to the endpoint)."
  }

  validation {
    condition = alltrue(flatten([
      for l in values(var.listeners) : [
        for g in values(l.endpoint_groups) : [
          for e in values(g.endpoints) : !(strcontains(e.arn, ":elastic-ip/") && e.client_ip_preservation_enabled == true)
        ]
      ]
    ]))
    error_message = "endpoints ${jsonencode(flatten([for k, l in var.listeners : [for r, g in l.endpoint_groups : [for ek, e in g.endpoints : "${k}/${r}/${ek}" if strcontains(e.arn, ":elastic-ip/") && e.client_ip_preservation_enabled == true]]]))} enable client_ip_preservation_enabled on an Elastic IP endpoint. Global Accelerator does not preserve the client IP for Elastic IP endpoints; leave it null or false."
  }

  validation {
    condition = var.accelerator.ip_address_type != "DUAL_STACK" || alltrue(flatten([
      for l in values(var.listeners) : [for g in values(l.endpoint_groups) : [for e in values(g.endpoints) : !strcontains(e.arn, ":elastic-ip/")]]
    ]))
    error_message = "accelerator.ip_address_type is DUAL_STACK but endpoints ${jsonencode(flatten([for k, l in var.listeners : [for r, g in l.endpoint_groups : [for ek, e in g.endpoints : "${k}/${r}/${ek}" if strcontains(e.arn, ":elastic-ip/")]]]))} are Elastic IP addresses. A dual-stack accelerator accepts only ALB, NLB and EC2 instance endpoints."
  }

  validation {
    condition = alltrue(flatten([
      for l in values(var.listeners) : [
        for g in values(l.endpoint_groups) : [
          for e in values(g.endpoints) : e.attachment_arn == null || can(regex("^arn:aws[a-z-]*:globalaccelerator::[0-9]{12}:attachment/[A-Za-z0-9-]+$", coalesce(e.attachment_arn, "x")))
        ]
      ]
    ]))
    error_message = "endpoint attachment_arn values ${jsonencode(flatten([for k, l in var.listeners : [for r, g in l.endpoint_groups : [for ek, e in g.endpoints : "${k}/${r}/${ek}: ${e.attachment_arn}" if e.attachment_arn != null && !can(regex("^arn:aws[a-z-]*:globalaccelerator::[0-9]{12}:attachment/[A-Za-z0-9-]+$", coalesce(e.attachment_arn, "x")))]]]))} are invalid. Allowed: null or a cross-account attachment ARN arn:aws:globalaccelerator::<account>:attachment/<id>."
  }

  validation {
    condition     = alltrue(flatten([for l in values(var.listeners) : [for g in values(l.endpoint_groups) : contains(["TCP", "HTTP", "HTTPS"], g.health_check.protocol)]]))
    error_message = "health_check.protocol is not allowed in endpoint groups ${jsonencode(flatten([for k, l in var.listeners : [for r, g in l.endpoint_groups : "${k}/${r}: ${g.health_check.protocol}" if !contains(["TCP", "HTTP", "HTTPS"], g.health_check.protocol)]]))}. Allowed values: TCP, HTTP, HTTPS."
  }

  validation {
    condition = alltrue(flatten([
      for l in values(var.listeners) : [
        for g in values(l.endpoint_groups) : g.health_check.port == null || (coalesce(g.health_check.port, 1) >= 1 && coalesce(g.health_check.port, 1) <= 65535 && floor(coalesce(g.health_check.port, 1)) == coalesce(g.health_check.port, 1))
      ]
    ]))
    error_message = "health_check.port is out of range in endpoint groups ${jsonencode(flatten([for k, l in var.listeners : [for r, g in l.endpoint_groups : "${k}/${r}: ${g.health_check.port}" if !(g.health_check.port == null || (coalesce(g.health_check.port, 1) >= 1 && coalesce(g.health_check.port, 1) <= 65535 && floor(coalesce(g.health_check.port, 1)) == coalesce(g.health_check.port, 1)))]]))}. Allowed: null (the listener's first port) or a whole number from 1 to 65535."
  }

  validation {
    condition     = alltrue(flatten([for l in values(var.listeners) : [for g in values(l.endpoint_groups) : contains([10, 30], g.health_check.interval_seconds)]]))
    error_message = "health_check.interval_seconds is not allowed in endpoint groups ${jsonencode(flatten([for k, l in var.listeners : [for r, g in l.endpoint_groups : "${k}/${r}: ${g.health_check.interval_seconds}" if !contains([10, 30], g.health_check.interval_seconds)]]))}. Allowed values: 10, 30."
  }

  validation {
    condition     = alltrue(flatten([for l in values(var.listeners) : [for g in values(l.endpoint_groups) : contains([1, 2, 3, 4, 5, 6, 7, 8, 9, 10], g.health_check.threshold_count)]]))
    error_message = "health_check.threshold_count is out of range in endpoint groups ${jsonencode(flatten([for k, l in var.listeners : [for r, g in l.endpoint_groups : "${k}/${r}: ${g.health_check.threshold_count}" if !contains([1, 2, 3, 4, 5, 6, 7, 8, 9, 10], g.health_check.threshold_count)]]))}. Allowed: whole numbers from 1 to 10."
  }

  validation {
    condition = alltrue(flatten([
      for l in values(var.listeners) : [
        for g in values(l.endpoint_groups) : g.health_check.path == null || (contains(["HTTP", "HTTPS"], g.health_check.protocol) && length(coalesce(g.health_check.path, "/")) <= 255 && can(regex("^/[-a-zA-Z0-9@:%_\\+.~#?&/=]*$", coalesce(g.health_check.path, "/"))))
      ]
    ]))
    error_message = "health_check.path is not allowed in endpoint groups ${jsonencode(flatten([for k, l in var.listeners : [for r, g in l.endpoint_groups : "${k}/${r}: ${g.health_check.protocol} ${g.health_check.path}" if !(g.health_check.path == null || (contains(["HTTP", "HTTPS"], g.health_check.protocol) && length(coalesce(g.health_check.path, "/")) <= 255 && can(regex("^/[-a-zA-Z0-9@:%_\\+.~#?&/=]*$", coalesce(g.health_check.path, "/")))))]]))}. Allowed: null, or with protocol HTTP or HTTPS a path of at most 255 characters matching ^/[-a-zA-Z0-9@:%_\\+.~#?&/=]*$."
  }

  validation {
    condition     = alltrue(flatten([for l in values(var.listeners) : [for g in values(l.endpoint_groups) : g.traffic_dial_percentage >= 0 && g.traffic_dial_percentage <= 100]]))
    error_message = "traffic_dial_percentage is out of range in endpoint groups ${jsonencode(flatten([for k, l in var.listeners : [for r, g in l.endpoint_groups : "${k}/${r}: ${g.traffic_dial_percentage}" if !(g.traffic_dial_percentage >= 0 && g.traffic_dial_percentage <= 100)]]))}. Allowed: 0 to 100."
  }

  validation {
    condition = alltrue(flatten([
      for l in values(var.listeners) : [
        for g in values(l.endpoint_groups) : length(g.port_overrides) <= 10 && length(distinct([for o in g.port_overrides : o.listener_port])) == length(g.port_overrides)
      ]
    ]))
    error_message = "port_overrides in endpoint groups ${jsonencode(flatten([for k, l in var.listeners : [for r, g in l.endpoint_groups : "${k}/${r}" if !(length(g.port_overrides) <= 10 && length(distinct([for o in g.port_overrides : o.listener_port])) == length(g.port_overrides))]]))} have more than 10 entries or repeat a listener_port. Allowed: at most 10 port overrides per endpoint group, each listener_port once."
  }

  validation {
    condition = alltrue(flatten([
      for l in values(var.listeners) : [
        for g in values(l.endpoint_groups) : [
          for o in g.port_overrides : o.endpoint_port >= 1 && o.endpoint_port <= 65535 && floor(o.endpoint_port) == o.endpoint_port && anytrue([for p in l.port_ranges : o.listener_port >= p.from_port && o.listener_port <= p.to_port])
        ]
      ]
    ]))
    error_message = "port_overrides ${jsonencode(flatten([for k, l in var.listeners : [for r, g in l.endpoint_groups : [for o in g.port_overrides : "${k}/${r}: ${o.listener_port} to ${o.endpoint_port}" if !(o.endpoint_port >= 1 && o.endpoint_port <= 65535 && floor(o.endpoint_port) == o.endpoint_port && anytrue([for p in l.port_ranges : o.listener_port >= p.from_port && o.listener_port <= p.to_port]))]]]))} are invalid. Allowed: a listener_port inside the listener's port_ranges and an endpoint_port that is a whole number from 1 to 65535."
  }

  validation {
    condition = alltrue(flatten([
      for l in values(var.listeners) : [
        for g in values(l.endpoint_groups) : [
          for o in g.port_overrides : !anytrue(flatten([for l2 in values(var.listeners) : [for p in l2.port_ranges : o.endpoint_port >= p.from_port && o.endpoint_port <= p.to_port]]))
        ]
      ]
    ]))
    error_message = "port_overrides ${jsonencode(flatten([for k, l in var.listeners : [for r, g in l.endpoint_groups : [for o in g.port_overrides : "${k}/${r}: ${o.listener_port} to ${o.endpoint_port}" if anytrue(flatten([for l2 in values(var.listeners) : [for p in l2.port_ranges : o.endpoint_port >= p.from_port && o.endpoint_port <= p.to_port]]))]]]))} map to an endpoint_port inside a listener port range. Allowed: endpoint ports outside every listener port range of the accelerator."
  }

  validation {
    condition = alltrue(flatten([
      for a in flatten([for l in values(var.listeners) : [for g in values(l.endpoint_groups) : g.port_overrides]]) : [
        for b in flatten([for l in values(var.listeners) : [for g in values(l.endpoint_groups) : g.port_overrides]]) :
        a.endpoint_port != b.endpoint_port || a.listener_port == b.listener_port
      ]
    ]))
    error_message = "port_overrides map different listener ports to the same endpoint_port: ${jsonencode(distinct(flatten([for a in flatten([for l in values(var.listeners) : [for g in values(l.endpoint_groups) : g.port_overrides]]) : [for b in flatten([for l in values(var.listeners) : [for g in values(l.endpoint_groups) : g.port_overrides]]) : a.endpoint_port if a.endpoint_port == b.endpoint_port && a.listener_port != b.listener_port]])))}. Allowed: each endpoint_port reached from one listener_port across the accelerator."
  }
}

variable "alarms" {
  description = "CloudWatch alarms, off by default. Set create = true to create them. disabled skips single alarm keys; thresholds overrides a key's default threshold. sns_topic_arn must be in us-west-2, where Global Accelerator publishes its metrics."
  type = object({
    create        = optional(bool, false)
    sns_topic_arn = optional(string, null)
    disabled      = optional(set(string), [])
    thresholds    = optional(map(number), {})
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.alarms.sns_topic_arn == null || can(regex("^arn:aws[a-z-]*:sns:us-west-2:[0-9]{12}:[A-Za-z0-9_-]{1,256}(\\.fifo)?$", coalesce(var.alarms.sns_topic_arn, "x")))
    error_message = "alarms.sns_topic_arn \"${coalesce(var.alarms.sns_topic_arn, "null")}\" is not allowed. Allowed: null or an SNS topic ARN in us-west-2 (the alarms live there with the Global Accelerator metrics, and an alarm action must be in the alarm's Region)."
  }

  validation {
    condition     = length(setsubtract(var.alarms.disabled, ["unhealthy_endpoints", "no_healthy_endpoints", "tcp_aga_resets", "flows_dropped_no_endpoint"])) == 0
    error_message = "alarms.disabled has unknown keys ${jsonencode(setsubtract(var.alarms.disabled, ["unhealthy_endpoints", "no_healthy_endpoints", "tcp_aga_resets", "flows_dropped_no_endpoint"]))}. Allowed keys: unhealthy_endpoints, no_healthy_endpoints, tcp_aga_resets, flows_dropped_no_endpoint."
  }

  validation {
    condition     = length(setsubtract(keys(var.alarms.thresholds), ["unhealthy_endpoints", "no_healthy_endpoints", "tcp_aga_resets", "flows_dropped_no_endpoint"])) == 0
    error_message = "alarms.thresholds has unknown keys ${jsonencode(setsubtract(keys(var.alarms.thresholds), ["unhealthy_endpoints", "no_healthy_endpoints", "tcp_aga_resets", "flows_dropped_no_endpoint"]))}. Allowed keys: unhealthy_endpoints, no_healthy_endpoints, tcp_aga_resets, flows_dropped_no_endpoint."
  }

  validation {
    condition     = alltrue([for v in values(var.alarms.thresholds) : v >= 0])
    error_message = "alarms.thresholds values must be 0 or greater. Given: ${jsonencode(var.alarms.thresholds)}."
  }
}
