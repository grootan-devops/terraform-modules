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

variable "subnet_ids" {
  description = "Tier to its subnets: public, app and database."
  type        = map(list(string))
  nullable    = false
}

variable "security_group_ids" {
  description = "Kind of thing to its security group."
  type        = map(string)
  nullable    = false
}

variable "alarm_topic_arn" {
  description = "SNS topic for alarms and alerts of this account and Region."
  type        = string
  nullable    = false
}

variable "alarms" {
  description = "Create the CloudWatch alarms."
  type        = bool
  nullable    = false
}

variable "log_retention_in_days" {
  description = "Days that logs are kept."
  type        = number
  nullable    = false
}

variable "protect" {
  description = "Refuse to delete what holds data, and keep a deleted key for 30 days in place of 7."
  type        = bool
  nullable    = false
}

variable "engine_version" {
  description = "Version of Aurora PostgreSQL, the same in both Regions."
  type        = string
  nullable    = false
}

variable "global_database" {
  description = "none: one database. first: the main one of two Regions. second: the copy of it."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["none", "first", "second"], var.global_database)
    error_message = "global_database must be none, first or second. Got \"${var.global_database}\"."
  }
}

variable "first_database" {
  description = "Only with second: the database that it joins, its address for writing, and the policy to log in there."
  type        = object({ global_id = string, region = string, writer_host = string, connect_policy_json = string })
  default     = null

  validation {
    condition     = (var.global_database == "second") == (var.first_database != null)
    error_message = "first_database belongs to global_database = second, and is needed there."
  }
}

variable "password_secret_arn" {
  description = "Secret with the password of the main user. Null for the second database, which gets its users from the first."
  type        = string
  default     = null
}

variable "database" {
  description = "Size: number of instances, and limits in ACU."
  type        = object({ copies = number, min_capacity = number, max_capacity = number })
  nullable    = false
}

variable "backup_days" {
  description = "Days to go back to any second, 1 to 35."
  type        = number
  nullable    = false
}
