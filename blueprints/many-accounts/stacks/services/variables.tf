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
  description = "The organization, whose accounts may use the shared services."
  type        = object({ id = string, arn = string })
  nullable    = false
}

variable "second_region" {
  description = "The other Region of the company."
  type        = string
  nullable    = false
}

variable "network" {
  description = "Range of the network for shared services, a /16, its zones, and in how many of them the shared private endpoints are, which are paid for each zone."
  type        = object({ cidr_block = string, zones = list(string), endpoint_zones = number })
  nullable    = false
}

variable "address_plan" {
  description = "Range of the company, and of each Region and account."
  type        = map(string)
  nullable    = false
}

variable "pool_ids" {
  description = "Name of each address pool to its ID."
  type        = map(string)
  nullable    = false
}

variable "hub_ids" {
  description = "The hub of each Region."
  type        = object({ home = string })
  nullable    = false
}

variable "members_ready" {
  description = "Second step: true sends traffic to the hub, after the hub let this network in."
  type        = bool
  nullable    = false
}

variable "parent_zone" {
  description = "Public zone of the company in this account, as { id, name }. The private names are below internal.<name>."
  type        = object({ name = string })
  nullable    = false
}

variable "shared_endpoints" {
  description = "AWS services with a private address for all accounts, such as ecr.dkr. Each one costs money by the hour in each zone, but only once for the company."
  type        = list(string)
  nullable    = false
}

variable "images" {
  description = "Repositories for images, such as shop/web. dev and prod may read them, in both Regions."
  type        = list(string)
  nullable    = false
}

variable "alarm_topic_arn" {
  description = "SNS topic for alarms of this account."
  type        = string
  nullable    = false
}

variable "log_retention_in_days" {
  description = "Days that logs are kept."
  type        = number
  nullable    = false
}
