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

variable "domain_name" {
  description = "Domain of the inbox, such as inbox.example.com. All its mail comes here, so take one without mailboxes of people."
  type        = string
  nullable    = false

  validation {
    condition     = endswith(".${var.domain_name}", ".${var.hosted_zone.name}")
    error_message = "domain_name must be in the zone ${var.hosted_zone.name}. Got \"${var.domain_name}\"."
  }
}

variable "hosted_zone" {
  description = "Zone in Route 53 that has domain_name: its ID and its name."
  type        = object({ id = string, name = string })
  nullable    = false
}

variable "mailboxes" {
  description = "Names before the @ that take documents."
  type        = list(string)
  nullable    = false

  validation {
    condition     = length(var.mailboxes) > 0 && alltrue([for mailbox in var.mailboxes : can(regex("^[a-z0-9._-]+$", mailbox))])
    error_message = "mailboxes needs at least one name, only the part before the @. Got ${join(", ", var.mailboxes)}."
  }
}

variable "receive_mail" {
  description = "Make the MX record. Set true last: from then on mail arrives."
  type        = bool
  nullable    = false
}

variable "mails_bucket_arn" {
  description = "Bucket for whole mails, from the data stack."
  type        = string
  nullable    = false
}

variable "logs_bucket_arn" {
  description = "Bucket for logs that stay long, from the data stack."
  type        = string
  nullable    = false
}

variable "data_key_arn" {
  description = "KMS key of the files and queues, from the data stack."
  type        = string
  nullable    = false
}

variable "alarm_topic_arn" {
  description = "SNS topic for alarms and alerts, from the network stack."
  type        = string
  nullable    = false
}

variable "alarms" {
  description = "Create the CloudWatch alarms."
  type        = bool
  nullable    = false
}

variable "log_retention_in_days" {
  description = "Days that logs stay in CloudWatch."
  type        = number
  nullable    = false
}

variable "protect" {
  description = "Keep a deleted key for 30 days in place of 7. Without the key nobody can read the logs any more."
  type        = bool
  nullable    = false
}
