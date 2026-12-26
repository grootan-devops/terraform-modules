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
  description = "Address of the shop, such as shop.example.com. The other addresses are below it."
  type        = string
  nullable    = false
}

variable "hosted_zone" {
  description = "Public zone in Route 53 that has the domain, as { id, name }."
  type        = object({ id = string, name = string })
  nullable    = false
}

variable "alarm_topic_arn" {
  description = "SNS topic for alarms and alerts."
  type        = string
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

variable "customers" {
  description = "Login of the customers and suppliers."
  type        = object({ arn = string, issuer_url = string, client_id = string, supplier_scope = string })
  nullable    = false
}

variable "order_status_arn" {
  description = "Function that says where an order is."
  type        = string
  nullable    = false
}

variable "payment_arn" {
  description = "Function that takes the messages of the payment company."
  type        = string
  nullable    = false
}

variable "prices_queue_arn" {
  description = "Queue for the price lists."
  type        = string
  nullable    = false
}

variable "prices_key_arn" {
  description = "Key of this queue."
  type        = string
  nullable    = false
}

variable "live_arn" {
  description = "API that changes the screens of the customers. The web firewall stands in front of it too."
  type        = string
  nullable    = false
}

variable "api_limits" {
  description = "Most requests to one route: each second, and at once."
  type        = object({ requests_per_second = number, at_once = number })
  nullable    = false
}

variable "supplier_api_key_ids" {
  description = "Supplier to the ID of the API key that you made by hand for it. The key counts the requests, the login lets it in."
  type        = map(string)
  nullable    = false
}
