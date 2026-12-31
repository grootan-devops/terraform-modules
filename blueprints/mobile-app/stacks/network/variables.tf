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

variable "cidr_block" {
  description = "Range of the network, a /16 that no other network of yours has."
  type        = string
  nullable    = false
}

variable "zones" {
  description = "Zones of the network, two or three. The private door to the database is paid for each zone that endpoint_zones of the layer data names."
  type        = list(string)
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

variable "log_retention_in_days" {
  description = "Days that logs stay."
  type        = number
  nullable    = false
}

variable "protect" {
  description = "Keep a deleted key for 30 days in place of 7. Without the key nobody can read the logs any more."
  type        = bool
  nullable    = false
}
