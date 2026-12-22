variable "application" {
  description = "Application label. First part of the rendered name <application>-<environment>-<name>, used in the Name and Application tags. Lowercase letters, digits and single hyphens, starting with a letter."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z][a-z0-9]*(-[a-z0-9]+)*$", var.application))
    error_message = "application is \"${var.application}\". Allowed: lowercase letters, digits and single hyphens, starting with a letter and not ending with a hyphen."
  }
}

variable "environment" {
  description = "Environment label: dev, staging or prod. A label only; no default or setting depends on it."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "environment is \"${var.environment}\". Allowed: dev, staging, prod."
  }
}

variable "name" {
  description = "Workload name. Second part of the rendered name and the Name tag of the instance."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z][a-z0-9]*(-[a-z0-9]+)*$", var.name))
    error_message = "name is \"${var.name}\". Allowed: lowercase letters, digits and single hyphens, starting with a letter and not ending with a hyphen."
  }
}

variable "kms_key_arn" {
  description = "ARN of the customer managed, symmetric (SYMMETRIC_DEFAULT, ENCRYPT_DECRYPT) KMS key that encrypts every trust provider, group and endpoint this module creates. Required. ARN form only; aliases and AWS managed keys are not accepted. Create the key with security/kms at the root of your stack and pass its arn."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-[0-9a-f]{32}|[0-9a-f-]{36})$", var.kms_key_arn))
    error_message = "kms_key_arn is \"${var.kms_key_arn}\". Allowed: a KMS key ARN (arn:<partition>:kms:<region>:<account>:key/<key-id or mrk-id>). Key IDs, aliases and AWS managed keys are not accepted."
  }
}

variable "description" {
  description = "Description of the Verified Access instance. Null uses the rendered name."
  type        = string
  default     = null
}

variable "fips_enabled" {
  description = "Use FIPS 140-2 validated endpoints for the instance. Default false. Changing it updates the instance in place."
  type        = bool
  default     = false
  nullable    = false
}

variable "trust_providers" {
  description = "Trust providers keyed by label. type: iam-identity-center (identity, user trust) or a device provider (jamf, crowdstrike, jumpcloud). Device providers need device_tenant_id and device_signing_key_url. policy_reference_name is the name Cedar policies use to read this provider's context (letters, digits and underscores). At least one identity provider is required. OIDC is not supported by this release."
  type = map(object({
    type                   = string
    policy_reference_name  = string
    device_tenant_id       = optional(string)
    device_signing_key_url = optional(string)
    description            = optional(string)
    tags                   = optional(map(string), {})
  }))
  nullable = false

  validation {
    condition     = length(var.trust_providers) > 0 && anytrue([for t in values(var.trust_providers) : t.type == "iam-identity-center"])
    error_message = "trust_providers needs at least one identity trust provider (type iam-identity-center). Verified Access cannot authorize without an identity source."
  }

  validation {
    condition     = alltrue([for t in values(var.trust_providers) : contains(["iam-identity-center", "jamf", "crowdstrike", "jumpcloud"], t.type)])
    error_message = "A trust provider has an unsupported type. Allowed: iam-identity-center, jamf, crowdstrike, jumpcloud (OIDC is not supported by this module)."
  }

  validation {
    condition     = alltrue([for t in values(var.trust_providers) : can(regex("^[A-Za-z0-9_]{1,128}$", t.policy_reference_name))])
    error_message = "A trust provider has an invalid policy_reference_name. Allowed: 1 to 128 letters, digits and underscores."
  }

  validation {
    condition     = alltrue([for t in values(var.trust_providers) : t.type == "iam-identity-center" || (t.device_tenant_id != null && t.device_signing_key_url != null)])
    error_message = "A device trust provider needs device_tenant_id and device_signing_key_url."
  }
}

variable "groups" {
  description = "Access groups keyed by label. policy_document is a Cedar policy (permit or forbid statements) and is required: an endpoint without a group policy grants nothing. Endpoints name a group by its key."
  type = map(object({
    policy_document = string
    description     = optional(string)
    tags            = optional(map(string), {})
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for g in values(var.groups) : can(regex("(permit|forbid)\\s*\\(", g.policy_document))])
    error_message = "A group policy_document must contain a Cedar permit or forbid statement. Empty policies are rejected."
  }
}

variable "endpoints" {
  description = "Endpoints keyed by label. group names a key of groups. type: load-balancer (load_balancer_arn, subnet_ids) or network-interface (network_interface_id). domain_certificate_arn is an ACM certificate that covers application_domain. endpoint_domain_prefix is the label in front of the generated endpoint domain. Protocol is http, https or tcp."
  type = map(object({
    group                  = string
    type                   = string
    application_domain     = string
    endpoint_domain_prefix = string
    domain_certificate_arn = string
    port                   = number
    protocol               = string
    load_balancer_arn      = optional(string)
    subnet_ids             = optional(list(string), [])
    network_interface_id   = optional(string)
    security_group_ids     = optional(list(string), [])
    description            = optional(string)
    tags                   = optional(map(string), {})
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for e in values(var.endpoints) : contains(["load-balancer", "network-interface"], e.type)])
    error_message = "An endpoints entry has an unsupported type. Allowed: load-balancer, network-interface (cidr and rds are not built by this module)."
  }

  validation {
    condition     = alltrue([for e in values(var.endpoints) : e.type != "load-balancer" || (e.load_balancer_arn != null && length(e.subnet_ids) > 0)])
    error_message = "A load-balancer endpoint needs load_balancer_arn and subnet_ids."
  }

  validation {
    condition     = alltrue([for e in values(var.endpoints) : e.type != "network-interface" || e.network_interface_id != null])
    error_message = "A network-interface endpoint needs network_interface_id."
  }

  validation {
    condition     = alltrue([for e in values(var.endpoints) : contains(["http", "https", "tcp"], e.protocol)])
    error_message = "An endpoints entry has an unsupported protocol. Allowed: http, https, tcp."
  }

  validation {
    condition     = alltrue([for e in values(var.endpoints) : e.port >= 1 && e.port <= 65535 && floor(e.port) == e.port])
    error_message = "An endpoints entry has a port outside 1 to 65535."
  }

  validation {
    condition     = alltrue([for e in values(var.endpoints) : can(regex("^[a-z0-9][a-z0-9-]{0,62}$", e.endpoint_domain_prefix))])
    error_message = "An endpoints entry has an invalid endpoint_domain_prefix. Allowed: 1 to 63 lowercase letters, digits and hyphens, not starting with a hyphen."
  }

  validation {
    condition     = alltrue([for e in values(var.endpoints) : can(regex("^arn:aws[a-z-]*:acm:[a-z0-9-]+:[0-9]{12}:certificate/[0-9a-f-]{36}$", e.domain_certificate_arn))])
    error_message = "An endpoints entry has an invalid domain_certificate_arn. Allowed: an ACM certificate ARN."
  }
}

variable "logging" {
  description = "Access logs for the instance. Set at least one destination: cloudwatch_log_group_name (an existing log group) or firehose_delivery_stream_name (an existing stream). include_trust_context adds the identity and device context to each log record."
  type = object({
    cloudwatch_log_group_name     = optional(string)
    firehose_delivery_stream_name = optional(string)
    include_trust_context         = optional(bool, false)
  })
  nullable = false

  validation {
    condition     = var.logging.cloudwatch_log_group_name != null || var.logging.firehose_delivery_stream_name != null
    error_message = "logging needs a destination: cloudwatch_log_group_name or firehose_delivery_stream_name. Verified Access access logs are required for audit."
  }
}

variable "tags" {
  description = "Caller tags, merged before the governance tags (Application, Environment, Name, ManagedBy), which win on collision. Applied to the instance, the trust providers, the groups and the endpoints."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(var.tags) <= 46
    error_message = "tags holds ${length(var.tags)} entries. Allowed: 46 or fewer, leaving headroom for the stack's default_tags (AWS allows 50 per resource)."
  }
}
