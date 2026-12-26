variable "application" {
  description = "Name of the product, the first part of every name."
  type        = string
  nullable    = false
}

variable "environment" {
  description = "Label of this place, such as prod."
  type        = string
  nullable    = false
}

variable "alarm_topic_arn" {
  description = "SNS topic for alarms and alerts of this account and Region."
  type        = string
  nullable    = false
}

variable "copy_region" {
  description = "Region for a second copy of all data. Null for none."
  type        = string
  default     = null
}

variable "alarms" {
  description = "Create the CloudWatch alarms."
  type        = bool
  nullable    = false
}

variable "protect" {
  description = "Refuse to delete what holds data, and keep a deleted key for 30 days in place of 7."
  type        = bool
  nullable    = false
}

variable "backup_days" {
  description = "Days of backups, here and in the security account."
  type        = number
  nullable    = false
}

variable "copy_vault_arns" {
  description = "Label to a vault in the security account that gets a copy of each backup. Empty for none."
  type        = map(string)
  nullable    = false
}
