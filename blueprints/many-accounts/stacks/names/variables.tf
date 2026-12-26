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

variable "parent_zone" {
  description = "Public zone of the company in this account."
  type        = object({ id = string, name = string })
  nullable    = false
}

variable "account_zones" {
  description = "Account to the public zone that it owns, with its name servers."
  type        = map(object({ name = string, name_servers = list(string) }))
  nullable    = false
}

variable "internal_zone" {
  description = "Private zone that every network of the company finds."
  type        = object({ id = string, name = string })
  nullable    = false
}

variable "office_address" {
  description = "Private address of the back office."
  type        = string
  nullable    = false
}
