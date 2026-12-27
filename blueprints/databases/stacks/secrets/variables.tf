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

variable "uses" {
  description = "What the projects need, see the network stack."
  type        = set(string)
  nullable    = false
}

variable "alarm_topic_arn" {
  description = "SNS topic for alarms and alerts, from the network stack."
  type        = string
  nullable    = false
}

variable "recovery_window_in_days" {
  description = "Days in which a deleted secret can come back, 7 to 30."
  type        = number
  nullable    = false
}
