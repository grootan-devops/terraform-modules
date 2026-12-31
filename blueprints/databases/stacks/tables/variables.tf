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

variable "uses" {
  description = "What the projects need, see the network stack."
  type        = set(string)
  nullable    = false
}

variable "items_keys" {
  description = "Names of the partition key and the sort key of the table items, both text. They can never change."
  type        = object({ partition = string, sort = string })
  nullable    = false
}

variable "wide_tables" {
  description = "Tables in Keyspaces by name: columns (name to type), partition_key, clustering_key (sorts the rows, ASC or DESC), and ttl_seconds, after which a row goes away. A table that you take out is deleted."
  type = map(object({
    columns        = map(string)
    partition_key  = list(string)
    clustering_key = optional(list(object({ name = string, order = optional(string, "ASC") })), [])
    ttl_seconds    = optional(number)
  }))
  nullable = false
}

variable "subnet_ids" {
  description = "Subnets of the tier database, from the network stack."
  type        = list(string)
  nullable    = false
}

variable "security_group_ids" {
  description = "Word in uses to its security group, from the network stack."
  type        = map(string)
  nullable    = false
}

variable "alarm_topic_arn" {
  description = "SNS topic for alarms and alerts, from the network stack."
  type        = string
  nullable    = false
}

variable "items_cache" {
  description = "Size of DAX, the cache in front of the table items. AWS wants 3 nodes when the cache must survive a failed node or zone."
  type        = object({ node_type = string, nodes = number })
  nullable    = false
}

variable "backup_days" {
  description = "Days that you can go back with items, 1 to 35. For wide-tables it is always 35."
  type        = number
  nullable    = false
}

variable "protect_data" {
  description = "Refuse to delete the table items. false only where the data may go."
  type        = bool
  nullable    = false
}

variable "alarms" {
  description = "Create the CloudWatch alarms."
  type        = bool
  nullable    = false
}
