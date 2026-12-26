variable "application" {
  description = "Name of the product, the first part of every name."
  type        = string
  nullable    = false
}

variable "environment" {
  description = "Label for the group of environments in this account: dev for the lower ones, prod for the higher ones."
  type        = string
  nullable    = false
}

variable "security_email" {
  description = "Mailbox of the people who look at security messages. AWS sends a link that somebody must click."
  type        = string
  nullable    = false
}

variable "watch" {
  description = "Services that watch this account: cloudtrail, config, detective, guardduty, inspector, macie and security-hub. detective shows what happened around a finding, macie looks each week for personal data in the buckets with the tag PersonalData = yes. Leave one out only when the organization runs it for this account, or to save money in an account without real data."
  type        = set(string)
  nullable    = false

  validation {
    condition     = length(setsubtract(var.watch, ["cloudtrail", "config", "detective", "guardduty", "inspector", "macie", "security-hub"])) == 0
    error_message = "watch takes cloudtrail, config, detective, guardduty, inspector, macie and security-hub. Got ${join(", ", var.watch)}."
  }
}

variable "checked_services" {
  description = "Services whose settings AWS Config checks, such as s3 and iam. See resources of security/config."
  type        = set(string)
  nullable    = false
}

variable "record_changes_every" {
  description = "change records every change. day is cheaper when much changes, and enough for an account without real data."
  type        = string
  nullable    = false
}

variable "history_days" {
  description = "Days that the files of CloudTrail and Config stay."
  type        = number
  nullable    = false
}

variable "main_region" {
  description = "The Region that also has what the whole account shares. Exactly one Region of each account."
  type        = bool
  nullable    = false
}

variable "alert_regions" {
  description = "Regions whose events reach the alerts of the trail too. Null is us-east-1, us-east-2 and us-west-2, where AWS records a sign-in as root."
  type        = set(string)
  default     = null
}
