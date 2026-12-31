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
  description = "Address of the website, such as shop.example.com, inside the hosted zone. The API gets api. in front of it."
  type        = string
  nullable    = false
}

variable "vpc_id" {
  description = "Network that may connect to the database, from the network stack."
  type        = string
  nullable    = false
}

variable "endpoint_zones" {
  description = "Zones with a paid private door to the database. 1 is the cheapest: when that zone fails, nothing reaches the database."
  type        = number
  nullable    = false
}

variable "subnet_ids" {
  description = "Subnets for the private door to the database."
  type        = list(string)
  nullable    = false
}

variable "database_security_group_id" {
  description = "Security group of the private door to the database."
  type        = string
  nullable    = false
}

variable "alarm_topic_arn" {
  description = "SNS topic for alarms and alerts, from the network stack."
  type        = string
  nullable    = false
}

variable "backup" {
  description = "Backups of the database: at is the time in UTC, such as 12:00, and keep_days how long they stay. AWS starts within an hour of it."
  type        = object({ at = string, keep_days = number })
  nullable    = false
}

variable "self_sign_up" {
  description = "Anybody may make an account. With false an administrator invites the users."
  type        = bool
  nullable    = false
}

variable "alarms" {
  description = "Create the CloudWatch alarms."
  type        = bool
  nullable    = false
}

variable "protect_data" {
  description = "Refuse to delete the database, its backups and the users. false only where the data may go."
  type        = bool
  nullable    = false
}
