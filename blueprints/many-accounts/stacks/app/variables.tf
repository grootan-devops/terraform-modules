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

variable "vpc_id" {
  description = "ID of the network."
  type        = string
  nullable    = false
}

variable "subnet_ids" {
  description = "Tier to its subnets: public, app and database."
  type        = map(list(string))
  nullable    = false
}

variable "security_group_ids" {
  description = "Kind of thing to its security group."
  type        = map(string)
  nullable    = false
}

variable "alarm_topic_arn" {
  description = "SNS topic for alarms and alerts of this account and Region."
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

variable "domain_name" {
  description = "Domain of the shop, the same in both Regions."
  type        = string
  nullable    = false
}

variable "first_region" {
  description = "true in the Region that makes the records for both. Its layer app comes first."
  type        = bool
  nullable    = false
}

variable "zone_id" {
  description = "Public zone of this domain, in this account."
  type        = string
  nullable    = false
}

variable "app_port" {
  description = "Port that the shop listens to."
  type        = number
  nullable    = false
}

variable "health_path" {
  description = "Path that answers 200 when the shop works."
  type        = string
  nullable    = false
}

variable "image" {
  description = "Image of the shop with its tag, from the network account, in this Region."
  type        = string
  nullable    = false
}

variable "service" {
  description = "Size of one copy of the shop, how many copies, and spot for spare capacity of AWS."
  type        = object({ vcpus = number, memory_mib = number, min_copies = number, max_copies = number, spot = bool })
  nullable    = false
}

variable "database" {
  description = "Addresses of the database, and the policies to log in as shop."
  type        = object({ writer_host = string, reader_host = string, port = number, connect_policies_json = map(string) })
  nullable    = false
}

variable "carts" {
  description = "Table of the shopping carts."
  type        = object({ name = string, reader_policy_json = string, writer_policy_json = string })
  nullable    = false
}

variable "pictures" {
  description = "Where the shop reads and writes pictures."
  type        = object({ address = string, reader_policy_json = string, writer_policy_json = string })
  nullable    = false
}

variable "app_settings" {
  description = "Region to the secret with the settings of the shop, and to its key."
  type        = object({ arns = map(string), key_arns = map(string) })
  nullable    = false
}

variable "shared_apps" {
  description = "Check of postal addresses in the network account: its address, and the policy to call it. Null where this Region has none."
  type        = object({ check_address_url = string, client_policy_json = string })
  default     = null
}

variable "office_url" {
  description = "Address of the back office. Null for none."
  type        = string
  default     = null
}

variable "behind_accelerator" {
  description = "true when the layer entrance gives the domain to both Regions. false gives it to this load balancer."
  type        = bool
  nullable    = false
}

variable "partner_account_ids" {
  description = "Name of a company to its AWS account, which may ask for a private way to the shop. Empty for none."
  type        = map(string)
  nullable    = false
}

variable "partner_endpoint_ids" {
  description = "Name of a company to the ID of its endpoint, once it asked. Only these are let in."
  type        = map(string)
  nullable    = false
}
