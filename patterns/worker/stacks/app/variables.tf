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

variable "jobs_queue" {
  description = "Queue with the work, from the data stack."
  type        = object({ arn = string, url = string, producer_policy_json = string })
  nullable    = false
}

variable "incoming_bucket" {
  description = "Bucket whose new files become jobs, from the data stack."
  type        = object({ name = string, reader_policy_json = string, writer_policy_json = string })
  nullable    = false
}

variable "results_bucket" {
  description = "Bucket for what the worker makes, from the data stack."
  type        = object({ name = string, reader_policy_json = string, writer_policy_json = string })
  nullable    = false
}

variable "data_key_arn" {
  description = "KMS key of the queue and the files, from the data stack."
  type        = string
  nullable    = false
}

variable "alarm_topic_arn" {
  description = "SNS topic for alarms and alerts, from the data stack."
  type        = string
  nullable    = false
}

variable "worker" {
  description = "Size of the worker. memory_size also decides the speed of the processor. max_copies: jobs at the same time, 2 or more."
  type        = object({ runtime = string, memory_size = number, max_copies = number })
  nullable    = false
}

variable "longest_job_seconds" {
  description = "Longest run of one job, at most 900. For longer ones take compute/batch."
  type        = number
  nullable    = false

  validation {
    condition     = var.longest_job_seconds >= 1 && var.longest_job_seconds <= 900
    error_message = "longest_job_seconds must be 1 to 900. For longer jobs take compute/batch. Got ${var.longest_job_seconds}."
  }
}

variable "take_jobs" {
  description = "Let the worker take jobs. Set true after the first release of your code: the starter fails every job."
  type        = bool
  nullable    = false
}

variable "schedules" {
  description = "Jobs at a time, by label: expression, such as cron(0 3 * * ? *), and timezone. The message is { \"job\": \"<label>\" }."
  type        = map(object({ expression = string, timezone = optional(string, "UTC") }))
  default     = {}
  nullable    = false
}

variable "run_schedules" {
  description = "Run the schedules. false keeps them, but they do not start."
  type        = bool
  nullable    = false
}

variable "environment_variables" {
  description = "More settings for the code. Never a secret."
  type        = map(string)
  default     = {}
  nullable    = false
}

variable "pipeline_role_arns" {
  description = "Label to the role of your pipeline that may release new code. Empty makes no role for it."
  type        = map(string)
  default     = {}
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

variable "protect" {
  description = "Keep a deleted key for 30 days in place of 7. Without the key nobody can read the logs any more."
  type        = bool
  nullable    = false
}
