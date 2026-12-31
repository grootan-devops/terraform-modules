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

variable "alarm_key_arn" {
  description = "Key of the alarm topic. Who sends a message there needs it."
  type        = string
  nullable    = false
}

variable "secret_arns" {
  description = "Label to the secret of the layer access."
  type        = map(string)
  nullable    = false
}

variable "data_key_arn" {
  description = "Key of the queue, the buckets and the tables."
  type        = string
  nullable    = false
}

variable "backup" {
  description = "Plan that keeps a backup of each day."
  type        = object({ plan_id = string, role_arn = string })
  nullable    = false
}

variable "timezone" {
  description = "Time zone of all schedules, such as Europe/Berlin."
  type        = string
  nullable    = false
}

variable "code_released" {
  description = "Second step: true lets events, schedules and queues start the code, after your pipeline released it."
  type        = bool
  nullable    = false
}

variable "pipeline_role_arns" {
  description = "Label to the role of a pipeline that may release the code of the functions, and nothing else. Empty for none."
  type        = map(string)
  nullable    = false
}

variable "functions" {
  description = "Runtime and size of the functions, and how many copies may run for one queue."
  type        = object({ runtime = string, memory_size = number, max_copies = number })
  nullable    = false
}

variable "tracing" {
  description = "Send traces to X-Ray, for a price."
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

variable "files_bucket" {
  description = "Bucket with landing/, code/ and quarantine/."
  type        = object({ name = string, arn = string })
  nullable    = false
}

variable "lake" {
  description = "Table bucket with bronze, silver and gold."
  type        = object({ name = string, arn = string })
  nullable    = false
}

variable "tables" {
  description = "DynamoDB tables of the layer data."
  type        = map(object({ name = string, writer_policy_json = string }))
  nullable    = false
}

variable "report_schedule" {
  description = "When the reports are made, such as cron(0 2 * * ? *)."
  type        = string
  nullable    = false
}

variable "gold_queries" {
  description = "Table of gold to the query that fills it. {lake} stands for the name of the catalog."
  type        = map(string)
  nullable    = false
}

variable "personal_columns" {
  description = "Columns of the orders that analysts do not see."
  type        = list(string)
  nullable    = false
}

variable "jobs" {
  description = "Size of the Spark jobs: workers, and flex for spare servers, which cost less and may start later."
  type        = object({ workers = number, flex = bool })
  nullable    = false
}

variable "max_scan_gb" {
  description = "Most data that one query may read. Athena stops it there."
  type        = number
  nullable    = false
}

variable "analyst_role_arns" {
  description = "Label to the role with which people of the company come into this account, such as one of IAM Identity Center. They may then take the role of the analysts. Empty for none."
  type        = map(string)
  nullable    = false
}

variable "finance" {
  description = "Data warehouse for finance: create, the most units at the same time, and the unit hours after which it stops for the day. It is paid only while queries run, and needs three zones."
  type        = object({ create = bool, base_capacity = number, max_capacity = number, unit_hours_per_day = number })
  nullable    = false
}
