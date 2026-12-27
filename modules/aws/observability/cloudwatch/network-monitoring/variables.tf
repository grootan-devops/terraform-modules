variable "application" {
  description = "First part of the names <application>-<environment>-<name>-<key>."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_-]+$", var.application))
    error_message = "application must be non-empty and contain only letters, digits, _ and -. Got \"${var.application}\"."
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
  description = "Third part of the names <application>-<environment>-<name>-<key>."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_-]+$", var.name))
    error_message = "name must be non-empty and contain only letters, digits, _ and -. Got \"${var.name}\"."
  }

  validation {
    condition     = length(var.application) + length(var.environment) + length(var.name) + 2 <= 149
    error_message = "The rendered name <application>-<environment>-<name> must be at most 149 characters, so that a key fits after it. Got ${length(var.application) + length(var.environment) + length(var.name) + 2}."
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

variable "internet_monitors" {
  description = "Monitors for the way of your users over the internet, by label. resource_arns: VPCs and CloudFront distributions together, or only Network Load Balancers, or only WorkSpaces directories. max_city_networks limits the cost. To stop s3_delivery, first set enabled = false in it: removing the block alone does not stop it."
  type = map(object({
    resource_arns      = set(string)
    enabled            = optional(bool, true)
    traffic_percentage = optional(number, 100)
    max_city_networks  = optional(number, 100)
    health_event_thresholds = optional(object({
      availability = optional(number, 95)
      performance  = optional(number, 95)
    }), {})
    s3_delivery = optional(object({
      bucket_name = string
      prefix      = optional(string, null)
      enabled     = optional(bool, true)
    }), null)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in keys(var.internet_monitors) : can(regex("^[a-z][a-z0-9_-]{0,49}$", key))])
    error_message = "internet_monitors keys must start with a lowercase letter and have only lowercase letters, digits, _ and -, at most 50. Invalid keys: ${join(", ", [for key in keys(var.internet_monitors) : key if !can(regex("^[a-z][a-z0-9_-]{0,49}$", key))])}."
  }

  validation {
    condition     = alltrue([for monitor in values(var.internet_monitors) : try(length(monitor.resource_arns) >= 1 && length(monitor.resource_arns) <= 50, false)])
    error_message = "internet_monitors resource_arns takes 1 to 50 ARNs. Invalid keys: ${join(", ", [for key, monitor in var.internet_monitors : key if !try(length(monitor.resource_arns) >= 1 && length(monitor.resource_arns) <= 50, false)])}."
  }

  validation {
    condition     = alltrue([for monitor in values(var.internet_monitors) : try(alltrue([for arn in monitor.resource_arns : can(regex("^arn:aws[a-z-]*:(ec2:[a-z0-9-]+:[0-9]{12}:vpc/vpc-[0-9a-f]+|cloudfront::[0-9]{12}:distribution/[A-Z0-9]+|elasticloadbalancing:[a-z0-9-]+:[0-9]{12}:loadbalancer/net/[^/]+/[0-9a-f]+|workspaces:[a-z0-9-]+:[0-9]{12}:directory/d-[0-9a-f]+)$", arn))]), false)])
    error_message = "internet_monitors resource_arns must be ARNs of VPCs, CloudFront distributions, Network Load Balancers or WorkSpaces directories. Invalid keys: ${join(", ", [for key, monitor in var.internet_monitors : key if !try(alltrue([for arn in monitor.resource_arns : can(regex("^arn:aws[a-z-]*:(ec2:[a-z0-9-]+:[0-9]{12}:vpc/vpc-[0-9a-f]+|cloudfront::[0-9]{12}:distribution/[A-Z0-9]+|elasticloadbalancing:[a-z0-9-]+:[0-9]{12}:loadbalancer/net/[^/]+/[0-9a-f]+|workspaces:[a-z0-9-]+:[0-9]{12}:directory/d-[0-9a-f]+)$", arn))]), false)])}."
  }

  validation {
    condition     = alltrue([for monitor in values(var.internet_monitors) : try(length(distinct([for arn in monitor.resource_arns : try(replace(split(":", arn)[2], "cloudfront", "ec2"), "")])) <= 1, false)])
    error_message = "internet_monitors resource_arns may mix only VPCs and CloudFront distributions. Network Load Balancers and WorkSpaces directories each need their own monitor. Invalid keys: ${join(", ", [for key, monitor in var.internet_monitors : key if !try(length(distinct([for arn in monitor.resource_arns : try(replace(split(":", arn)[2], "cloudfront", "ec2"), "")])) <= 1, false)])}."
  }

  validation {
    condition     = alltrue([for monitor in values(var.internet_monitors) : try(monitor.traffic_percentage >= 1 && monitor.traffic_percentage <= 100 && floor(monitor.traffic_percentage) == monitor.traffic_percentage, false)])
    error_message = "internet_monitors traffic_percentage must be a whole number from 1 to 100. Invalid keys: ${join(", ", [for key, monitor in var.internet_monitors : key if !try(monitor.traffic_percentage >= 1 && monitor.traffic_percentage <= 100 && floor(monitor.traffic_percentage) == monitor.traffic_percentage, false)])}."
  }

  validation {
    condition     = alltrue([for monitor in values(var.internet_monitors) : try(monitor.max_city_networks >= 1 && monitor.max_city_networks <= 500000 && floor(monitor.max_city_networks) == monitor.max_city_networks, false)])
    error_message = "internet_monitors max_city_networks must be a whole number from 1 to 500000. Invalid keys: ${join(", ", [for key, monitor in var.internet_monitors : key if !try(monitor.max_city_networks >= 1 && monitor.max_city_networks <= 500000 && floor(monitor.max_city_networks) == monitor.max_city_networks, false)])}."
  }

  validation {
    condition     = alltrue([for monitor in values(var.internet_monitors) : try(alltrue([for score in values(monitor.health_event_thresholds) : score > 0 && score <= 100]), false)])
    error_message = "internet_monitors health_event_thresholds must be above 0 and at most 100. Invalid keys: ${join(", ", [for key, monitor in var.internet_monitors : key if !try(alltrue([for score in values(monitor.health_event_thresholds) : score > 0 && score <= 100]), false)])}."
  }

  validation {
    condition     = alltrue([for monitor in values(var.internet_monitors) : (try(monitor.s3_delivery, null) == null ? true : can(regex("^[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]$", monitor.s3_delivery.bucket_name)))])
    error_message = "internet_monitors s3_delivery.bucket_name must be a bucket name of 3 to 63 lowercase letters, digits, dots and hyphens, not an ARN. Invalid keys: ${join(", ", [for key, monitor in var.internet_monitors : key if !(try(monitor.s3_delivery, null) == null ? true : can(regex("^[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]$", monitor.s3_delivery.bucket_name)))])}."
  }

  validation {
    condition     = alltrue([for monitor in values(var.internet_monitors) : (try(monitor.s3_delivery.prefix, null) == null ? true : length(monitor.s3_delivery.prefix) > 0)])
    error_message = "internet_monitors s3_delivery.prefix must not be empty. Leave it out for no prefix. Invalid keys: ${join(", ", [for key, monitor in var.internet_monitors : key if !(try(monitor.s3_delivery.prefix, null) == null ? true : length(monitor.s3_delivery.prefix) > 0)])}."
  }
}

variable "internet_monitor_logs" {
  description = "Log groups of Internet Monitor. AWS always writes these logs, so they cannot be turned off. The module creates four log groups for each internet monitor before AWS does, and sets how long they keep the logs."
  type = object({
    retention_in_days = optional(number, 3)
  })
  default  = {}
  nullable = false

  validation {
    condition     = contains([1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, 3653], var.internet_monitor_logs.retention_in_days)
    error_message = "internet_monitor_logs.retention_in_days must be a number of days that CloudWatch Logs allows, such as 3, 7, 30 or 365. Got ${var.internet_monitor_logs.retention_in_days}."
  }
}

variable "encryption" {
  description = "Encryption of the log groups of the internet monitors: customer_key uses kms_key_arn, aws_key uses a key that AWS owns."
  type        = string
  default     = "customer_key"
  nullable    = false

  validation {
    condition     = contains(["customer_key", "aws_key"], var.encryption)
    error_message = "encryption must be customer_key or aws_key. Got \"${var.encryption}\"."
  }
}

variable "kms_key_arn" {
  description = "ARN of your key for the log groups. Required with internet_monitors while encryption is customer_key. Its policy must allow CloudWatch Logs. Create it with security/kms."
  type        = string
  default     = null

  validation {
    condition     = var.kms_key_arn == null || can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/([0-9a-f-]{36}|mrk-[0-9a-f]{32})$", var.kms_key_arn))
    error_message = "kms_key_arn must be a KMS key ARN. Key IDs and aliases are not accepted. Got \"${coalesce(var.kms_key_arn, "null")}\"."
  }

  validation {
    condition     = var.encryption == "customer_key" ? length(var.internet_monitors) == 0 || var.kms_key_arn != null : var.kms_key_arn == null
    error_message = "kms_key_arn is needed when there are internet_monitors and encryption is customer_key, and not allowed with aws_key. Got encryption \"${var.encryption}\" and kms_key_arn \"${coalesce(var.kms_key_arn, "null")}\"."
  }
}

variable "probe_monitors" {
  description = "Monitors that test the network from your subnets to fixed addresses, by label. aggregation_period is 30 or 60 seconds. A probe goes from one subnet to one IP address: with tcp_port it opens a TCP connection, without it sends a ping (ICMP). packet_size is 56 to 8500 bytes."
  type = map(object({
    aggregation_period = optional(number, 60)
    probes = map(object({
      source_subnet_arn = string
      destination       = string
      tcp_port          = optional(number, null)
      packet_size       = optional(number, 56)
    }))
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in keys(var.probe_monitors) : can(regex("^[a-z][a-z0-9_-]{0,49}$", key))])
    error_message = "probe_monitors keys must start with a lowercase letter and have only lowercase letters, digits, _ and -, at most 50. Invalid keys: ${join(", ", [for key in keys(var.probe_monitors) : key if !can(regex("^[a-z][a-z0-9_-]{0,49}$", key))])}."
  }

  validation {
    condition     = alltrue([for monitor in values(var.probe_monitors) : try(contains([30, 60], monitor.aggregation_period), false)])
    error_message = "probe_monitors aggregation_period must be 30 or 60. Invalid keys: ${join(", ", [for key, monitor in var.probe_monitors : key if !try(contains([30, 60], monitor.aggregation_period), false)])}."
  }

  validation {
    condition     = alltrue([for monitor in values(var.probe_monitors) : try(length(monitor.probes) >= 1, false)])
    error_message = "probe_monitors probes needs at least one entry. A monitor without a probe measures nothing. Invalid keys: ${join(", ", [for key, monitor in var.probe_monitors : key if !try(length(monitor.probes) >= 1, false)])}."
  }

  validation {
    condition     = alltrue(flatten([for monitor in values(var.probe_monitors) : [for label in try(keys(monitor.probes), []) : can(regex("^[a-z][a-z0-9_-]{0,49}$", label))]]))
    error_message = "probe_monitors probe labels must start with a lowercase letter and have only lowercase letters, digits, _ and -, at most 50. Invalid probes: ${join(", ", flatten([for key, monitor in var.probe_monitors : [for label in try(keys(monitor.probes), []) : "${key}/${label}" if !can(regex("^[a-z][a-z0-9_-]{0,49}$", label))]]))}."
  }

  validation {
    condition     = alltrue(flatten([for monitor in values(var.probe_monitors) : [for label in try(keys(monitor.probes), []) : can(regex("^arn:aws[a-z-]*:ec2:[a-z0-9-]+:[0-9]{12}:subnet/subnet-[0-9a-f]+$", monitor.probes[label].source_subnet_arn))]]))
    error_message = "probe_monitors source_subnet_arn must be the ARN of a subnet, not its ID. Invalid probes: ${join(", ", flatten([for key, monitor in var.probe_monitors : [for label in try(keys(monitor.probes), []) : "${key}/${label}" if !can(regex("^arn:aws[a-z-]*:ec2:[a-z0-9-]+:[0-9]{12}:subnet/subnet-[0-9a-f]+$", monitor.probes[label].source_subnet_arn))]]))}."
  }

  validation {
    condition     = alltrue(flatten([for monitor in values(var.probe_monitors) : [for label in try(keys(monitor.probes), []) : can(cidrhost("${monitor.probes[label].destination}/${strcontains(monitor.probes[label].destination, ":") ? 128 : 32}", 0))]]))
    error_message = "probe_monitors destination must be one IPv4 or IPv6 address, not a name and not a range. Invalid probes: ${join(", ", flatten([for key, monitor in var.probe_monitors : [for label in try(keys(monitor.probes), []) : "${key}/${label}" if !can(cidrhost("${monitor.probes[label].destination}/${strcontains(monitor.probes[label].destination, ":") ? 128 : 32}", 0))]]))}."
  }

  validation {
    condition     = alltrue(flatten([for monitor in values(var.probe_monitors) : [for label in try(keys(monitor.probes), []) : try(!startswith(monitor.probes[label].destination, "169.254.") && monitor.probes[label].destination != "10.0.0.2", true)]]))
    error_message = "probe_monitors destination must not be 10.0.0.2 or in 169.254.0.0/16: AWS answers these itself, so the result means nothing. Invalid probes: ${join(", ", flatten([for key, monitor in var.probe_monitors : [for label in try(keys(monitor.probes), []) : "${key}/${label}" if !try(!startswith(monitor.probes[label].destination, "169.254.") && monitor.probes[label].destination != "10.0.0.2", true)]]))}."
  }

  validation {
    condition     = alltrue([for monitor in values(var.probe_monitors) : (length(distinct([for label in try(keys(monitor.probes), []) : try(strcontains(monitor.probes[label].destination, ":"), false)])) <= 1)])
    error_message = "probe_monitors must have only IPv4 or only IPv6 destinations in one monitor. AWS needs one monitor for each. Invalid keys: ${join(", ", [for key, monitor in var.probe_monitors : key if !(length(distinct([for label in try(keys(monitor.probes), []) : try(strcontains(monitor.probes[label].destination, ":"), false)])) <= 1)])}."
  }

  validation {
    condition     = alltrue(flatten([for monitor in values(var.probe_monitors) : [for label in try(keys(monitor.probes), []) : (try(monitor.probes[label].tcp_port, null) == null ? true : monitor.probes[label].tcp_port >= 1 && monitor.probes[label].tcp_port <= 65535 && floor(monitor.probes[label].tcp_port) == monitor.probes[label].tcp_port)]]))
    error_message = "probe_monitors tcp_port must be a whole number from 1 to 65535. Invalid probes: ${join(", ", flatten([for key, monitor in var.probe_monitors : [for label in try(keys(monitor.probes), []) : "${key}/${label}" if !(try(monitor.probes[label].tcp_port, null) == null ? true : monitor.probes[label].tcp_port >= 1 && monitor.probes[label].tcp_port <= 65535 && floor(monitor.probes[label].tcp_port) == monitor.probes[label].tcp_port)]]))}."
  }

  validation {
    condition     = alltrue(flatten([for monitor in values(var.probe_monitors) : [for label in try(keys(monitor.probes), []) : try(monitor.probes[label].packet_size >= 56 && monitor.probes[label].packet_size <= 8500 && floor(monitor.probes[label].packet_size) == monitor.probes[label].packet_size, false)]]))
    error_message = "probe_monitors packet_size must be a whole number from 56 to 8500. Invalid probes: ${join(", ", flatten([for key, monitor in var.probe_monitors : [for label in try(keys(monitor.probes), []) : "${key}/${label}" if !try(monitor.probes[label].packet_size >= 56 && monitor.probes[label].packet_size <= 8500 && floor(monitor.probes[label].packet_size) == monitor.probes[label].packet_size, false)]]))}."
  }
}

variable "flow_monitors" {
  description = "Monitors for the traffic between your workloads, by label. They need an agent on your instances or nodes. local is where your agents run: VPC, subnet or EKS cluster ARNs, Availability Zones, or this Region. remote is the other end: VPC or subnet ARNs, Availability Zones, S3, DynamoDB, this Region, or one other Region. Empty remote means everything in this Region. At most 25 of each."
  type = map(object({
    local  = set(string)
    remote = optional(set(string), [])
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in keys(var.flow_monitors) : can(regex("^[a-z][a-z0-9_-]{0,49}$", key))])
    error_message = "flow_monitors keys must start with a lowercase letter and have only lowercase letters, digits, _ and -, at most 50. Invalid keys: ${join(", ", [for key in keys(var.flow_monitors) : key if !can(regex("^[a-z][a-z0-9_-]{0,49}$", key))])}."
  }

  validation {
    condition     = alltrue([for monitor in values(var.flow_monitors) : try(length(monitor.local) >= 1 && length(monitor.local) <= 25 && length(monitor.remote) <= 25, false)])
    error_message = "flow_monitors take 1 to 25 local entries and at most 25 remote ones. Invalid keys: ${join(", ", [for key, monitor in var.flow_monitors : key if !try(length(monitor.local) >= 1 && length(monitor.local) <= 25 && length(monitor.remote) <= 25, false)])}."
  }

  validation {
    condition     = alltrue([for monitor in values(var.flow_monitors) : try(alltrue([for id in monitor.local : can(regex("^(arn:aws[a-z-]*:ec2:[a-z]{2,4}(-[a-z]+)+-[0-9]:[0-9]{12}:(vpc/vpc|subnet/subnet)-[0-9a-f]+|arn:aws[a-z-]*:eks:[a-z]{2,4}(-[a-z]+)+-[0-9]:[0-9]{12}:cluster/[A-Za-z0-9_-]+|[a-z]{2,4}(-[a-z]+)+-[0-9](-[a-z]+-[0-9])?[a-z]|[a-z]{2,4}(-[a-z]+)+-[0-9])$", id))]), false)])
    error_message = "flow_monitors local must have only VPC, subnet or EKS cluster ARNs, Availability Zone names or a Region name. Invalid keys: ${join(", ", [for key, monitor in var.flow_monitors : key if !try(alltrue([for id in monitor.local : can(regex("^(arn:aws[a-z-]*:ec2:[a-z]{2,4}(-[a-z]+)+-[0-9]:[0-9]{12}:(vpc/vpc|subnet/subnet)-[0-9a-f]+|arn:aws[a-z-]*:eks:[a-z]{2,4}(-[a-z]+)+-[0-9]:[0-9]{12}:cluster/[A-Za-z0-9_-]+|[a-z]{2,4}(-[a-z]+)+-[0-9](-[a-z]+-[0-9])?[a-z]|[a-z]{2,4}(-[a-z]+)+-[0-9])$", id))]), false)])}."
  }

  validation {
    condition     = alltrue([for monitor in values(var.flow_monitors) : try(alltrue([for id in monitor.remote : can(regex("^(arn:aws[a-z-]*:ec2:[a-z]{2,4}(-[a-z]+)+-[0-9]:[0-9]{12}:(vpc/vpc|subnet/subnet)-[0-9a-f]+|[a-z]{2,4}(-[a-z]+)+-[0-9](-[a-z]+-[0-9])?[a-z]|[a-z]{2,4}(-[a-z]+)+-[0-9]|S3|DynamoDB)$", id))]), false)])
    error_message = "flow_monitors remote must have only VPC or subnet ARNs, Availability Zone names, a Region name, S3 or DynamoDB. Invalid keys: ${join(", ", [for key, monitor in var.flow_monitors : key if !try(alltrue([for id in monitor.remote : can(regex("^(arn:aws[a-z-]*:ec2:[a-z]{2,4}(-[a-z]+)+-[0-9]:[0-9]{12}:(vpc/vpc|subnet/subnet)-[0-9a-f]+|[a-z]{2,4}(-[a-z]+)+-[0-9](-[a-z]+-[0-9])?[a-z]|[a-z]{2,4}(-[a-z]+)+-[0-9]|S3|DynamoDB)$", id))]), false)])}."
  }

  validation {
    condition     = alltrue([for monitor in values(var.flow_monitors) : try(length(distinct([for id in monitor.local : try(startswith(id, "arn:") ? split(":", id)[3] : regex("^[a-z]{2,4}(?:-[a-z]+)+-[0-9]", id), "")])) <= 1, false)])
    error_message = "flow_monitors local entries must all be in one Region, that of the provider. Invalid keys: ${join(", ", [for key, monitor in var.flow_monitors : key if !try(length(distinct([for id in monitor.local : try(startswith(id, "arn:") ? split(":", id)[3] : regex("^[a-z]{2,4}(?:-[a-z]+)+-[0-9]", id), "")])) <= 1, false)])}."
  }

  validation {
    condition     = alltrue([for monitor in values(var.flow_monitors) : try(alltrue([for id in monitor.remote : contains(["S3", "DynamoDB"], id) || contains([for item in monitor.local : try(startswith(item, "arn:") ? split(":", item)[3] : regex("^[a-z]{2,4}(?:-[a-z]+)+-[0-9]", item), "")], try(startswith(id, "arn:") ? split(":", id)[3] : regex("^[a-z]{2,4}(?:-[a-z]+)+-[0-9]", id), "")) || (can(regex("^[a-z]{2,4}(-[a-z]+)+-[0-9]$", id)) && length(monitor.remote) == 1)]), false)])
    error_message = "flow_monitors remote entries must be in the same Region as local. Another Region is possible only as its name, and as the only entry. Invalid keys: ${join(", ", [for key, monitor in var.flow_monitors : key if !try(alltrue([for id in monitor.remote : contains(["S3", "DynamoDB"], id) || contains([for item in monitor.local : try(startswith(item, "arn:") ? split(":", item)[3] : regex("^[a-z]{2,4}(?:-[a-z]+)+-[0-9]", item), "")], try(startswith(id, "arn:") ? split(":", id)[3] : regex("^[a-z]{2,4}(?:-[a-z]+)+-[0-9]", id), "")) || (can(regex("^[a-z]{2,4}(-[a-z]+)+-[0-9]$", id)) && length(monitor.remote) == 1)]), false)])}."
  }
}

variable "flow_scope" {
  description = "The scope says whose traffic flow_monitors can see. AWS allows one for each account and Region. null creates it only when flow_monitors has entries. existing = { arn } uses the scope that exists already. {} creates it also without flow_monitors. targets are the accounts of a new scope: empty means this account in this Region; if you set it, list this account too. region is the Region of the provider if left out."
  type = object({
    existing = optional(object({ arn = string }), null)
    targets = optional(set(object({
      account_id = string
      region     = optional(string, null)
    })), [])
  })
  default = null

  validation {
    condition     = (var.flow_scope == null ? null : var.flow_scope.existing) == null ? true : can(regex("^arn:aws[a-z-]*:networkflowmonitor:[a-z0-9-]+:[0-9]{12}:scope/[A-Za-z0-9-]+$", var.flow_scope.existing.arn))
    error_message = "flow_scope.existing.arn must be the ARN of a Network Flow Monitor scope. Got \"${try(var.flow_scope.existing.arn, "null")}\"."
  }

  validation {
    condition     = (var.flow_scope == null ? null : var.flow_scope.existing) == null || try(length(var.flow_scope.targets), 0) == 0
    error_message = "flow_scope.targets belongs to a new scope. With existing set, change the targets where that scope is created."
  }

  validation {
    condition     = try(length(var.flow_scope.targets), 0) <= 1000 && length(distinct(try([for target in var.flow_scope.targets : target.account_id], []))) <= 100
    error_message = "flow_scope.targets takes at most 1,000 entries for at most 100 accounts. Got ${try(length(var.flow_scope.targets), 0)} entries for ${length(distinct(try([for target in var.flow_scope.targets : target.account_id], [])))} accounts."
  }

  validation {
    condition     = try(alltrue([for target in var.flow_scope.targets : can(regex("^[0-9]{12}$", target.account_id))]), true)
    error_message = "flow_scope.targets account_id must have 12 digits. Invalid: ${join(", ", try([for target in var.flow_scope.targets : try(coalesce(target.account_id, "null"), "null") if !can(regex("^[0-9]{12}$", target.account_id))], []))}."
  }

  validation {
    condition     = try(alltrue([for target in var.flow_scope.targets : (try(target.region, null) == null ? true : can(regex("^[a-z]{2,4}(-[a-z]+)+-[0-9]$", target.region)))]), true)
    error_message = "flow_scope.targets region must be a Region name such as eu-west-1. Invalid: ${join(", ", try([for target in var.flow_scope.targets : target.region if !(try(target.region, null) == null ? true : can(regex("^[a-z]{2,4}(-[a-z]+)+-[0-9]$", target.region)))], []))}."
  }
}

variable "alarms" {
  description = "Alarms for all three parts, off by default: set create = true. disabled skips single alarms and thresholds changes them. Both use the alarm keys <monitor>_availability, _performance, _traffic_monitored, _bytes_in, _bytes_out, _packet_loss, _round_trip, _aws_line, _aws_network, _timeouts and _retransmissions. _traffic_monitored, _bytes_in, _bytes_out, _round_trip, _timeouts and _retransmissions exist only with a threshold."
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
    condition     = alltrue([for key in var.alarms.disabled : contains(keys(local.possible_alarms), key)])
    error_message = "alarms.disabled has unknown keys: ${join(", ", [for key in var.alarms.disabled : key if !contains(keys(local.possible_alarms), key)])}. Allowed: ${join(", ", keys(local.possible_alarms))}."
  }

  validation {
    condition     = alltrue([for key in keys(var.alarms.thresholds) : contains(keys(local.possible_alarms), key)])
    error_message = "alarms.thresholds has unknown keys: ${join(", ", [for key in keys(var.alarms.thresholds) : key if !contains(keys(local.possible_alarms), key)])}. Allowed: ${join(", ", keys(local.possible_alarms))}."
  }

  validation {
    condition     = alltrue([for value in values(var.alarms.thresholds) : try(value > 0, false)])
    error_message = "alarms.thresholds must be above 0. Invalid keys: ${join(", ", [for key, value in var.alarms.thresholds : key if !try(value > 0, false)])}."
  }

  validation {
    condition     = alltrue([for key, value in var.alarms.thresholds : value <= 100 if can(regex("_(availability|performance|traffic_monitored|packet_loss)$", key))])
    error_message = "alarms.thresholds for _availability, _performance, _traffic_monitored and _packet_loss are percentages, so at most 100. Invalid keys: ${join(", ", [for key, value in var.alarms.thresholds : key if can(regex("_(availability|performance|traffic_monitored|packet_loss)$", key)) && !try(value <= 100, false)])}."
  }
}
