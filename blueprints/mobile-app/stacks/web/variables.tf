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

variable "api_url" {
  description = "Address of the GraphQL API, from the api stack."
  type        = string
  nullable    = false
}

variable "login" {
  description = "Who signs in the staff, from the data stack."
  type        = object({ user_pool_id = string, user_pool_arn = string, issuer_url = string, sign_in_domain = string, client_ids = map(string) })
  nullable    = false
}

variable "releases_bucket" {
  description = "Bucket with the releases of the admin page, from the data stack."
  type        = object({ name = string, writer_policy_json = string })
  nullable    = false
}

variable "alarm_topic_arn" {
  description = "SNS topic for alarms and alerts, from the network stack."
  type        = string
  nullable    = false
}

variable "admin" {
  description = "Size of the admin page: runtime, most copies at the same time (2 or more), and most requests in a second (100 to 1000 in steps of 100)."
  type        = object({ runtime = string, max_copies = number, requests_per_second = number })
  nullable    = false
}

variable "admin_release" {
  description = "Key of the .zip with the admin page in the bucket for releases, such as admin/1.4.0.zip. Give every release a new one."
  type        = string
  nullable    = false
}

variable "pipeline_role_arns" {
  description = "Label to the role of your pipeline that may release. Empty makes no role for it."
  type        = map(string)
  default     = {}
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
