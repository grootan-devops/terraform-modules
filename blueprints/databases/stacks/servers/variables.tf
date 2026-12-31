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

variable "main_user_secret_arns" {
  description = "postgres and documents to the secret of the main user, from the secrets stack."
  type        = map(string)
  nullable    = false
}

variable "engine_versions" {
  description = "Versions of the engines. DocumentDB stays at 5.0.0, because there the login with an IAM role is sure to work."
  type = object({
    postgres  = optional(string, "18")
    documents = optional(string, "5.0.0")
    graph     = optional(string, "1.5.0.1")
    memory    = optional(string, "7.3")
  })
  default  = {}
  nullable = false
}

variable "postgres" {
  description = "Size of PostgreSQL. standby: a second server in another zone, which takes over. storage_gb: the disk, which grows by itself to twice the size. insights: standard or advanced (paid)."
  type = object({
    instance_class = string
    standby        = bool
    storage_gb     = number
    insights       = string
  })
  nullable = false
}

variable "documents" {
  description = "Size of DocumentDB. copies: 1, or 2 and more for one that takes over. min_capacity and max_capacity: about 2 GiB of memory each, for each copy. insights: which queries make the load, from min_capacity 2."
  type = object({
    copies       = number
    min_capacity = number
    max_capacity = number
    insights     = bool
  })
  nullable = false

  validation {
    condition     = var.documents.copies >= 1 && var.documents.copies <= 16 && floor(var.documents.copies) == var.documents.copies
    error_message = "documents.copies must be a whole number from 1 to 16. Got ${var.documents.copies}."
  }

  validation {
    condition     = !var.documents.insights || var.documents.min_capacity >= 2
    error_message = "documents.insights needs min_capacity 2 or more. Got ${var.documents.min_capacity}."
  }
}

variable "graph" {
  description = "Size of Neptune. copies: 1, or 2 and more for one that takes over. min_capacity and max_capacity: 2 GiB of memory each, for each copy."
  type = object({
    copies       = number
    min_capacity = number
    max_capacity = number
  })
  nullable = false

  validation {
    condition     = var.graph.copies >= 1 && var.graph.copies <= 16 && floor(var.graph.copies) == var.graph.copies
    error_message = "graph.copies must be a whole number from 1 to 16. Got ${var.graph.copies}."
  }
}

variable "memory" {
  description = "Size of MemoryDB: type of the nodes, shards (parts of the data) and replicas of each shard."
  type = object({
    node_type = string
    shards    = number
    replicas  = number
  })
  nullable = false
}

variable "backup_days" {
  description = "Days that you can go back, 1 to 35."
  type        = number
  nullable    = false
}

variable "log_retention_in_days" {
  description = "Days that logs are kept."
  type        = number
  nullable    = false
}

variable "protect_data" {
  description = "Refuse to delete the databases, and make a last snapshot. false only where the data may go."
  type        = bool
  nullable    = false
}

variable "alarms" {
  description = "Create the CloudWatch alarms."
  type        = bool
  nullable    = false
}
