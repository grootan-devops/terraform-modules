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

variable "account_ids" {
  description = "Name of each account to its ID: dev and prod."
  type        = map(string)
  nullable    = false
}

variable "organization" {
  description = "The organization, whose accounts may use the hub and the addresses."
  type        = object({ arn = string })
  nullable    = false
}

variable "second_region" {
  description = "The other Region of the company."
  type        = string
  nullable    = false
}

variable "address_plan" {
  description = "Range of the company, of each Region, and of each account in it. None may overlap another one of the same level."
  type        = map(string)
  nullable    = false

  validation {
    condition     = length(setsubtract(["company", "home", "second", "home_shared", "home_dev", "home_prod", "second_prod"], keys(var.address_plan))) == 0 && alltrue([for range in values(var.address_plan) : can(cidrhost(range, 0))])
    error_message = "address_plan needs a range such as 10.4.0.0/14 for company, home, second, home_shared, home_dev, home_prod and second_prod."
  }
}

variable "members_ready" {
  description = "Second step: true lets the networks of the other accounts in, after they asked for it."
  type        = bool
  nullable    = false
}

variable "alarm_email" {
  description = "Address that gets the alarms. The person must click the link in the first mail. Null sends none."
  type        = string
  default     = null
}

variable "log_retention_in_days" {
  description = "Days that logs are kept."
  type        = number
  nullable    = false
}
