variable "application" {
  description = "Application name. First part of the parameter path /<application>/<environment>/<key> and of the document name. Letters, digits, hyphens and underscores."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_-]+$", var.application))
    error_message = "application is \"${var.application}\". Allowed: one or more letters, digits, hyphens or underscores."
  }
}

variable "environment" {
  description = "Environment label: dev, staging or prod. Part of the parameter path and the document name."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "environment is \"${var.environment}\". Allowed values: dev, staging, prod."
  }
}

variable "kms_key_arn" {
  description = "ARN or key ID of the customer managed KMS key that encrypts every SecureString parameter (key_id). Required even when only String parameters or documents are created, so each stack reviews one key policy. Create the key with security/kms and pass its arn. Aliases are not accepted."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-)?[0-9a-f-]+$", var.kms_key_arn)) || can(regex("^[0-9a-f-]{36}$|^mrk-[0-9a-f]{32}$", var.kms_key_arn))
    error_message = "kms_key_arn must be a KMS key ARN or key ID. Aliases and AWS managed keys are not accepted."
  }
}

variable "parameters" {
  description = "Plain parameters (type String or StringList), keyed by the path suffix. The value is stored in state and is visible in plans: put secrets in secure_parameters. Each value: type, value, description, tier (Standard, Advanced or Intelligent-Tiering), optional allowed_pattern and data_type (text or aws:ec2:image). A value is at most 4096 characters, or 8192 on the Advanced tier."
  type = map(object({
    type            = string
    value           = string
    description     = optional(string)
    tier            = optional(string, "Standard")
    allowed_pattern = optional(string)
    data_type       = optional(string, "text")
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key, p in var.parameters : contains(["String", "StringList"], p.type)])
    error_message = "parameters type must be String or StringList. Use secure_parameters for SecureString."
  }

  validation {
    condition     = alltrue([for key, p in var.parameters : contains(["Standard", "Advanced", "Intelligent-Tiering"], p.tier)])
    error_message = "parameters tier must be Standard, Advanced or Intelligent-Tiering."
  }

  validation {
    condition     = alltrue([for key, p in var.parameters : length(p.value) <= (p.tier == "Advanced" ? 8192 : 4096)])
    error_message = "A parameters value is longer than its tier allows. Allowed: 4096 characters on Standard, 8192 on Advanced."
  }

  validation {
    condition     = alltrue([for key, p in var.parameters : contains(["text", "aws:ec2:image"], p.data_type)])
    error_message = "parameters data_type must be text or aws:ec2:image."
  }

  validation {
    condition     = alltrue([for key in keys(var.parameters) : can(regex("^[A-Za-z0-9_.-]+(/[A-Za-z0-9_.-]+)*$", key))])
    error_message = "parameters keys are path suffixes: letters, digits, dots, hyphens and underscores, separated by slashes."
  }
}

variable "secure_parameters" {
  description = "SecureString parameters, keyed by the path suffix. Each value: description, tier, and value_wo_version (a whole number; raise it to rotate). The value comes from secure_values and is write-only: it never reaches state or the plan."
  type = map(object({
    description      = optional(string)
    tier             = optional(string, "Standard")
    value_wo_version = optional(number, 1)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key, p in var.secure_parameters : contains(["Standard", "Advanced", "Intelligent-Tiering"], p.tier)])
    error_message = "secure_parameters tier must be Standard, Advanced or Intelligent-Tiering."
  }

  validation {
    condition     = alltrue([for key in keys(var.secure_parameters) : can(regex("^[A-Za-z0-9_.-]+(/[A-Za-z0-9_.-]+)*$", key))])
    error_message = "secure_parameters keys are path suffixes: letters, digits, dots, hyphens and underscores, separated by slashes."
  }
}

variable "secure_values" {
  description = "Values for secure_parameters, keyed like secure_parameters. Ephemeral: not written to plan or state. Pass it from a secret source at apply time, not from a plain file. Needs Terraform 1.10 or later."
  type        = map(string)
  default     = {}
  ephemeral   = true
  sensitive   = true
  nullable    = false
}

variable "documents" {
  description = "SSM documents keyed by name part. Each value: document_type (Command, Automation or Session), document_format (JSON or YAML), content (the document body, which must parse in its format), optional description and target_type. The name is <application>-<environment>-<key>."
  type = map(object({
    document_type   = string
    document_format = string
    content         = string
    description     = optional(string)
    target_type     = optional(string)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key, d in var.documents : contains(["Command", "Automation", "Session"], d.document_type)])
    error_message = "documents document_type must be Command, Automation or Session."
  }

  validation {
    condition     = alltrue([for key, d in var.documents : contains(["JSON", "YAML"], d.document_format)])
    error_message = "documents document_format must be JSON or YAML."
  }

  validation {
    condition = alltrue([for key, d in var.documents :
      d.document_format == "JSON" ? can(jsondecode(d.content)) : can(yamldecode(d.content))
    ])
    error_message = "A document content does not parse in its document_format. Check the JSON or YAML syntax of each documents entry."
  }

  validation {
    condition     = alltrue([for key in keys(var.documents) : can(regex("^[A-Za-z0-9][A-Za-z0-9_.-]{0,39}$", key))])
    error_message = "documents keys must start with a letter or digit, then letters, digits, dots, hyphens or underscores, at most 40 characters."
  }
}

variable "tags" {
  description = "Caller tags merged under the governance tags on every parameter and document. At most 46. Provider default_tags count against the same 50-tag AWS limit."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(var.tags) <= 46
    error_message = "tags has ${length(var.tags)} entries. Allowed: at most 46."
  }

  validation {
    condition     = alltrue([for key in keys(var.tags) : !startswith(lower(key), "aws:")])
    error_message = "tags keys use the reserved aws: prefix. Allowed: keys that do not start with aws: in any casing."
  }
}
