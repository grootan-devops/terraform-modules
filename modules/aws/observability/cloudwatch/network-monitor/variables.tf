variable "application" {
  description = "Application label, part of the rendered name application-environment-name and the Application tag. Non-empty; letters, digits and _ + = . @ - only."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_+=.@-]+$", var.application))
    error_message = "application must be non-empty and contain only letters, digits and _ + = . @ -. Got \"${var.application}\"."
  }
}

variable "environment" {
  description = "Environment label: dev, staging or prod. A label only; no default or setting depends on it."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "environment must be one of dev, staging or prod. Got \"${var.environment}\"."
  }
}

variable "name" {
  description = "Component name, part of the rendered name application-environment-name (the monitor name). Non-empty; letters, digits and _ + = . @ - only. The rendered name is at most 255 characters."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_+=.@-]+$", var.name)) && length(var.application) + length(var.environment) + length(var.name) + 2 <= 255
    error_message = "name must be non-empty, contain only letters, digits and _ + = . @ -, and keep the rendered name at most 255 characters. Got \"${var.name}\"."
  }
}

variable "tags" {
  description = "Additional tags. At most 46 entries. Governance tags (Application, Environment, Name, ManagedBy) are merged last and win."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(var.tags) <= 46
    error_message = "tags allows at most 46 entries. Got ${length(var.tags)}."
  }

  validation {
    condition     = alltrue([for key in keys(var.tags) : !startswith(lower(key), "aws:")])
    error_message = "tags keys must not start with aws: in any case."
  }
}

variable "aggregation_period" {
  description = "Aggregation period of probe results in seconds: 30 or 60."
  type        = number
  default     = 60

  validation {
    condition     = contains([30, 60], var.aggregation_period)
    error_message = "aggregation_period must be 30 or 60. Got ${var.aggregation_period}."
  }
}

variable "probes" {
  description = "Probes keyed by a stable probe name. Each probe: source_subnet_arn (subnet ARN the probe runs from), destination (IPv4 or IPv6 address), protocol (TCP or ICMP), destination_port (required for TCP, must be null for ICMP), packet_size (56 to 8500, default 56). Required and non-empty; no default probes."
  type = map(object({
    source_subnet_arn = string
    destination       = string
    protocol          = string
    destination_port  = optional(number, null)
    packet_size       = optional(number, 56)
  }))
  nullable = false

  validation {
    condition     = length(var.probes) >= 1
    error_message = "probes must define at least one probe. The module adds no default probes."
  }

  validation {
    condition     = alltrue([for p in values(var.probes) : can(regex("^arn:aws[a-z-]*:ec2:[a-z0-9-]+:[0-9]{12}:subnet/subnet-[0-9a-f]+$", p.source_subnet_arn))])
    error_message = "Each probe source_subnet_arn must be a subnet ARN (arn:<partition>:ec2:<region>:<account>:subnet/subnet-...)."
  }

  validation {
    condition     = alltrue([for p in values(var.probes) : can(cidrhost("${p.destination}/${length(regexall(":", p.destination)) > 0 ? 128 : 32}", 0))])
    error_message = "Each probe destination must be an IPv4 or IPv6 address (not a name or CIDR)."
  }

  validation {
    condition     = alltrue([for p in values(var.probes) : contains(["TCP", "ICMP"], p.protocol)])
    error_message = "Each probe protocol must be TCP or ICMP. Invalid: ${join(", ", [for k, p in var.probes : "${k}=${p.protocol}" if !contains(["TCP", "ICMP"], p.protocol)])}."
  }

  validation {
    condition     = alltrue([for p in values(var.probes) : p.protocol == "TCP" ? (p.destination_port != null && try(p.destination_port >= 1 && p.destination_port <= 65535, false)) : p.destination_port == null])
    error_message = "A TCP probe needs destination_port 1 to 65535; an ICMP probe must not set destination_port."
  }

  validation {
    condition     = alltrue([for p in values(var.probes) : p.packet_size >= 56 && p.packet_size <= 8500])
    error_message = "Each probe packet_size must be between 56 and 8500."
  }
}
