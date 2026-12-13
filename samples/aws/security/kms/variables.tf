variable "application" {
  description = "Application name. Used in the key alias and the Application tag."
  type        = string
}

variable "environment" {
  description = "Deployment environment: dev, staging or prod."
  type        = string
  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "environment must be one of dev, staging or prod."
  }
}

variable "name" {
  description = "Name suffix. The key alias is alias/<application>-<environment>-<name>."
  type        = string
}

variable "description" {
  description = "Description of the KMS key, shown in the console. Say which service it encrypts."
  type        = string
  default     = "Customer managed key"
}

variable "deletion_window_in_days" {
  description = "Waiting period before a scheduled key deletion takes effect. AWS allows 7 to 30 days. Use 30 in prod."
  type        = number
  default     = 30
  validation {
    condition     = var.deletion_window_in_days >= 7 && var.deletion_window_in_days <= 30
    error_message = "deletion_window_in_days must be between 7 and 30. AWS rejects any other value."
  }
}

variable "administrator_arns" {
  description = "IAM principals that manage the key (policy, alias, enable or disable). Empty means the account root, which delegates to IAM. Data-plane actions (Encrypt, Decrypt) are never granted to administrators."
  type        = list(string)
  default     = []
}

variable "grants" {
  description = <<-EOT
    Data-plane access for other principals. Each grant becomes one key-policy statement.
    - aws_principals: IAM role or user ARNs (for example consumer or producer roles).
    - service_principals: AWS service principals (for example sns.amazonaws.com).
    - actions: kms actions, such as kms:Decrypt or kms:GenerateDataKey.
    - condition: optional IAM condition block, such as { StringEquals = {
      "kms:ViaService" = "sqs.<region>.amazonaws.com"
    } }.
    Each grant needs at least one principal. Resource is always "*", which in a key policy means this key.
  EOT
  type = list(object({
    sid                = string
    aws_principals     = optional(list(string), [])
    service_principals = optional(list(string), [])
    actions            = list(string)
    condition          = optional(map(map(string)), null)
  }))
  default = []
  validation {
    condition     = alltrue([for g in var.grants : length(g.aws_principals) + length(g.service_principals) > 0])
    error_message = "Each grant needs at least one entry in aws_principals or service_principals."
  }
}

variable "tags" {
  description = "Additional tags. Governance tags (Application, Environment, Name, ManagedBy) are applied last and cannot be overridden."
  type        = map(string)
  default     = {}
}
