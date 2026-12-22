variable "application" {
  description = "Application label, first part of the rendered name application-environment-name and the Application tag. Letters, digits, hyphens and underscores."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_-]+$", var.application))
    error_message = "application is \"${var.application}\". Allowed: one or more letters, digits, hyphens or underscores."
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
  description = "Component name. The SAML provider is named <application>-<environment>-<name>. Letters, digits, hyphens and underscores; the rendered name is at most 128 characters (IAM SAML provider name limit)."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_-]+$", var.name))
    error_message = "name is \"${var.name}\". Allowed: one or more letters, digits, hyphens or underscores."
  }

  validation {
    condition     = length("${var.application}-${var.environment}-${var.name}") <= 128
    error_message = "The rendered name \"${var.application}-${var.environment}-${var.name}\" is longer than 128 characters. Shorten application or name."
  }
}

variable "tags" {
  description = "Caller tags merged under the four mandatory tags. At most 46."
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

variable "oidc" {
  description = "IAM OIDC identity provider for an issuer such as an EKS cluster or a CI system. Set create = true to create it. url is the https issuer URL (forces replacement if changed). client_ids are the audiences (at least one when created). thumbprints are optional SHA-1 thumbprints (40 lowercase hex characters, at most 5)."
  type = object({
    create      = optional(bool, false)
    url         = optional(string, null)
    client_ids  = optional(list(string), [])
    thumbprints = optional(list(string), [])
  })
  default  = {}
  nullable = false

  validation {
    condition     = !var.oidc.create || (var.oidc.url != null && can(regex("^https://[^\\s?#]+$", coalesce(var.oidc.url, "x"))) && length(coalesce(var.oidc.url, "")) <= 255)
    error_message = "oidc.url \"${coalesce(var.oidc.url, "null")}\" must be an https URL of at most 255 characters with no query or fragment, for example https://oidc.eks.us-east-1.amazonaws.com/id/EXAMPLE. Allowed: https://<host>/<path>."
  }

  validation {
    condition     = !var.oidc.create || (length(var.oidc.client_ids) >= 1 && length(var.oidc.client_ids) <= 100)
    error_message = "oidc.client_ids must hold 1 to 100 client IDs when oidc.create is true. Got ${length(var.oidc.client_ids)}."
  }

  validation {
    condition     = alltrue([for id in var.oidc.client_ids : length(id) >= 1 && length(id) <= 255])
    error_message = "Each oidc.client_ids entry must be 1 to 255 characters."
  }

  validation {
    condition     = length(var.oidc.thumbprints) <= 5 && alltrue([for t in var.oidc.thumbprints : can(regex("^[0-9a-f]{40}$", t))])
    error_message = "oidc.thumbprints allows at most 5 entries, each 40 lowercase hex characters (a SHA-1 thumbprint). Invalid: ${jsonencode([for t in var.oidc.thumbprints : t if !can(regex("^[0-9a-f]{40}$", t))])}; count ${length(var.oidc.thumbprints)}."
  }
}

variable "saml" {
  description = "IAM SAML identity provider. Set create = true to create it from metadata_document, the SAML 2.0 metadata XML from the identity provider. The metadata is public and is not a secret; it is stored in state."
  type = object({
    create            = optional(bool, false)
    metadata_document = optional(string, null)
  })
  default  = {}
  nullable = false

  validation {
    condition     = !var.saml.create || (var.saml.metadata_document != null && can(regex("EntityDescriptor", coalesce(var.saml.metadata_document, ""))))
    error_message = "saml.metadata_document must be SAML 2.0 metadata XML containing an EntityDescriptor element when saml.create is true."
  }

  validation {
    condition     = var.saml.metadata_document == null || length(var.saml.metadata_document) <= 10000000
    error_message = "saml.metadata_document is larger than 10 MB, the IAM limit."
  }

  validation {
    condition     = var.saml.create || var.oidc.create
    error_message = "Enable at least one provider: set oidc.create or saml.create to true."
  }
}
