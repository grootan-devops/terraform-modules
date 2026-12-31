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

variable "alarm_email" {
  description = "Mailbox for alarms. AWS sends a link that somebody must click. Null sends no mail."
  type        = string
  default     = null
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

variable "longest_job_seconds" {
  description = "Longest run of one job, at most 900. The queue waits six times as long before it gives the job to another worker."
  type        = number
  nullable    = false
}

variable "incoming_files_days" {
  description = "Days until a file that came in is deleted."
  type        = number
  nullable    = false
}

variable "old_file_versions_days" {
  description = "Days that changed and deleted results can come back."
  type        = number
  nullable    = false
}
