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

variable "alarm_topic_arn" {
  description = "SNS topic for alarms and alerts."
  type        = string
  nullable    = false
}

variable "warehouse" {
  description = "The other company network: its range, the public address of its VPN device, its domain, its DNS servers and the address of its stock program. Null for none."
  type = object({
    cidr_block  = string
    vpn_address = string
    domain_name = string
    dns_servers = list(string)
    stock_url   = string
  })
  default = null
}

variable "connect_warehouse" {
  description = "Second step: true connects the warehouse, after its keys are in the secret of the VPN."
  type        = bool
  nullable    = false
}

variable "code_released" {
  description = "Second step: true lets events, schedules and queues start the code, after your pipeline released it."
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

variable "zones" {
  description = "Zones of the network. The failure test takes the second one away."
  type        = list(string)
  nullable    = false
}

variable "site_url" {
  description = "Address of the shop."
  type        = string
  nullable    = false
}

variable "site_arn" {
  description = "The shop in CloudFront."
  type        = string
  nullable    = false
}

variable "load_balancer" {
  description = "The load balancer in CloudWatch, and its alarms."
  type        = object({ arn_suffix = string, alarm_arns = map(string) })
  nullable    = false
}

variable "cluster" {
  description = "The Kubernetes cluster and its alarms."
  type        = object({ arn = string, alarm_arns = map(string) })
  nullable    = false
}

variable "database" {
  description = "The database."
  type        = object({ id = string })
  nullable    = false
}

variable "function_names" {
  description = "Label to the name of each function."
  type        = map(string)
  nullable    = false
}

variable "files_bucket" {
  description = "Bucket with the script of the website check, in code/canaries/."
  type        = object({ name = string })
  nullable    = false
}

variable "hours_without_orders" {
  description = "Alarm when nobody ordered for so many hours, 1 to 24."
  type        = number
  nullable    = false
}

variable "check_resilience" {
  description = "Let AWS Resilience Hub look for weak points, for a price each month. Needs alarms."
  type        = bool
  nullable    = false

  validation {
    condition     = !var.check_resilience || var.alarms
    error_message = "check_resilience needs alarms = true: the failure test stops when the alarm rings."
  }
}
