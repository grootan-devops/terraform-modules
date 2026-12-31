variable "application" {
  description = "First part of every name <application>-<environment>-<name>. Letters, digits, _ and -. Not visible in AWS."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_-]+$", var.application))
    error_message = "application must be non-empty and have only letters, digits, _ and -. Got \"${var.application}\"."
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
  description = "Last part of the label in error messages. The settings themselves take no names and no tags."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_-]+$", var.name))
    error_message = "name must be non-empty and have only letters, digits, _ and -. Got \"${var.name}\"."
  }

  validation {
    condition     = length("${var.application}-${var.environment}-${var.name}") <= 200
    error_message = "<application>-<environment>-<name> must be at most 200 characters. Got ${length("${var.application}-${var.environment}-${var.name}")}."
  }
}

variable "services" {
  description = "Services that AWS Backup may back up, by the name of AWS, such as { S3 = false }. All are on by default, and what you give is changed. null leaves a service out, which a Region needs that does not have it, such as { DSQL = null }. Turning one on costs nothing: only a backup plan makes backups. A new name of AWS works too."
  type        = map(bool)
  default     = {}
  nullable    = false

  validation {
    condition     = length([for key in keys(var.services) : key if !can(regex("^[A-Za-z][A-Za-z0-9 ]{1,49}$", key))]) == 0
    error_message = "services must be names such as RDS or Storage Gateway, with true, false, or null to leave it out. Invalid keys: ${join(", ", [for key in keys(var.services) : key if !can(regex("^[A-Za-z][A-Za-z0-9 ]{1,49}$", key))])}."
  }
}

variable "full_management" {
  description = "Services whose backups AWS Backup manages completely, with your key, cold storage and copies to other accounts, by the name of AWS. DynamoDB and EFS are on by default. A change counts for new backups. null leaves a name out."
  type        = map(bool)
  default     = {}
  nullable    = false

  validation {
    condition     = length([for key in keys(var.full_management) : key if !can(regex("^[A-Za-z][A-Za-z0-9 ]{1,49}$", key))]) == 0
    error_message = "full_management must be names such as DynamoDB or EFS, with true, false, or null to leave it out. Invalid keys: ${join(", ", [for key in keys(var.full_management) : key if !can(regex("^[A-Za-z][A-Za-z0-9 ]{1,49}$", key))])}."
  }
}

variable "organization" {
  description = "Settings of the whole organization. Only its management account can set them: leave this out in every other account, and set it in one Region only. cross_account_backup allows copies to other accounts and backup policies, delegated_administrator lets a member account manage backups, and multi_party_approval asks several people before an air-gapped vault is opened."
  type = object({
    cross_account_backup    = optional(bool, false)
    delegated_administrator = optional(bool, false)
    multi_party_approval    = optional(bool, false)
  })
  default = null
}
