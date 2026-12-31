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

variable "account_emails" {
  description = "Mail address of each new account: network, security, dev and prod. AWS wants another one for each account."
  type        = map(string)
  nullable    = false

  validation {
    condition     = length(distinct(values(var.account_emails))) == length(var.account_emails)
    error_message = "account_emails needs another address for each account, such as aws-dev@example.com."
  }
}

variable "regions" {
  description = "Regions in which the company works. All others are closed."
  type        = list(string)
  nullable    = false
}

variable "people_ready" {
  description = "Second step: true makes groups and rights for people, after somebody turned on IAM Identity Center in the console."
  type        = bool
  nullable    = false
}

variable "backup_services" {
  description = "Services of AWS Backup by name, on top of the list of the module: true turns one on, null leaves one out that this Region lacks."
  type        = map(bool)
}
