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

variable "network" {
  description = "Range of the network, a /16 from the plan of the company, its zones, and nat_mode: single_zone (cheaper) or regional."
  type        = object({ cidr_block = string, zones = list(string), nat_mode = string })
  nullable    = false

  validation {
    condition     = can(cidrhost(var.network.cidr_block, 0)) && endswith(var.network.cidr_block, "/16") && contains([2, 3], length(distinct(var.network.zones)))
    error_message = "network needs a /16 such as 10.4.0.0/16, and two or three different zones."
  }
}

variable "pool_id" {
  description = "Pool of the network account that this range comes from. It refuses a range that somebody uses already."
  type        = string
  nullable    = false
}

variable "hub_id" {
  description = "Hub of this Region, in the network account."
  type        = string
  nullable    = false
}

variable "company_cidr_block" {
  description = "All private addresses of the company. They go to the hub."
  type        = string
  nullable    = false
}

variable "members_ready" {
  description = "Second step: true sends traffic to the hub, after the network account let this network in."
  type        = bool
  nullable    = false
}

variable "dns_profile_id" {
  description = "Names and name filter of the company for this Region, from the network account."
  type        = string
  nullable    = false
}

variable "shared_apps" {
  description = "Network of the shared apps, in the network account. Null where this Region has none."
  type        = object({ arn = string })
  default     = null
}

variable "sink_arn" {
  description = "Where the security account looks at this Region."
  type        = string
  nullable    = false
}

variable "domain_name" {
  description = "Domain that this account owns, such as shop.example.com. Null in the second Region, which uses the same one."
  type        = string
  default     = null
}

variable "app_port" {
  description = "Port that the shop listens to."
  type        = number
  nullable    = false
}

variable "office_port" {
  description = "Port of the program in the back office."
  type        = number
  nullable    = false
}

variable "office_cidr_block" {
  description = "Range of the back office in the same account and Region. Null for none."
  type        = string
  default     = null
}

variable "first_database_cidr_block" {
  description = "Only in the second Region: range of the network with the main database."
  type        = string
  default     = null
}

variable "database_guests" {
  description = "Name of a network to its range, for networks outside of this one that may open the database."
  type        = map(string)
  nullable    = false
}

variable "alarm_email" {
  description = "Address that gets the alarms. The person must click the link in the first mail. Null sends none."
  type        = string
  default     = null
}
