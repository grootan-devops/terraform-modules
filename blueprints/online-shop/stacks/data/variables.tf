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
  description = "Address of the shop, such as shop.example.com. The other addresses are below it."
  type        = string
  nullable    = false
}

variable "hosted_zone" {
  description = "Public zone in Route 53 that has the domain, as { id, name }."
  type        = object({ id = string, name = string })
  nullable    = false
}

variable "subnet_ids" {
  description = "Tier to its subnets: public, app and database."
  type        = map(list(string))
  nullable    = false
}

variable "app_subnet_ids_by_zone" {
  description = "Zone to its subnet for apps."
  type        = map(string)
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

variable "timezone" {
  description = "Time zone of all schedules, such as Europe/Berlin."
  type        = string
  nullable    = false
}

variable "mail_ready" {
  description = "Second step: true sends the mail of the login from your own domain, after AWS verified it and gave you access to real addresses."
  type        = bool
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

variable "database_password_secret_arn" {
  description = "Secret with the password of the main user of the database."
  type        = string
  nullable    = false
}

variable "database_engine_version" {
  description = "Version of Aurora PostgreSQL, such as 17.7."
  type        = string
  nullable    = false
}

variable "database" {
  description = "Size of the database: number of instances, limits in ACU (0 pauses it without connections), Database Insights, and proxy for many short connections. The proxy costs money by the hour and keeps the database awake."
  type = object({
    copies       = number
    min_capacity = number
    max_capacity = number
    insights     = string
    proxy        = bool
  })
  nullable = false
}

variable "cache" {
  description = "Most that the cache may grow to, in GB and in units of work a second."
  type        = object({ max_storage_gb = number, max_ecpu = number })
  nullable    = false
}

variable "table_limits" {
  description = "Most requests a second for each table. They stop a loop in the code from becoming expensive."
  type        = object({ read = number, write = number })
  nullable    = false
}

variable "tables" {
  description = "Tables of the lake by key: namespace silver or gold, and the columns."
  type = map(object({
    namespace = string
    schema    = list(object({ name = string, type = string }))
  }))
  nullable = false
}

variable "go_back_hours" {
  description = "Hours that old versions of the lake tables can still be read."
  type        = number
  nullable    = false
}

variable "landing_days" {
  description = "Days that raw records stay in the bucket."
  type        = number
  nullable    = false
}

variable "old_file_versions_days" {
  description = "Days that a changed or deleted file can come back."
  type        = number
  nullable    = false
}

variable "backup_days" {
  description = "Days of backups, 1 to 35. The event bus keeps its events as long."
  type        = number
  nullable    = false
}

variable "test_restores" {
  description = "Restore a table from its backup each month, as a test."
  type        = bool
  nullable    = false
}

variable "function_timeout" {
  description = "Longest run of a function in seconds."
  type        = number
  nullable    = false
}

variable "self_sign_up" {
  description = "true lets anybody make an account, as a shop needs it."
  type        = bool
  nullable    = false
}

variable "suppliers" {
  description = "Names of the suppliers that send price lists, such as north-textiles. Each one gets a login of its own."
  type        = list(string)
  nullable    = false
}
