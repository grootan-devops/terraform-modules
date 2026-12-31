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

variable "subnet_ids_by_zone" {
  description = "Zone to subnet for the file system, from the network stack."
  type        = map(string)
  nullable    = false
}

variable "files_security_group_id" {
  description = "Security group of the file system, from the network stack."
  type        = string
  nullable    = false
}

variable "alarm_topic_arn" {
  description = "SNS topic for alarms and alerts, from the network stack."
  type        = string
  nullable    = false
}

variable "scratch_zone_id" {
  description = "ID of the zone for the scratch files, such as euw1-az1. It needs S3 Express, and should be a zone of the functions."
  type        = string
  nullable    = false
}

variable "longest_run_seconds" {
  description = "Longest run of one function, at most 900. A queue waits six times as long before it gives the message to another copy."
  type        = number
  nullable    = false

  validation {
    condition     = var.longest_run_seconds >= 60 && var.longest_run_seconds <= 900
    error_message = "longest_run_seconds must be 60 to 900. Got ${var.longest_run_seconds}."
  }
}

variable "mail_days" {
  description = "Days until a whole mail is deleted."
  type        = number
  nullable    = false
}

variable "old_file_versions_days" {
  description = "Days that changed and deleted files can come back."
  type        = number
  nullable    = false
}

variable "log_archive_days" {
  description = "Days that the records of the inbox stay in the logs bucket."
  type        = number
  nullable    = false
}

variable "file_cache_days" {
  description = "Days until a file that nobody reads leaves the fast storage of the file system. It stays in the bucket."
  type        = number
  nullable    = false
}

variable "alarms" {
  description = "Create the CloudWatch alarms."
  type        = bool
  nullable    = false
}

variable "protect_data" {
  description = "Refuse to delete the files. false only where the data may go."
  type        = bool
  nullable    = false
}
