variable "application" {
  description = "Application name. The rendered name is <application>-<environment>-<name>."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]{0,30}[a-z0-9]$", var.application))
    error_message = "application must be 2 to 32 characters: lowercase letters, digits and hyphens, not starting or ending with a hyphen. Got \"${var.application}\"."
  }
}

variable "environment" {
  description = "Environment label: dev, staging or prod. A label only; no default or check depends on it."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "environment must be one of dev, staging or prod. Got \"${var.environment}\"."
  }
}

variable "name" {
  description = "Name of this Client VPN endpoint within the application and environment. The rendered name is <application>-<environment>-<name>."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]{0,30}[a-z0-9]$", var.name))
    error_message = "name must be 2 to 32 characters: lowercase letters, digits and hyphens, not starting or ending with a hyphen. Got \"${var.name}\"."
  }
}

variable "tags" {
  description = "Caller tags. Merged before the governance tags, so the governance tags win on a key collision."
  type        = map(string)
  default     = {}
  nullable    = false
}

variable "kms_key_arn" {
  description = "ARN (or key ID) of the customer managed KMS key that encrypts the connection log group. Required. Create the key with security/kms at the root of your stack and pass its arn. The key policy must let logs.<region>.amazonaws.com use it for the log group (see the README)."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-)?[0-9a-f-]+$", var.kms_key_arn)) || can(regex("^[0-9a-f-]{36}$|^mrk-[0-9a-f]{32}$", var.kms_key_arn))
    error_message = "kms_key_arn must be a KMS key ARN or key ID. Aliases and AWS managed keys are not accepted."
  }
}

variable "subnet_ids" {
  description = "Subnets the endpoint associates with, one per Availability Zone for availability. Each subnet gets a network association, keyed by subnet ID."
  type        = list(string)
  nullable    = false

  validation {
    condition     = length(var.subnet_ids) > 0 && length(distinct(var.subnet_ids)) == length(var.subnet_ids) && alltrue([for s in var.subnet_ids : can(regex("^subnet-[0-9a-f]{8,17}$", s))])
    error_message = "subnet_ids must hold at least one unique subnet ID (subnet-...)."
  }
}

variable "security_group_ids" {
  description = "Security groups applied to the endpoint's client traffic. At least one; the module does not create a security group."
  type        = list(string)
  nullable    = false

  validation {
    condition     = length(var.security_group_ids) > 0 && alltrue([for g in var.security_group_ids : can(regex("^sg-[0-9a-f]{8,17}$", g))])
    error_message = "security_group_ids must hold at least one security group ID (sg-...)."
  }
}

variable "client_cidr_block" {
  description = "IPv4 CIDR the endpoint assigns to clients. Must not overlap the VPC or any network the clients reach. Prefix length 12 to 22."
  type        = string
  nullable    = false

  validation {
    condition     = can(cidrnetmask(var.client_cidr_block)) && cidrsubnet(var.client_cidr_block, 0, 0) == var.client_cidr_block && tonumber(split("/", var.client_cidr_block)[1]) >= 12 && tonumber(split("/", var.client_cidr_block)[1]) <= 22
    error_message = "client_cidr_block must be an IPv4 CIDR in canonical form with a prefix length from 12 to 22. Got \"${var.client_cidr_block}\"."
  }
}

variable "server_certificate_arn" {
  description = "ARN of the server certificate in AWS Certificate Manager (ACM), in the same Region as the endpoint."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^arn:aws[a-z-]*:acm:[a-z0-9-]+:[0-9]{12}:certificate/[0-9a-f-]{36}$", var.server_certificate_arn))
    error_message = "server_certificate_arn must be an ACM certificate ARN (arn:aws:acm:<region>:<account>:certificate/<id>)."
  }
}

variable "authentication" {
  description = <<-EOT
    Client authentication. There is no unauthenticated mode. type = federated uses a SAML identity provider (IAM SAML provider ARN; IAM Identity Center reaches the endpoint through its SAML application). type = certificate uses mutual TLS with a client root certificate chain in ACM.
  EOT
  type = object({
    type                       = string
    saml_provider_arn          = optional(string)
    root_certificate_chain_arn = optional(string)
  })
  nullable = false

  validation {
    condition     = contains(["federated", "certificate"], var.authentication.type)
    error_message = "authentication.type must be \"federated\" or \"certificate\". Unauthenticated access is not supported."
  }

  validation {
    condition = var.authentication.type != "federated" ? true : (
      var.authentication.saml_provider_arn != null &&
      can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:saml-provider/", coalesce(var.authentication.saml_provider_arn, "none"))) &&
      var.authentication.root_certificate_chain_arn == null
    )
    error_message = "authentication.type = federated needs saml_provider_arn (arn:aws:iam::<account>:saml-provider/<name>) and no root_certificate_chain_arn."
  }

  validation {
    condition = var.authentication.type != "certificate" ? true : (
      var.authentication.root_certificate_chain_arn != null &&
      can(regex("^arn:aws[a-z-]*:acm:[a-z0-9-]+:[0-9]{12}:certificate/[0-9a-f-]{36}$", coalesce(var.authentication.root_certificate_chain_arn, "none"))) &&
      var.authentication.saml_provider_arn == null
    )
    error_message = "authentication.type = certificate needs root_certificate_chain_arn (an ACM certificate ARN) and no saml_provider_arn."
  }
}

variable "split_tunnel" {
  description = "Split tunnel: when true, only traffic for the VPC and authorized routes goes through the VPN; all other traffic uses the client's own internet route. Default true, so only the traffic the endpoint serves uses the VPN."
  type        = bool
  default     = true
  nullable    = false
}

variable "session_timeout_hours" {
  description = "Maximum session length in hours, after which the client must reconnect and re-authenticate. Valid: 8, 10, 12 or 24."
  type        = number
  default     = 12

  validation {
    condition     = contains([8, 10, 12, 24], var.session_timeout_hours)
    error_message = "session_timeout_hours must be 8, 10, 12 or 24. Got ${var.session_timeout_hours}."
  }
}

variable "transport_protocol" {
  description = "Transport protocol for the VPN: udp or tcp."
  type        = string
  default     = "udp"

  validation {
    condition     = contains(["udp", "tcp"], var.transport_protocol)
    error_message = "transport_protocol must be \"udp\" or \"tcp\"."
  }
}

variable "vpn_port" {
  description = "Port the endpoint listens on: 443 or 1194."
  type        = number
  default     = 443

  validation {
    condition     = contains([443, 1194], var.vpn_port)
    error_message = "vpn_port must be 443 or 1194. Got ${var.vpn_port}."
  }
}

variable "dns_servers" {
  description = "DNS servers pushed to clients. Empty means the VPC resolver is used by default."
  type        = list(string)
  default     = []
  nullable    = false

  validation {
    condition     = alltrue([for d in var.dns_servers : can(cidrhost("${d}/32", 0))])
    error_message = "dns_servers must be IPv4 addresses."
  }
}

variable "logging" {
  description = "Connection logs go to an owned CloudWatch log group, always enabled, encrypted with kms_key_arn. retention_in_days defaults to 90."
  type = object({
    retention_in_days = optional(number, 90)
  })
  default  = {}
  nullable = false

  validation {
    condition     = contains([1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, 3653], var.logging.retention_in_days)
    error_message = "logging.retention_in_days must be a CloudWatch Logs retention value (for example 30, 90, 365)."
  }
}

variable "authorization_rules" {
  description = "Authorization rules, keyed by a stable name. target_cidr is the network clients may reach. access_group_id limits the rule to a directory group (SAML group or AD group); null authorizes all groups. Clients reach nothing until a rule authorizes it."
  type = map(object({
    target_cidr     = string
    access_group_id = optional(string)
    description     = optional(string)
  }))
  default = {}

  validation {
    condition     = alltrue([for r in values(var.authorization_rules) : can(cidrnetmask(r.target_cidr)) && cidrsubnet(r.target_cidr, 0, 0) == r.target_cidr])
    error_message = "authorization_rules.*.target_cidr must be an IPv4 CIDR in canonical form."
  }
}

variable "routes" {
  description = "Client VPN routes, keyed by a stable name. destination_cidr is routed through the association of target_subnet_id, which must be one of subnet_ids."
  type = map(object({
    destination_cidr = string
    target_subnet_id = string
    description      = optional(string)
  }))
  default = {}

  validation {
    condition     = alltrue([for r in values(var.routes) : can(cidrnetmask(r.destination_cidr)) && cidrsubnet(r.destination_cidr, 0, 0) == r.destination_cidr])
    error_message = "routes.*.destination_cidr must be an IPv4 CIDR in canonical form."
  }
}
