variable "application" {
  description = "First part of the SAML provider name and the Name tag <application>-<environment>-<name>."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_.-]+$", var.application))
    error_message = "application must be non-empty and contain only letters, digits and _ . -. Got \"${var.application}\"."
  }
}

variable "environment" {
  description = "Environment label: dev, staging or prod. No default depends on it."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "environment must be one of dev, staging or prod. Got \"${var.environment}\"."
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
    condition     = length(var.application) + length(var.environment) + length(var.name) + 2 <= 256
    error_message = "The rendered name <application>-<environment>-<name> must be at most 256 characters (the Name tag value limit). Got application=${length(var.application)}, environment=${length(var.environment)}, name=${length(var.name)}, rendered=${length(var.application) + length(var.environment) + length(var.name) + 2}."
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

variable "oidc" {
  description = "OIDC provider, such as GitHub Actions or an EKS cluster. url is the https issuer, client_ids the accepted audiences. thumbprints are only for an issuer whose certificate no public authority signed; once set, removing them has no effect. Changing url replaces the provider."
  type = object({
    url         = string
    client_ids  = optional(set(string), ["sts.amazonaws.com"])
    thumbprints = optional(list(string), [])
  })
  default = null

  validation {
    condition     = (var.oidc != null) != (var.saml != null)
    error_message = "Set exactly one of oidc and saml. Call the module once per provider. Got ${var.oidc != null && var.saml != null ? "both" : "neither"}."
  }

  validation {
    condition     = var.oidc == null || try(can(regex("^https://[A-Za-z0-9.-]+(/[^\\s?#]*)?$", var.oidc.url)) && length(var.oidc.url) <= 255, false)
    error_message = "oidc.url must be https://<host>/<path> without port, query or fragment, at most 255 characters. Got \"${try(coalesce(var.oidc.url, "null"), "null")}\"."
  }

  validation {
    condition     = var.oidc == null || try(length(var.oidc.client_ids) >= 1 && length(var.oidc.client_ids) <= 100 && alltrue([for id in var.oidc.client_ids : length(id) >= 1 && length(id) <= 255]), false)
    error_message = "oidc.client_ids must be 1 to 100 values of 1 to 255 characters. Got: ${try(join(", ", [for id in var.oidc.client_ids : coalesce(id, "null")]), "null")}."
  }

  validation {
    condition     = var.oidc == null || try(length(var.oidc.thumbprints) <= 5 && alltrue([for thumbprint in var.oidc.thumbprints : can(regex("^[0-9a-f]{40}$", thumbprint))]), false)
    error_message = "oidc.thumbprints must be at most 5 SHA-1 values of 40 lowercase hex characters. Got: ${try(join(", ", [for thumbprint in var.oidc.thumbprints : coalesce(thumbprint, "null")]), "null")}."
  }
}

variable "saml" {
  description = "SAML 2.0 provider, such as Okta or Entra ID. metadata_document is the XML that the provider gives you; it is public."
  type = object({
    metadata_document = string
  })
  default = null

  validation {
    condition     = var.saml == null || try(can(regex("EntityDescriptor", var.saml.metadata_document)) && length(var.saml.metadata_document) >= 1000 && length(var.saml.metadata_document) <= 10000000, false)
    error_message = "saml.metadata_document must be SAML metadata XML with an EntityDescriptor, 1,000 to 10,000,000 characters. Got ${try(length(var.saml.metadata_document), 0)} characters."
  }
}
