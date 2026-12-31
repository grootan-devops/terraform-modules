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
  description = "Refuse to delete the documents. false only where the data may go."
  type        = bool
  nullable    = false
}

variable "read_documents_every" {
  description = "How often new and changed documents are read: day or week."
  type        = string
  nullable    = false
}

variable "tracing" {
  description = "Traces in X-Ray. Paid."
  type        = bool
  nullable    = false
}

variable "log_retention_in_days" {
  description = "Days that logs stay."
  type        = number
  nullable    = false
}
