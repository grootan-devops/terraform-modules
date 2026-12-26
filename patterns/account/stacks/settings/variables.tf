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
