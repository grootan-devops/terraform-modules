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

variable "alarm_topic_arn" {
  description = "SNS topic for alarms and alerts of this account and Region."
  type        = string
  nullable    = false
}

variable "alarms" {
  description = "Create the CloudWatch alarms."
  type        = bool
  nullable    = false
}

variable "log_retention_in_days" {
  description = "Days that logs are kept."
  type        = number
  nullable    = false
}

variable "protect" {
  description = "Refuse to delete what holds data, and keep a deleted key for 30 days in place of 7."
  type        = bool
  nullable    = false
}

variable "network" {
  description = "Range of the network of the back office, a /16 from the plan of the company, and its zones."
  type        = object({ cidr_block = string, zones = list(string) })
  nullable    = false
}

variable "pool_id" {
  description = "Pool of the network account that this range comes from."
  type        = string
  nullable    = false
}

variable "shop_vpc" {
  description = "Network of the shop in the same account: ID, range and route tables."
  type        = object({ id = string, cidr_blocks = list(string), route_table_ids = map(string) })
  nullable    = false
}

variable "shop_app_group_id" {
  description = "Security group of the shop, which calls the back office."
  type        = string
  nullable    = false
}

variable "shop_database_group_id" {
  description = "Security group of the database of the shop, where the back office reads orders."
  type        = string
  nullable    = false
}

variable "office_port" {
  description = "Port of the program."
  type        = number
  nullable    = false
}

variable "office_server_type" {
  description = "Size of the server, with an ARM processor, such as t4g.small."
  type        = string
  nullable    = false
}
