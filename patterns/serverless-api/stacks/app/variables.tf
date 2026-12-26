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
  description = "Address of the API, such as api.example.com, inside the hosted zone."
  type        = string
  nullable    = false
}

variable "hosted_zone" {
  description = "Public zone in Route 53 that exists already."
  type        = object({ id = string, name = string })
  nullable    = false
}

variable "table" {
  description = "Table with the data, from the data stack."
  type        = object({ name = string, reader_policy_json = string, writer_policy_json = string })
  nullable    = false
}

variable "login" {
  description = "Who issues the tokens of the users, from the data stack."
  type        = object({ issuer_url = string, client_id = string, user_pool_id = string })
  nullable    = false
}

variable "alarm_topic_arn" {
  description = "SNS topic for alarms and alerts, from the data stack."
  type        = string
  nullable    = false
}

variable "function" {
  description = "Size of the function. memory_size also decides the speed of the processor. max_copies: most copies at the same time, null for the limit of the account. AWS refuses a number that a new account with its low limit cannot spare."
  type = object({
    runtime     = string
    memory_size = number
    max_copies  = optional(number)
  })
  nullable = false
}

variable "routes" {
  description = "Routes that need a login, such as GET /orders. $default takes every other request."
  type        = set(string)
  default     = ["$default"]
  nullable    = false
}

variable "public_routes" {
  description = "Routes that everybody on the internet may call, such as GET /health."
  type        = set(string)
  default     = ["GET /health"]
  nullable    = false
}

variable "website_origins" {
  description = "Websites whose browsers may call the API, such as https://www.example.com."
  type        = set(string)
  default     = []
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

variable "throttling" {
  description = "Most requests a second for the whole API, and how many may come at once."
  type        = object({ rate = number, burst = number })
  nullable    = false
}

variable "tracing" {
  description = "Traces in X-Ray and a metric for each route. Paid."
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
