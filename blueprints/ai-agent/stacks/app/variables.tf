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

variable "knowledge" {
  description = "Knowledge base with the documents, from the data stack."
  type        = object({ id = string, arn = string })
  nullable    = false
}

variable "alarm_topic_arn" {
  description = "SNS topic for alarms and alerts, from the data stack."
  type        = string
  nullable    = false
}

variable "model" {
  description = "Inference profile of AWS for the model, such as eu.anthropic.claude-sonnet-5-5. The account must have access to it."
  type        = string
  nullable    = false
}

variable "system_prompt" {
  description = "What the agent is, what it does and what it never does."
  type        = string
  nullable    = false
}

variable "tools" {
  description = "Functions that the agent may call, by label: function_arn with an alias, and tools with description and input_schema (JSON) of each."
  type = map(object({
    description  = string
    function_arn = string
    tools        = map(object({ description = string, input_schema = string }))
  }))
  default  = {}
  nullable = false
}

variable "memory_days" {
  description = "Days that the agent remembers a conversation, 3 to 365."
  type        = number
  nullable    = false
}

variable "limits" {
  description = "Most steps and tokens for one question. They stop an agent that goes in circles before it becomes expensive."
  type        = object({ steps = number, tokens = number })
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
