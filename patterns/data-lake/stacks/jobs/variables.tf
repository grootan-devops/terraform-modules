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

variable "files" {
  description = "Bucket with landing/, code/ and quarantine/, from the data stack."
  type        = object({ name = string, arn = string })
  nullable    = false
}

variable "lake" {
  description = "Table bucket with bronze, silver and gold, from the data stack."
  type        = object({ name = string, arn = string })
  nullable    = false
}

variable "data_key_arn" {
  description = "KMS key of the files and tables, from the data stack."
  type        = string
  nullable    = false
}

variable "alarm_topic_arn" {
  description = "SNS topic for alarms and alerts, from the data stack."
  type        = string
  nullable    = false
}

variable "jobs" {
  description = "workers: most machines that a job may use, 2 or more. flex: cheaper, but a job may start late."
  type        = object({ workers = number, flex = bool })
  nullable    = false
}

variable "gold_queries" {
  description = "SQL that fills the tables of gold, by label. {lake} becomes the catalog of the lake."
  type        = map(string)
  default     = {}
  nullable    = false
}

variable "schedule" {
  description = "When the pipeline runs."
  type        = object({ expression = string, timezone = string })
  nullable    = false
}

variable "run_triggers" {
  description = "Start by itself at the time of schedule. false: start by hand."
  type        = bool
  nullable    = false
}

variable "max_scan_gb" {
  description = "Most data that one query of a person may read, in GB."
  type        = number
  nullable    = false
}

variable "protect" {
  description = "Refuse to delete the workgroup with its history. false only where it may go."
  type        = bool
  nullable    = false
}

variable "tracing" {
  description = "Traces in X-Ray. Paid."
  type        = bool
  nullable    = false
}

variable "alarms" {
  description = "Create the CloudWatch alarms."
  type        = bool
  nullable    = false
}

variable "log_retention_in_days" {
  description = "Days that logs stay."
  type        = number
  nullable    = false
}
