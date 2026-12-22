variable "application" {
  description = "The name of the application. Used in the rendered name."
  type        = string
}

variable "environment" {
  description = "Deployment environment label. One of dev, staging or prod."
  type        = string

  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "environment must be one of dev, staging, prod. Got \"${var.environment}\"."
  }
}

variable "name" {
  description = "The name suffix for the policy store. The store is named <application>-<environment>-<name>."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9-]{1,40}$", var.name))
    error_message = "name must be 1 to 40 lowercase letters, digits or hyphens. Got \"${var.name}\"."
  }
}

variable "policy_store" {
  description = "Policy store settings. validation_mode STRICT validates policies and template-linked policies against the schema. deletion_protection blocks deleting the store while enabled."
  type = object({
    description         = optional(string, null)
    validation_mode     = optional(string, "STRICT")
    deletion_protection = optional(bool, true)
  })
  default = {}

  validation {
    condition     = contains(["OFF", "STRICT"], var.policy_store.validation_mode)
    error_message = "policy_store.validation_mode must be OFF or STRICT. Got \"${var.policy_store.validation_mode}\"."
  }
}

variable "schema" {
  description = "Cedar schema for the store, as a Cedar JSON document. Null creates no schema. Policies in STRICT mode need a schema."
  type = object({
    cedar_json = string
  })
  default = null

  validation {
    condition     = var.schema == null ? true : can(jsondecode(var.schema.cedar_json))
    error_message = "schema.cedar_json must be a valid JSON document (Cedar JSON schema format)."
  }
}

variable "policies" {
  description = "Static Cedar policies, keyed by a stable name. statement is the Cedar policy text."
  type = map(object({
    statement   = string
    description = optional(string, null)
  }))
  default = {}

  validation {
    condition     = alltrue([for p in values(var.policies) : length(trimspace(p.statement)) > 0])
    error_message = "Every static policy needs a non-empty statement."
  }
}

variable "policy_templates" {
  description = "Policy templates, keyed by a stable name. Template-linked policies reference a key of this map."
  type = map(object({
    statement   = string
    description = optional(string, null)
  }))
  default = {}

  validation {
    condition     = alltrue([for t in values(var.policy_templates) : length(trimspace(t.statement)) > 0])
    error_message = "Every policy template needs a non-empty statement."
  }
}

variable "template_linked_policies" {
  description = "Template-linked policies, keyed by a stable name. policy_template_key must be a key of policy_templates. principal and resource are optional entity references; set entity_type and entity_id together."
  type = map(object({
    policy_template_key = string
    principal = optional(object({
      entity_type = string
      entity_id   = string
    }), null)
    resource = optional(object({
      entity_type = string
      entity_id   = string
    }), null)
  }))
  default = {}

  validation {
    condition = alltrue([
      for p in values(var.template_linked_policies) :
      (p.principal == null ? true : length(trimspace(p.principal.entity_type)) > 0 && length(trimspace(p.principal.entity_id)) > 0) &&
      (p.resource == null ? true : length(trimspace(p.resource.entity_type)) > 0 && length(trimspace(p.resource.entity_id)) > 0)
    ])
    error_message = "A template-linked principal or resource needs both a non-empty entity_type and a non-empty entity_id."
  }
}

variable "tags" {
  description = "Additional tags for all resources. Mandatory tags are applied last and cannot be overridden."
  type        = map(string)
  default     = {}
}
