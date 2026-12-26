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

variable "alarm_topic_arn" {
  description = "SNS topic for alarms and alerts."
  type        = string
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

variable "order_status_arn" {
  description = "Function that says where an order is."
  type        = string
  nullable    = false
}

variable "model" {
  description = "Cross-Region profile of a model in Bedrock, such as eu.anthropic.claude-sonnet-5-5. Its first part must fit the Region."
  type        = string
  nullable    = false
}

variable "system_prompt" {
  description = "What the assistant is and how it answers."
  type        = string
  nullable    = false
}

variable "assistant_limits" {
  description = "Most steps and tokens for one answer. They stop an expensive loop."
  type        = object({ steps = number, tokens = number })
  nullable    = false
}

variable "old_file_versions_days" {
  description = "Days that a changed or deleted manual can come back."
  type        = number
  nullable    = false
}
