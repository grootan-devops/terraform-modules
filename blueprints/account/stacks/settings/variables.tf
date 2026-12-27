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

variable "account_alias" {
  description = "Name of the account on the login page. No other AWS account in the world may have it."
  type        = string
  nullable    = false
}

variable "data_lake" {
  description = "Also set up the Glue catalog, for projects with tables in S3, Athena, Glue or Redshift."
  type        = bool
  nullable    = false
}

variable "main_region" {
  description = "The Region that also has what the whole account shares. Exactly one Region of each account."
  type        = bool
  nullable    = false
}

variable "uses" {
  description = "What the projects in this account use, and what must be set once for it: inventory finds every resource, zone-shifts tells when AWS moves traffic out of a zone, containers fixes how AWS updates Fargate and what happens when logs cannot be sent, mail keeps the list of dead addresses, text-messages limits what SMS may cost, traces brings traces to CloudWatch, and ai logs each call of a model."
  type        = set(string)
  nullable    = false

  validation {
    condition     = length(setsubtract(var.uses, ["ai", "containers", "inventory", "mail", "text-messages", "traces", "zone-shifts"])) == 0
    error_message = "uses takes ai, containers, inventory, mail, text-messages, traces and zone-shifts. Got ${join(", ", var.uses)}."
  }
}

variable "sms_monthly_limit" {
  description = "Most US dollars a month for all SMS of this account and Region, with text-messages in uses. AWS refuses more than the quota of the account, which starts at 1."
  type        = number
  nullable    = false
}

variable "lake_admin_arns" {
  description = "Roles that may grant everything in the lake, always with the role that runs Terraform. Then Lake Formation decides who sees which table, and every job needs a grant. Empty leaves it to IAM."
  type        = set(string)
  nullable    = false
}

variable "lake_key_arns" {
  description = "Label to the key of each lake, such as key_arn of the layer data. Lake Formation needs them to read the tables."
  type        = map(string)
  nullable    = false
}

variable "backup_services" {
  description = "Services of AWS Backup by name, on top of the list of the module: true turns one on, null leaves one out that this Region lacks."
  type        = map(bool)
}
