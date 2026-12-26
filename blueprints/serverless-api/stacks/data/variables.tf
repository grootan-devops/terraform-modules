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
  description = "Refuse to delete the table and the users. false only where the data may go."
  type        = bool
  nullable    = false
}

variable "self_sign_up" {
  description = "Anybody may make an account. With false an administrator invites the users."
  type        = bool
  nullable    = false
}

variable "table" {
  description = "Limits and backups of the table. max_read_units and max_write_units stop a loop from becoming expensive; null has no limit. recovery_days: 1 to 35, how far back you can go."
  type = object({
    max_read_units  = optional(number)
    max_write_units = optional(number)
    recovery_days   = number
  })
  nullable = false
}
