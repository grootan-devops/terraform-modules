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

variable "subnet_ids_by_zone" {
  description = "Zone to subnet of the tier database, from the network stack."
  type        = map(string)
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

variable "admin_arns" {
  description = "IAM roles or users that may take the admin role of the search. It may do everything there, and gives rights to the apps."
  type        = set(string)
  nullable    = false

  validation {
    condition     = length(var.admin_arns) > 0
    error_message = "admin_arns needs at least one role, or nobody can give rights to the apps."
  }
}

variable "search" {
  description = "Size of the search: one server of node_type with disk_gib in each of its zones, 1 or 3. own_leader: three small servers more that lead the others. standby: one of three zones waits, so that nobody feels the loss of a zone; it needs own_leader."
  type = object({
    node_type  = string
    zones      = number
    disk_gib   = number
    own_leader = bool
    standby    = bool
  })
  nullable = false

  validation {
    condition     = contains([1, 3], var.search.zones) && var.search.zones <= length(var.subnet_ids_by_zone)
    error_message = "search.zones must be 1 or 3, because two zones stop when the wrong one is lost, and at most the ${length(var.subnet_ids_by_zone)} zones of the network. Got ${var.search.zones}."
  }
}

variable "log_retention_in_days" {
  description = "Days that logs are kept."
  type        = number
  nullable    = false
}

variable "protect_data" {
  description = "Keep a deleted key for 30 days in place of 7. Without the key the data is lost."
  type        = bool
  nullable    = false
}

variable "alarms" {
  description = "Create the CloudWatch alarms."
  type        = bool
  nullable    = false
}

variable "engine_version" {
  description = "Version of OpenSearch. A higher one is an upgrade, and there is no way back."
  type        = string
  default     = "3.9"
  nullable    = false
}
