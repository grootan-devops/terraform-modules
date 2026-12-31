variable "application" {
  description = "Name of the product, the first part of every name."
  type        = string
  nullable    = false
}

variable "environment" {
  description = "Label of this place, such as prod."
  type        = string
  nullable    = false
}

variable "zone" {
  description = "Public zone of this account. The shop has the domain itself."
  type        = object({ id = string, name = string })
  nullable    = false
}

variable "load_balancers" {
  description = "Region to its load balancer, and how much of its traffic it takes: 100, or 0 to empty a Region for work or after a failure."
  type        = map(object({ arn = string, traffic_percentage = number }))
  nullable    = false
}
