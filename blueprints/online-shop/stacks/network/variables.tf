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

variable "cidr_block" {
  description = "Address range of the network, a /16. Each environment needs its own, and none may overlap the warehouse."
  type        = string
  nullable    = false

  validation {
    condition     = can(cidrhost(var.cidr_block, 0)) && endswith(var.cidr_block, "/16")
    error_message = "cidr_block must be a /16, such as 10.10.0.0/16. Got \"${var.cidr_block}\"."
  }
}

variable "zones" {
  description = "Zones to run in, two or three. The first one has the NAT gateway with single_zone."
  type        = list(string)
  nullable    = false

  validation {
    condition     = contains([2, 3], length(distinct(var.zones)))
    error_message = "zones needs two or three different zones, such as eu-west-1a. Got ${join(", ", var.zones)}."
  }
}

variable "nat_mode" {
  description = "single_zone: one gateway, cheaper, and no way out when its zone fails. regional: one for each zone."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["single_zone", "regional"], var.nat_mode)
    error_message = "nat_mode must be single_zone or regional. Got \"${var.nat_mode}\"."
  }
}

variable "endpoint_zones" {
  description = "Zones with a paid private endpoint. 1 is the cheapest: when that zone fails, the endpoints are gone."
  type        = number
  nullable    = false
}

variable "private_endpoints" {
  description = "AWS services that get a private address in the network, such as ecr.dkr. Each one costs money by the hour in each zone. Without it the traffic takes the NAT gateway."
  type        = list(string)
  nullable    = false
}

variable "app_port" {
  description = "Port that the shop listens to."
  type        = number
  nullable    = false
}

variable "label_port" {
  description = "Port of the label program on the server."
  type        = number
  nullable    = false
}

variable "alarm_email" {
  description = "Address that gets the alarms. The person must click the link in the first mail. Null sends none."
  type        = string
  default     = null
}
