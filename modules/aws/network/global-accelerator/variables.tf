variable "application" {
  description = "First part of the name <application>-<environment>-<name>. Letters, digits and hyphens."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9]([A-Za-z0-9-]*[A-Za-z0-9])?$", var.application))
    error_message = "application must contain only letters, digits and hyphens, and start and end with a letter or digit. Got \"${var.application}\"."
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
  description = "Last part of the name <application>-<environment>-<name>, which is the name of the accelerator. Letters, digits and hyphens."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9]([A-Za-z0-9-]*[A-Za-z0-9])?$", var.name))
    error_message = "name must contain only letters, digits and hyphens, and start and end with a letter or digit. Got \"${var.name}\"."
  }

  validation {
    condition     = length(var.application) + length(var.environment) + length(var.name) + 2 <= 64
    error_message = "The accelerator name <application>-<environment>-<name> must be at most 64 characters. Got ${length(var.application) + length(var.environment) + length(var.name) + 2}."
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

variable "enabled" {
  description = "Whether the accelerator takes traffic. false stops the traffic and keeps the IP addresses. AWS still bills a disabled accelerator."
  type        = bool
  default     = true
  nullable    = false
}

variable "ip_address_type" {
  description = "IPV4 (default) or DUAL_STACK, which adds IPv6 addresses. DUAL_STACK needs dual stack endpoints with client_ip_preservation = true."
  type        = string
  default     = "IPV4"
  nullable    = false

  validation {
    condition     = contains(["IPV4", "DUAL_STACK"], var.ip_address_type)
    error_message = "ip_address_type must be IPV4 or DUAL_STACK. Got \"${var.ip_address_type}\"."
  }
}

variable "ip_addresses" {
  description = "IPv4 addresses from your own range that you brought to Global Accelerator (BYOIP), at most 2. Empty (default) lets AWS give the addresses. A change replaces the accelerator."
  type        = list(string)
  default     = []
  nullable    = false

  validation {
    condition     = length(var.ip_addresses) <= 2 && alltrue([for address in var.ip_addresses : can(regex("^([0-9]{1,3}\\.){3}[0-9]{1,3}$", address)) && can(cidrhost("${address}/32", 0))])
    error_message = "ip_addresses must hold at most 2 IPv4 addresses without /32. Got ${jsonencode(var.ip_addresses)}."
  }
}

variable "listeners" {
  description = "Listeners by your key, and their endpoint groups and endpoints by your keys. Fields: protocol (TCP, default, or UDP), port_ranges (1 to 10, to_port defaults to from_port), client_affinity (NONE, default, or SOURCE_IP), endpoint_groups. An endpoint group has region, traffic_dial_percentage (100), health_check (protocol TCP, HTTP or HTTPS; port; path; interval_seconds 10 or 30; threshold_count), port_overrides and endpoints. An endpoint has id (ARN of an ALB or NLB, EC2 instance ID or Elastic IP allocation ID), weight (128), client_ip_preservation (false) and attachment_arn for a resource of another account. The README explains each."
  type = map(object({
    protocol = optional(string, "TCP")
    port_ranges = list(object({
      from_port = number
      to_port   = optional(number)
    }))
    client_affinity = optional(string, "NONE")
    endpoint_groups = optional(map(object({
      region                  = string
      traffic_dial_percentage = optional(number, 100)
      health_check = optional(object({
        protocol         = optional(string, "TCP")
        port             = optional(number)
        path             = optional(string)
        interval_seconds = optional(number, 30)
        threshold_count  = optional(number, 3)
      }), {})
      port_overrides = optional(list(object({
        listener_port = number
        endpoint_port = number
      })), [])
      endpoints = optional(map(object({
        id                     = string
        weight                 = optional(number, 128)
        client_ip_preservation = optional(bool, false)
        attachment_arn         = optional(string)
      })), {})
    })), {})
  }))
  default  = {}
  nullable = false

  validation {
    condition = alltrue(flatten([
      for key, listener in var.listeners : concat(
        [can(regex("^[a-z][a-z0-9-]{0,30}$", key))],
        [for group_key, group in listener.endpoint_groups : can(regex("^[a-z][a-z0-9-]{0,30}$", group_key))],
      )
    ]))
    error_message = "The keys of listeners and endpoint_groups must match ^[a-z][a-z0-9-]{0,30}$: a letter first, then lower case letters, digits and hyphens. They become part of the alarm names."
  }

  validation {
    condition     = alltrue([for listener in values(var.listeners) : contains(["TCP", "UDP"], listener.protocol) && contains(["NONE", "SOURCE_IP"], listener.client_affinity)])
    error_message = "listeners need protocol TCP or UDP, and client_affinity NONE or SOURCE_IP."
  }

  validation {
    condition = alltrue([
      for listener in values(var.listeners) : length(listener.port_ranges) >= 1 && length(listener.port_ranges) <= 10 && alltrue([
        for range in listener.port_ranges : try(
          range.from_port >= 1 && range.from_port <= 65535 && floor(range.from_port) == range.from_port &&
          coalesce(range.to_port, range.from_port) >= range.from_port && coalesce(range.to_port, range.from_port) <= 65535 && floor(coalesce(range.to_port, range.from_port)) == coalesce(range.to_port, range.from_port),
          false
        )
      ])
    ])
    error_message = "listeners need 1 to 10 port_ranges, with ports from 1 to 65535 and to_port not lower than from_port."
  }

  validation {
    condition = alltrue([
      for listener in values(var.listeners) : alltrue([
        for group in values(listener.endpoint_groups) : can(regex("^[a-z]{2}(-[a-z]+)+-[0-9]+$", group.region))
      ]) && length(distinct([for group in values(listener.endpoint_groups) : group.region])) == length(listener.endpoint_groups)
    ])
    error_message = "endpoint_groups need a Region name such as eu-west-1, and a listener can have only one endpoint group in a Region."
  }

  validation {
    condition = alltrue(flatten([
      for listener in values(var.listeners) : [
        for group in values(listener.endpoint_groups) : try(group.traffic_dial_percentage >= 0 && group.traffic_dial_percentage <= 100, false)
      ]
    ]))
    error_message = "endpoint_groups traffic_dial_percentage must be from 0 to 100."
  }

  validation {
    condition = alltrue(flatten([
      for listener in values(var.listeners) : [
        for group in values(listener.endpoint_groups) : try(
          contains(["TCP", "HTTP", "HTTPS"], group.health_check.protocol) &&
          contains([10, 30], group.health_check.interval_seconds) &&
          group.health_check.threshold_count >= 1 && group.health_check.threshold_count <= 10 && floor(group.health_check.threshold_count) == group.health_check.threshold_count &&
          (group.health_check.port == null ? true : group.health_check.port >= 1 && group.health_check.port <= 65535 && floor(group.health_check.port) == group.health_check.port),
          false
        )
      ]
    ]))
    error_message = "health_check needs protocol TCP, HTTP or HTTPS, interval_seconds 10 or 30, threshold_count 1 to 10 and port 1 to 65535."
  }

  validation {
    condition = alltrue(flatten([
      for listener in values(var.listeners) : [
        for group in values(listener.endpoint_groups) : group.health_check.path == null ? true : contains(["HTTP", "HTTPS"], group.health_check.protocol) && length(group.health_check.path) <= 255 && can(regex("^/[-a-zA-Z0-9@:%_\\\\+.~#?&/=]*$", group.health_check.path))
      ]
    ]))
    error_message = "health_check.path works only with protocol HTTP or HTTPS, starts with / and has at most 255 characters."
  }

  validation {
    condition = alltrue(flatten([
      for listener in values(var.listeners) : [
        for group in values(listener.endpoint_groups) : length(group.port_overrides) <= 10 && length(distinct([for override in group.port_overrides : override.listener_port])) == length(group.port_overrides) && alltrue([
          for override in group.port_overrides : try(
            override.endpoint_port >= 1 && override.endpoint_port <= 65535 && floor(override.endpoint_port) == override.endpoint_port &&
            anytrue([for range in listener.port_ranges : override.listener_port >= range.from_port && override.listener_port <= coalesce(range.to_port, range.from_port)]),
            false
          )
        ])
      ]
    ]))
    error_message = "port_overrides: at most 10 in a group, each listener_port once and inside the port_ranges of its listener, and endpoint_port from 1 to 65535."
  }

  validation {
    condition = alltrue(flatten([
      for listener in values(var.listeners) : [
        for group in values(listener.endpoint_groups) : [
          for override in group.port_overrides : !anytrue(flatten([
            for other in values(var.listeners) : [
              for range in other.port_ranges : try(override.endpoint_port >= range.from_port && override.endpoint_port <= coalesce(range.to_port, range.from_port), false)
            ]
          ]))
        ]
      ]
    ]))
    error_message = "port_overrides endpoint_port must not be inside the port_ranges of any listener of the accelerator."
  }

  validation {
    condition = alltrue([
      for port, listener_ports in {
        for override in flatten([for listener in values(var.listeners) : [for group in values(listener.endpoint_groups) : group.port_overrides]]) : tostring(override.endpoint_port) => override.listener_port...
      } : length(distinct(listener_ports)) == 1
    ])
    error_message = "port_overrides: one endpoint_port can belong to only one listener_port in the accelerator."
  }

  validation {
    condition = alltrue(flatten([
      for listener in values(var.listeners) : [
        for group in values(listener.endpoint_groups) : length(group.endpoints) <= 10 && alltrue([
          for endpoint in values(group.endpoints) : try(endpoint.weight >= 0 && endpoint.weight <= 255 && floor(endpoint.weight) == endpoint.weight, false)
        ])
      ]
    ]))
    error_message = "An endpoint group takes at most 10 endpoints, each with a whole weight from 0 to 255."
  }

  validation {
    condition = alltrue(flatten([
      for listener in values(var.listeners) : [
        for group in values(listener.endpoint_groups) : [
          for endpoint in values(group.endpoints) : can(regex("^(arn:aws[a-z-]*:(elasticloadbalancing|ec2):[a-z0-9-]+:[0-9]{12}:.+|i-[0-9a-f]+|eipalloc-[0-9a-f]+)$", endpoint.id))
        ]
      ]
    ]))
    error_message = "endpoints id must be the ARN of a load balancer, an EC2 instance ID or an Elastic IP allocation ID, or the EC2 ARN of one."
  }

  validation {
    condition = alltrue(flatten([
      for listener in values(var.listeners) : [
        for group in values(listener.endpoint_groups) : [
          for endpoint in values(group.endpoints) : startswith(endpoint.id, "arn:") ? try(split(":", endpoint.id)[3] == group.region, false) : true
        ]
      ]
    ]))
    error_message = "An endpoint must be in the Region of its endpoint group. An ARN names another Region."
  }

  validation {
    condition = alltrue(flatten([
      for listener in values(var.listeners) : [
        for group in values(listener.endpoint_groups) : [
          for endpoint in values(group.endpoints) : endpoint.attachment_arn == null ? true : can(regex("^arn:aws[a-z-]*:globalaccelerator::[0-9]{12}:attachment/[A-Za-z0-9-]+$", endpoint.attachment_arn)) && startswith(endpoint.id, "arn:")
        ]
      ]
    ]))
    error_message = "attachment_arn must be the ARN of a cross-account attachment, and the id of that endpoint must be an ARN."
  }

  validation {
    condition = alltrue(flatten([
      for listener in values(var.listeners) : [
        for group in values(listener.endpoint_groups) : [
          for endpoint in values(group.endpoints) : can(regex("(eipalloc-|:elastic-ip/)", endpoint.id)) ? !endpoint.client_ip_preservation : true
        ]
      ]
    ]))
    error_message = "An Elastic IP address endpoint cannot keep the client address. Leave client_ip_preservation = false."
  }

  validation {
    condition = alltrue(flatten([
      for listener in values(var.listeners) : [
        for group in values(listener.endpoint_groups) : [
          for endpoint in values(group.endpoints) : can(regex("(^i-|:instance/)", endpoint.id)) ? endpoint.client_ip_preservation : true
        ]
      ]
    ]))
    error_message = "An EC2 instance endpoint always keeps the client address. Set client_ip_preservation = true."
  }

  validation {
    condition = var.ip_address_type != "DUAL_STACK" || alltrue(flatten([
      for listener in values(var.listeners) : [
        for group in values(listener.endpoint_groups) : [
          for endpoint in values(group.endpoints) : endpoint.client_ip_preservation && !can(regex("(eipalloc-|:elastic-ip/)", endpoint.id))
        ]
      ]
    ]))
    error_message = "With ip_address_type DUAL_STACK every endpoint needs client_ip_preservation = true, and Elastic IP addresses are not allowed."
  }
}

variable "flow_logs" {
  description = "Flow logs of the accelerator to your S3 bucket. null (default) is off. s3_bucket is the bucket name, s3_prefix the folder. Add the output flow_logs_bucket_policy_statements to the bucket policy. The bucket decides encryption and how long the files stay."
  type = object({
    s3_bucket = string
    s3_prefix = optional(string, "flow-logs")
  })
  default = null

  validation {
    condition     = var.flow_logs == null ? true : can(regex("^[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]$", var.flow_logs.s3_bucket))
    error_message = "flow_logs.s3_bucket must be a bucket name, not an ARN. Got \"${try(coalesce(var.flow_logs.s3_bucket, "null"), "null")}\"."
  }

  validation {
    condition     = var.flow_logs == null ? true : can(regex("^[^/\\s]([^\\s]*[^/\\s])?$", var.flow_logs.s3_prefix)) && length(var.flow_logs.s3_prefix) <= 255
    error_message = "flow_logs.s3_prefix must be 1 to 255 characters without a slash at the start or the end. Got \"${try(coalesce(var.flow_logs.s3_prefix, "null"), "null")}\"."
  }
}

variable "alarms" {
  description = "CloudWatch alarms, off by default, created in us-west-2 where the metrics are. sns_topic_arn must name a topic in us-west-2. Keys are <listener>_<endpoint group>_no_healthy_endpoints and <listener>_<endpoint group>_unhealthy_endpoints, for each group with endpoints."
  type = object({
    create        = optional(bool, false)
    sns_topic_arn = optional(string, null)
    disabled      = optional(set(string), [])
    thresholds    = optional(map(number), {})
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.alarms.sns_topic_arn == null ? true : can(regex("^arn:aws[a-z-]*:sns:us-west-2:[0-9]{12}:[A-Za-z0-9_-]{1,256}$", var.alarms.sns_topic_arn))
    error_message = "alarms.sns_topic_arn must be the ARN of a standard SNS topic in us-west-2, where the Global Accelerator metrics are. Got \"${coalesce(var.alarms.sns_topic_arn, "null")}\"."
  }

  validation {
    condition     = length(setsubtract(setunion(keys(var.alarms.thresholds), var.alarms.disabled), local.alarm_keys)) == 0
    error_message = "alarms.thresholds and alarms.disabled allow only these keys: ${join(", ", local.alarm_keys)}. Unknown: ${join(", ", setsubtract(setunion(keys(var.alarms.thresholds), var.alarms.disabled), local.alarm_keys))}."
  }

  validation {
    condition     = alltrue([for threshold in values(var.alarms.thresholds) : try(threshold > 0, false)])
    error_message = "alarms.thresholds values must be greater than 0."
  }
}
