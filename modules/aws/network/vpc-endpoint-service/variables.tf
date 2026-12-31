variable "application" {
  description = "First part of the name <application>-<environment>-<name> and the Application tag."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_.-]+$", var.application))
    error_message = "application must be non-empty and contain only letters, digits and _ . -. Got \"${var.application}\"."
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
  description = "Last part of the name <application>-<environment>-<name>."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_.-]+$", var.name))
    error_message = "name must be non-empty and contain only letters, digits and _ . -. Got \"${var.name}\"."
  }

  validation {
    condition     = length(var.application) + length(var.environment) + length(var.name) + 2 <= 191
    error_message = "The rendered name <application>-<environment>-<name> must be at most 191 characters, which leaves room for the alarm keys. Got ${length(var.application) + length(var.environment) + length(var.name) + 2}."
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
    condition     = alltrue([for key in keys(var.tags) : !startswith(lower(key), "aws:")])
    error_message = "tags keys must not start with aws:, which AWS reserves."
  }
}

variable "network_load_balancer_arns" {
  description = "Network Load Balancers behind the service, by a key of your choice, for example { main = module.nlb.arn }. Give these or gateway_load_balancer_arns."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = alltrue([for arn in values(var.network_load_balancer_arns) : can(regex("^arn:aws[a-z-]*:elasticloadbalancing:[a-z0-9-]+:[0-9]{12}:loadbalancer/net/[A-Za-z0-9-]+/[0-9a-f]+$", arn))])
    error_message = "network_load_balancer_arns values must be ARNs of Network Load Balancers."
  }

  validation {
    condition     = (length(var.network_load_balancer_arns) > 0) != (length(var.gateway_load_balancer_arns) > 0)
    error_message = "Set exactly one of network_load_balancer_arns and gateway_load_balancer_arns, with at least one entry."
  }
}

variable "gateway_load_balancer_arns" {
  description = "Gateway Load Balancers behind the service, by a key of your choice. Give these or network_load_balancer_arns."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = alltrue([for arn in values(var.gateway_load_balancer_arns) : can(regex("^arn:aws[a-z-]*:elasticloadbalancing:[a-z0-9-]+:[0-9]{12}:loadbalancer/gwy/[A-Za-z0-9-]+/[0-9a-f]+$", arn))])
    error_message = "gateway_load_balancer_arns values must be ARNs of Gateway Load Balancers."
  }
}

variable "allowed_principals" {
  description = "Who may create an endpoint to the service, by a key of your choice: the ARN of an account (arn:aws:iam::<account>:root), a role or a user. Nobody by default, also not your own account."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = alltrue([for key in keys(var.allowed_principals) : can(regex("^[A-Za-z0-9_.-]{1,64}$", key)) && key != "everyone"])
    error_message = "allowed_principals keys must be 1 to 64 letters, digits and _ . -. The key everyone is reserved for allow_all_principals."
  }

  validation {
    condition     = alltrue([for arn in values(var.allowed_principals) : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:(root|role/[A-Za-z0-9+=,.@_/-]+|user/[A-Za-z0-9+=,.@_/-]+)$", arn))])
    error_message = "allowed_principals values must be the ARN of an account (arn:aws:iam::<account>:root), a role or a user. For everyone, set allow_all_principals."
  }
}

variable "allow_all_principals" {
  description = "Lets every AWS account find the service and ask for a connection. With acceptance_required = false, anybody who knows the service name can reach the load balancer."
  type        = bool
  default     = false
  nullable    = false
}

variable "acceptance_required" {
  description = "true: each connection waits until it is accepted, in accept_connections, the console or the CLI. false: AWS accepts every allowed principal by itself."
  type        = bool
  default     = true
  nullable    = false
}

variable "accept_connections" {
  description = "Endpoint connections to accept, by a key of your choice, for example { orders = \"vpce-0123456789abcdef0\" }."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = alltrue([for id in values(var.accept_connections) : can(regex("^vpce-[0-9a-f]+$", id))])
    error_message = "accept_connections values must be VPC endpoint IDs such as vpce-0123456789abcdef0."
  }

  validation {
    condition     = length(var.accept_connections) == 0 || var.acceptance_required
    error_message = "accept_connections needs acceptance_required = true. Without it, AWS accepts connections by itself."
  }
}

variable "private_dns" {
  description = "Own DNS name for the service, for Network Load Balancers. Create the TXT record of the output private_dns_name_configuration in the public zone of the domain, then set verify = true. wait_for_verification waits up to 30 minutes."
  type = object({
    name                  = string
    verify                = optional(bool, false)
    wait_for_verification = optional(bool, false)
  })
  default = null

  validation {
    condition     = var.private_dns == null ? true : can(regex("^(\\*\\.)?([a-z0-9_-]{1,63}\\.)+[a-z0-9-]{2,63}$", var.private_dns.name)) && try(length(var.private_dns.name) <= 255, false)
    error_message = "private_dns.name must be a lowercase domain name such as api.example.com or *.example.com."
  }

  validation {
    condition     = var.private_dns == null ? true : length(var.gateway_load_balancer_arns) == 0
    error_message = "private_dns is not supported for Gateway Load Balancer services."
  }

  validation {
    condition     = var.private_dns == null ? true : var.private_dns.verify || !var.private_dns.wait_for_verification
    error_message = "private_dns.wait_for_verification needs verify = true."
  }
}

variable "supported_regions" {
  description = "More Regions from which consumers can connect, for Network Load Balancers. Your own Region is added by the module. To take the last one away, write your own Region. AWS charges by the hour for each other Region from which an endpoint is connected."
  type        = set(string)
  default     = []
  nullable    = false

  validation {
    condition     = alltrue([for region in var.supported_regions : can(regex("^[a-z]{2}(-[a-z]+)+-[0-9]$", region))])
    error_message = "supported_regions must hold Region names such as eu-central-1."
  }

  validation {
    condition     = length(var.supported_regions) == 0 || length(var.gateway_load_balancer_arns) == 0
    error_message = "supported_regions is not supported for Gateway Load Balancer services."
  }
}

variable "supported_ip_address_types" {
  description = "IP versions that consumers can use: ipv4, ipv6 or both. ipv6 needs dualstack load balancers."
  type        = set(string)
  default     = ["ipv4"]
  nullable    = false

  validation {
    condition     = length(var.supported_ip_address_types) > 0 && length(setsubtract(var.supported_ip_address_types, ["ipv4", "ipv6"])) == 0
    error_message = "supported_ip_address_types must hold ipv4, ipv6 or both."
  }
}

variable "notifications" {
  description = "Messages to an SNS topic about connections, off by default. events: Connect, Accept, Reject, Delete. The key and the policy of the topic must allow vpce.amazonaws.com."
  type = object({
    sns_topic_arn = string
    events        = optional(set(string), ["Connect", "Accept", "Reject", "Delete"])
  })
  default = null

  validation {
    condition     = var.notifications == null ? true : can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}$", var.notifications.sns_topic_arn))
    error_message = "notifications.sns_topic_arn must be the ARN of a standard SNS topic."
  }

  validation {
    condition     = var.notifications == null ? true : try(length(var.notifications.events) > 0 && length(setsubtract(var.notifications.events, ["Connect", "Accept", "Reject", "Delete"])) == 0, false)
    error_message = "notifications.events must hold at least one of Connect, Accept, Reject and Delete."
  }
}

variable "alarms" {
  description = "CloudWatch alarms, off by default: rst_packets_sent (more resets than the threshold) and endpoints_count (fewer connected endpoints than the threshold). Each exists only with a threshold. disabled skips single keys."
  type = object({
    create        = optional(bool, false)
    sns_topic_arn = optional(string, null)
    disabled      = optional(set(string), [])
    thresholds    = optional(map(number), {})
  })
  default  = {}
  nullable = false

  validation {
    condition     = length(setsubtract(setunion(var.alarms.disabled, keys(var.alarms.thresholds)), ["rst_packets_sent", "endpoints_count"])) == 0
    error_message = "alarms.disabled and alarms.thresholds take only rst_packets_sent and endpoints_count."
  }

  validation {
    condition     = alltrue([for value in values(var.alarms.thresholds) : try(value >= 0, false)])
    error_message = "alarms.thresholds values must be 0 or higher."
  }
}
