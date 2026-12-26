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

variable "protect_data" {
  description = "Keep a deleted key for 30 days in place of 7. Without the key nobody can read the data any more."
  type        = bool
  nullable    = false
}
