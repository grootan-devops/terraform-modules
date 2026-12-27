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
  description = "Address of the website, such as shop.example.com, inside the hosted zone. The API gets api. in front of it."
  type        = string
  nullable    = false
}

variable "hosted_zone" {
  description = "Public zone in Route 53 that exists already."
  type        = object({ id = string, name = string })
  nullable    = false
}

variable "subnet_ids" {
  description = "Subnets of the functions, from the network stack."
  type        = list(string)
  nullable    = false
}

variable "functions_security_group_id" {
  description = "Security group of the functions. It lets them reach only the database."
  type        = string
  nullable    = false
}

variable "database" {
  description = "Where the database is, and the rights to connect to it, from the data stack."
  type        = object({ host = string, connect_policy_json = string, admin_connect_policy_json = string })
  nullable    = false
}

variable "login" {
  description = "Who signs in the users, from the data stack."
  type        = object({ user_pool_id = string, user_pool_arn = string, issuer_url = string, sign_in_domain = string, client_ids = map(string) })
  nullable    = false
}

variable "alarm_topic_arn" {
  description = "SNS topic for alarms and alerts, from the network stack."
  type        = string
  nullable    = false
}

variable "function" {
  description = "Size of the function that answers the API. memory_size also decides the speed of the processor. max_copies: most copies at the same time, null for the limit of the account."
  type        = object({ runtime = string, memory_size = number, max_copies = optional(number) })
  nullable    = false
}

variable "pipeline_role_arns" {
  description = "Label to the role of your pipeline that may release. Empty makes no role for it."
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
