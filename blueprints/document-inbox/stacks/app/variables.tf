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
  description = "Subnets of the functions and the checker, from the network stack."
  type        = list(string)
  nullable    = false
}

variable "functions_security_group_id" {
  description = "Security group of the functions, from the network stack."
  type        = string
  nullable    = false
}

variable "checker_security_group_id" {
  description = "Security group of the checker, without a way out, from the network stack."
  type        = string
  nullable    = false
}

variable "alarm_topic_arn" {
  description = "SNS topic for alarms and alerts, from the network stack."
  type        = string
  nullable    = false
}

variable "data_key_arn" {
  description = "KMS key of the files and queues, from the data stack."
  type        = string
  nullable    = false
}

variable "queues" {
  description = "The queues mails, documents and pages, from the data stack."
  type        = map(object({ arn = string, url = string, producer_policy_json = string }))
  nullable    = false
}

variable "mails_reader_policy_json" {
  description = "Right to read the mails, from the data stack."
  type        = string
  nullable    = false
}

variable "documents_bucket" {
  description = "Bucket for checked files and results, from the data stack."
  type        = object({ name = string, arn = string, reader_policy_json = string, writer_policy_json = string })
  nullable    = false
}

variable "scratch_bucket" {
  description = "Fast bucket for pictures of pages, from the data stack."
  type        = object({ name = string, reader_policy_json = string, writer_policy_json = string })
  nullable    = false
}

variable "file_access_point_arns" {
  description = "Entrances checked and results of the file system, from the data stack."
  type        = map(string)
  nullable    = false
}

variable "releases_bucket_name" {
  description = "Bucket with the code of the checker, from the data stack."
  type        = string
  nullable    = false
}

variable "checker_code" {
  description = "Path of the zip with the Dockerfile of the checker in the releases bucket. A new path builds a new image."
  type        = string
  nullable    = false
}

variable "runtime" {
  description = "Language of the functions, such as python3.14."
  type        = string
  nullable    = false
}

variable "functions" {
  description = "Size of opener, splitter and reader. memory_size also decides the speed of the processor. max_copies: messages at the same time, 2 or more."
  type        = map(object({ memory_size = number, max_copies = number }))
  nullable    = false

  validation {
    condition     = toset(keys(var.functions)) == toset(["opener", "splitter", "reader"])
    error_message = "functions must have opener, splitter and reader. Got ${join(", ", keys(var.functions))}."
  }
}

variable "longest_run_seconds" {
  description = "Longest run of one function, at most 900. A queue waits six times as long before it gives the message to another copy."
  type        = number
  nullable    = false

  validation {
    condition     = var.longest_run_seconds >= 60 && var.longest_run_seconds <= 900
    error_message = "longest_run_seconds must be 60 to 900. Got ${var.longest_run_seconds}."
  }
}

variable "take_jobs" {
  description = "Let the functions take messages. Set true after the first release of your code: the starter fails every message."
  type        = bool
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
  description = "Days that logs stay in CloudWatch."
  type        = number
  nullable    = false
}

variable "protect" {
  description = "Keep a deleted key for 30 days in place of 7. Without the key nobody can read the logs any more."
  type        = bool
  nullable    = false
}
