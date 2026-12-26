variable "application" {
  description = "Name of the product, the first part of every name."
  type        = string
  nullable    = false
}

variable "environment" {
  description = "sandbox, dev, test, qa, uat, staging, preprod or prod. Only a label: the other inputs decide what you get."
  type        = string
  nullable    = false
}

variable "database_subnet_ids" {
  description = "Subnets of the tier database, from the network stack."
  type        = list(string)
  nullable    = false
}

variable "database_security_group_id" {
  description = "Security group of the database, from the network stack."
  type        = string
  nullable    = false
}

variable "alarm_topic_arn" {
  description = "SNS topic for alarms and alerts, from the network stack."
  type        = string
  nullable    = false
}

variable "database_password_secret_arn" {
  description = "Secret with the password of the main user, from the secrets stack."
  type        = string
  nullable    = false
}

variable "database_engine_version" {
  description = "Version of PostgreSQL, major and minor, such as 17.7."
  type        = string
  default     = "17.7"
  nullable    = false
}

variable "database" {
  description = "Size of the database. copies: 1, or 2 and more for a standby in another zone. min_capacity and max_capacity in ACU, about 2 GiB of memory each; 0 pauses it when nobody connects. insights: standard or advanced (paid)."
  type = object({
    copies                = number
    min_capacity          = number
    max_capacity          = number
    backup_retention_days = number
    insights              = string
  })
  nullable = false

  validation {
    condition     = var.database.copies >= 1 && var.database.copies <= 15 && floor(var.database.copies) == var.database.copies
    error_message = "database.copies must be a whole number from 1 to 15. Got ${var.database.copies}."
  }
}

variable "protect_data" {
  description = "Refuse to delete the database and the files, and make a last snapshot. false only where the data may go."
  type        = bool
  nullable    = false
}

variable "old_file_versions_days" {
  description = "Days that changed and deleted files can come back."
  type        = number
  nullable    = false
}

variable "alarms" {
  description = "Create the CloudWatch alarms."
  type        = bool
  nullable    = false
}
