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

variable "vpc_id" {
  description = "ID of the network."
  type        = string
  nullable    = false
}

variable "app_subnet_ids_by_zone" {
  description = "Zone to its subnet for apps."
  type        = map(string)
  nullable    = false
}

variable "security_group_ids" {
  description = "Who opens a door for whom: the security groups of the layer network."
  type        = map(string)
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
  description = "Address range of the network."
  type        = string
  nullable    = false
}

variable "route_table_ids" {
  description = "Label to route table that gets the way to the warehouse."
  type        = map(string)
  nullable    = false
}

variable "endpoint_zones" {
  description = "Zones in which the VPN for the team waits, each paid by the hour. 1 is the cheapest: when that zone fails, nobody can connect."
  type        = number
  nullable    = false
}

variable "team_vpn" {
  description = "Client VPN for the team, paid by the hour. Without it people reach the network with Session Manager over a node."
  type        = bool
  nullable    = false
}

variable "team_cidr_block" {
  description = "Addresses of the people in the VPN, /12 to /22. It must not overlap any network."
  type        = string
  nullable    = false
}

variable "team_groups" {
  description = "Groups of the company login that may use the VPN, as the login sends them in memberOf."
  type        = list(string)
  nullable    = false
}

variable "company_login" {
  description = "SAML metadata of the VPN app in the company login. It is public."
  type        = string
  nullable    = false
}
