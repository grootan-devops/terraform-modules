variable "application" {
  description = "First part of the SAML provider names and the Name tags <application>-<environment>-<name>-<key>."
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
  description = "Last part of the SAML provider name. A name above 128 characters is shortened and ends in a hash."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_.-]+$", var.name))
    error_message = "name must be non-empty and contain only letters, digits and _ . -. Got \"${var.name}\"."
  }

  validation {
    condition     = length(var.application) + length(var.environment) + length(var.name) + 2 <= 191
    error_message = "The rendered name <application>-<environment>-<name> must be at most 191 characters, which leaves room for the key in the Name tag. Got application=${length(var.application)}, environment=${length(var.environment)}, name=${length(var.name)}, rendered=${length(var.application) + length(var.environment) + length(var.name) + 2}."
  }
}

variable "tags" {
  description = "Additional tags. At most 46. The governance tags Application, Environment, Name and ManagedBy always win."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(var.tags) <= 46
    error_message = "tags allows at most 46 entries (IAM takes 50 tags and the 4 governance tags use the rest). Got ${length(var.tags)}."
  }

  validation {
    condition = alltrue([
      for key, value in var.tags :
      can(regex("^[\\p{L}\\p{Z}\\p{N}_.:/=+@-]{1,128}$", key)) && can(regex("^[\\p{L}\\p{Z}\\p{N}_.:/=+@-]{0,256}$", value))
    ])
    error_message = "tags keys must be 1 to 128 and values 0 to 256 characters of letters, digits, spaces and _ . : / = + @ -. Invalid keys: ${join(", ", [for key, value in var.tags : key if !(can(regex("^[\\p{L}\\p{Z}\\p{N}_.:/=+@-]{1,128}$", key)) && can(regex("^[\\p{L}\\p{Z}\\p{N}_.:/=+@-]{0,256}$", value)))])}."
  }

  validation {
    condition     = alltrue([for key in keys(var.tags) : !startswith(lower(key), "aws:")])
    error_message = "tags keys must not start with aws: in any case (reserved by AWS). Invalid: ${join(", ", [for key in keys(var.tags) : key if startswith(lower(key), "aws:")])}."
  }

  validation {
    condition     = length(distinct([for key in keys(var.tags) : lower(key)])) == length(var.tags)
    error_message = "tags keys must be unique ignoring case (IAM tag keys are not case-sensitive). Got: ${join(", ", keys(var.tags))}."
  }

  validation {
    condition = alltrue([
      for key in keys(var.tags) :
      !contains(["application", "environment", "name", "managedby"], lower(key)) || contains(["Application", "Environment", "Name", "ManagedBy"], key)
    ])
    error_message = "tags keys must not differ only by case from a governance tag (Application, Environment, Name, ManagedBy). Invalid: ${join(", ", [for key in keys(var.tags) : key if contains(["application", "environment", "name", "managedby"], lower(key)) && !contains(["Application", "Environment", "Name", "ManagedBy"], key)])}."
  }
}

variable "oidc_providers" {
  description = "OIDC providers, such as GitHub Actions or EKS clusters. Per label: url, the https issuer; client_ids, the accepted audiences; thumbprints, only for an issuer whose certificate no public authority signed. Changing url or the label replaces the provider."
  type = map(object({
    url         = string
    client_ids  = optional(set(string), ["sts.amazonaws.com"])
    thumbprints = optional(list(string), [])
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length(var.oidc_providers) + length(var.saml_providers) > 0
    error_message = "Set at least one entry in oidc_providers or saml_providers."
  }

  validation {
    condition     = alltrue([for key in keys(var.oidc_providers) : can(regex("^[a-z][a-z0-9_-]{0,63}$", key))])
    error_message = "oidc_providers keys must start with a lowercase letter and have only lowercase letters, digits, _ and -, at most 64. Invalid keys: ${join(", ", [for key in keys(var.oidc_providers) : key if !can(regex("^[a-z][a-z0-9_-]{0,63}$", key))])}."
  }

  validation {
    condition     = alltrue([for oidc in values(var.oidc_providers) : oidc != null])
    error_message = "oidc_providers entries must not be null; remove the key instead. Null keys: ${join(", ", [for key, oidc in var.oidc_providers : key if oidc == null])}."
  }

  validation {
    condition     = alltrue([for key, oidc in var.oidc_providers : oidc == null || try(can(regex("^https://[A-Za-z0-9.-]+(/[^\\s?#]*)?$", oidc.url)) && length(oidc.url) <= 255, false)])
    error_message = "oidc_providers[*].url must be https://<host>/<path> without port, query or fragment, at most 255 characters. Invalid keys: ${join(", ", [for key, oidc in var.oidc_providers : key if !(oidc == null || try(can(regex("^https://[A-Za-z0-9.-]+(/[^\\s?#]*)?$", oidc.url)) && length(oidc.url) <= 255, false))])}."
  }

  validation {
    condition     = length(distinct([for oidc in values(var.oidc_providers) : try(trimsuffix(lower(oidc.url), "/"), "null")])) == length(var.oidc_providers)
    error_message = "oidc_providers must not use a url twice: an account can register each issuer once. Got: ${join(", ", [for oidc in values(var.oidc_providers) : try(coalesce(oidc.url, "null"), "null")])}."
  }

  validation {
    condition     = alltrue([for key, oidc in var.oidc_providers : oidc == null || try(length(oidc.client_ids) >= 1 && length(oidc.client_ids) <= 100 && alltrue([for id in oidc.client_ids : length(id) >= 1 && length(id) <= 255]), false)])
    error_message = "oidc_providers[*].client_ids must be 1 to 100 values of 1 to 255 characters. Invalid keys: ${join(", ", [for key, oidc in var.oidc_providers : key if !(oidc == null || try(length(oidc.client_ids) >= 1 && length(oidc.client_ids) <= 100 && alltrue([for id in oidc.client_ids : length(id) >= 1 && length(id) <= 255]), false))])}."
  }

  validation {
    condition     = alltrue([for key, oidc in var.oidc_providers : oidc == null || try(length(oidc.thumbprints) <= 5 && alltrue([for thumbprint in oidc.thumbprints : can(regex("^[0-9a-f]{40}$", thumbprint))]), false)])
    error_message = "oidc_providers[*].thumbprints must be at most 5 SHA-1 values of 40 lowercase hex characters. Invalid keys: ${join(", ", [for key, oidc in var.oidc_providers : key if !(oidc == null || try(length(oidc.thumbprints) <= 5 && alltrue([for thumbprint in oidc.thumbprints : can(regex("^[0-9a-f]{40}$", thumbprint))]), false))])}."
  }
}

variable "saml_providers" {
  description = "SAML 2.0 providers, such as Okta or Entra ID. Per label: metadata_document, the XML that the provider gives you; it is public. Changing the label replaces the provider."
  type = map(object({
    metadata_document = string
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in keys(var.saml_providers) : can(regex("^[a-z][a-z0-9_-]{0,63}$", key))])
    error_message = "saml_providers keys must start with a lowercase letter and have only lowercase letters, digits, _ and -, at most 64. Invalid keys: ${join(", ", [for key in keys(var.saml_providers) : key if !can(regex("^[a-z][a-z0-9_-]{0,63}$", key))])}."
  }

  validation {
    condition     = alltrue([for saml in values(var.saml_providers) : saml != null])
    error_message = "saml_providers entries must not be null; remove the key instead. Null keys: ${join(", ", [for key, saml in var.saml_providers : key if saml == null])}."
  }

  validation {
    condition     = alltrue([for key, saml in var.saml_providers : saml == null || try(can(regex("EntityDescriptor", saml.metadata_document)) && length(saml.metadata_document) >= 1000 && length(saml.metadata_document) <= 10000000, false)])
    error_message = "saml_providers[*].metadata_document must be SAML metadata XML with an EntityDescriptor, 1,000 to 10,000,000 characters. Invalid keys: ${join(", ", [for key, saml in var.saml_providers : key if !(saml == null || try(can(regex("EntityDescriptor", saml.metadata_document)) && length(saml.metadata_document) >= 1000 && length(saml.metadata_document) <= 10000000, false))])}."
  }
}
