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
  description = "Refuse to delete the files and tables. false only where the data may go."
  type        = bool
  nullable    = false
}

variable "tables" {
  description = "Tables of the layers silver and gold, by name: namespace, and schema as a list of { name, type }. A removed table is deleted with its data. The first job makes the tables of bronze."
  type = map(object({
    namespace = string
    schema    = list(object({ name = string, type = string }))
  }))
  nullable = false
}

variable "landing_days" {
  description = "Days until a file in landing/ is deleted. The tables keep the data."
  type        = number
  nullable    = false
}

variable "go_back_hours" {
  description = "Hours that a table can go back to an older state."
  type        = number
  nullable    = false
}
