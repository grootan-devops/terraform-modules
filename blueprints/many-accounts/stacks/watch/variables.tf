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

variable "company_account_id" {
  description = "Account of the organization, which has the trail."
  type        = string
  nullable    = false
}

variable "organization" {
  description = "The organization whose accounts send logs and backups here."
  type        = object({ id = string })
  nullable    = false
}

variable "second_region" {
  description = "The other Region of the company."
  type        = string
  nullable    = false
}

variable "history_days" {
  description = "Days that the history of all accounts stays."
  type        = number
  nullable    = false
}

variable "lake_ready" {
  description = "Second step: true collects security logs of all accounts in one place, after the company account named this account as the administrator of Security Lake."
  type        = bool
  nullable    = false
}

variable "lake_sources" {
  description = "Logs that Security Lake collects, such as CLOUD_TRAIL_MGMT, ROUTE53 and VPC_FLOW. Each one costs by size."
  type        = list(string)
  nullable    = false
}
