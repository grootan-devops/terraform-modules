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

variable "vpc_id" {
  description = "ID of the network."
  type        = string
  nullable    = false
}

variable "subnet_ids" {
  description = "Tier to its subnets: public, app and database."
  type        = map(list(string))
  nullable    = false
}

variable "security_group_ids" {
  description = "Who opens a door for whom: the security groups of the layer network."
  type        = map(string)
  nullable    = false
}

variable "alarm_topic_arn" {
  description = "SNS topic for alarms and alerts."
  type        = string
  nullable    = false
}

variable "data_key_arn" {
  description = "Key of the queue, the buckets and the tables."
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

variable "tables" {
  description = "DynamoDB tables of the layer data."
  type        = map(object({ arn = string, reader_policy_json = string }))
  nullable    = false
}

variable "files_bucket" {
  description = "Bucket for the first load of the products, and for records that the search refuses."
  type        = object({ arn = string })
  nullable    = false
}

variable "endpoint_zones" {
  description = "Zones with a paid private endpoint of the search. 1 is the cheapest: when that zone fails, the apps reach no search."
  type        = number
  nullable    = false
}

variable "search" {
  description = "Size of the search: always_ready keeps units running all day for quick answers, max_units is the limit, 2 or more. follow_changes brings each change of a product into the search within seconds, and is paid by the hour."
  type        = object({ always_ready = bool, max_units = number, follow_changes = bool })
  nullable    = false
}

variable "embedding_model" {
  description = "Bedrock model that turns the text of a product into 1024 numbers, to find similar ones."
  type        = string
  nullable    = false
}
