variable "application" {
  description = "Application name. First part of the policy name <application>-<environment>-<name> and the Application tag. Letters, digits, hyphens and underscores."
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
  description = "Policy name part. The policy is named <application>-<environment>-<name>. Letters, digits, hyphens and underscores. Validated, not truncated: the rendered name is at most 128 characters."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_-]+$", var.name))
    error_message = "name is \"${var.name}\". Allowed: one or more letters, digits, hyphens or underscores."
  }

  validation {
    condition     = length("${var.application}-${var.environment}-${var.name}") <= 128
    error_message = "The rendered policy name has ${length("${var.application}-${var.environment}-${var.name}")} characters. Allowed: at most 128. Shorten application or name."
  }
}

variable "description" {
  description = "Policy description. Null for none. At most 512 characters."
  type        = string
  default     = null

  validation {
    condition     = var.description == null ? true : length(var.description) <= 512
    error_message = "description must be at most 512 characters."
  }
}

variable "tags" {
  description = "Caller tags merged under the four governance tags (Application, Environment, Name, ManagedBy), which always win. At most 46 distinct keys counting the governance tags. Keys must not start with aws:."
  type        = map(string)
  default     = {}

  validation {
    condition     = length(setunion(keys(var.tags), ["Application", "Environment", "Name", "ManagedBy"])) <= 46
    error_message = "tags has ${length(setunion(keys(var.tags), ["Application", "Environment", "Name", "ManagedBy"]))} distinct keys with the 4 governance tags. Allowed: at most 46."
  }

  validation {
    condition     = alltrue([for k in keys(var.tags) : !startswith(lower(k), "aws:")])
    error_message = "tags keys must not start with aws: (reserved by AWS)."
  }
}

variable "targets" {
  description = "Attachment targets, keyed by a stable name. Each value is a root ID (r-...), an OU ID (ou-...) or a 12-digit account ID. The module attaches only to these; it never attaches to the root by default. Empty means the SCP is created but not attached."
  type        = map(string)
  default     = {}

  validation {
    condition     = alltrue([for k in keys(var.targets) : can(regex("^[A-Za-z0-9_-]+$", k))])
    error_message = "targets keys must be letters, digits, hyphens or underscores."
  }

  validation {
    condition     = alltrue([for v in values(var.targets) : can(regex("^(r-[0-9a-z]{4,32}|ou-[0-9a-z]{4,32}-[a-z0-9]{8,32}|[0-9]{12})$", v))])
    error_message = "Each target must be a root ID (r-xxxx), an OU ID (ou-xxxx-xxxxxxxx) or a 12-digit account ID."
  }
}

variable "statements" {
  description = <<-EOT
    RCP statements, keyed by Sid (letters and digits only). Principal is always "*", as AWS requires
    for resource control policies; the module renders it. Every statement sets actions and resources
    (non-empty) and conditions. An Allow statement must carry a principal-scoping condition key
    (aws:PrincipalOrgID, aws:PrincipalOrgPaths, aws:PrincipalAccount, aws:PrincipalArn,
    aws:PrincipalServiceName, aws:PrincipalServiceNamesList or aws:PrincipalIsAWSService), so an
    Allow never covers every principal. An Allow with Action "*" and Resource "*" is refused.
    effect is Deny by default. At least one statement is required.
  EOT
  type = map(object({
    effect     = optional(string, "Deny")
    actions    = list(string)
    resources  = list(string)
    conditions = optional(map(map(any)), {})
  }))

  validation {
    condition     = length(var.statements) > 0
    error_message = "At least one statement is required."
  }

  validation {
    condition     = alltrue([for sid in keys(var.statements) : can(regex("^[0-9A-Za-z]{1,128}$", sid))])
    error_message = "Statement keys become the Sid and must be 1 to 128 letters or digits."
  }

  validation {
    condition     = alltrue([for s in values(var.statements) : contains(["Allow", "Deny"], s.effect)])
    error_message = "effect must be Allow or Deny."
  }

  validation {
    condition     = alltrue([for s in values(var.statements) : length(s.actions) > 0 && length(s.resources) > 0])
    error_message = "Each statement needs at least one action and one resource."
  }

  validation {
    condition = alltrue([
      for s in values(var.statements) :
      s.effect == "Deny" || anytrue([
        for op, kv in s.conditions : anytrue([
          for key in keys(kv) : contains([
            "aws:PrincipalOrgID", "aws:PrincipalOrgPaths", "aws:PrincipalAccount", "aws:PrincipalArn",
            "aws:PrincipalServiceName", "aws:PrincipalServiceNamesList", "aws:PrincipalIsAWSService",
          ], key)
        ])
      ])
    ])
    error_message = "Each Allow statement must have a condition on a principal-scoping key (aws:PrincipalOrgID, aws:PrincipalOrgPaths, aws:PrincipalAccount, aws:PrincipalArn, aws:PrincipalServiceName, aws:PrincipalServiceNamesList or aws:PrincipalIsAWSService). Without one, Principal \"*\" covers every principal."
  }

  validation {
    condition     = alltrue([for s in values(var.statements) : !(s.effect == "Allow" && contains(s.actions, "*") && contains(s.resources, "*"))])
    error_message = "An Allow statement with Action \"*\" and Resource \"*\" is refused. Name the actions or resources it needs."
  }
}
