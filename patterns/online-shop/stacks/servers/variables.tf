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

variable "data_key_arn" {
  description = "Key of the queue, the buckets and the tables."
  type        = string
  nullable    = false
}

variable "backup" {
  description = "Plan that keeps a backup of each day."
  type        = object({ plan_id = string, role_arn = string })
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

variable "protect" {
  description = "Refuse to delete what holds data, and keep a deleted key for 30 days in place of 7."
  type        = bool
  nullable    = false
}

variable "internal_zone" {
  description = "Private zone of the network."
  type        = object({ id = string, name = string })
  nullable    = false
}

variable "labels" {
  description = "File system for the labels, and its access point."
  type        = object({ id = string, access_point_id = string })
  nullable    = false
}

variable "files_bucket" {
  description = "Bucket with the program, in code/servers/."
  type        = object({ name = string, arn = string })
  nullable    = false
}

variable "label_port" {
  description = "Port of the label program."
  type        = number
  nullable    = false
}

variable "label_server_type" {
  description = "Size of the server, with an ARM processor, such as t4g.small."
  type        = string
  nullable    = false
}

variable "patch_schedule" {
  description = "When the server installs patches and restarts, in UTC."
  type        = string
  nullable    = false
}

variable "label_restart_schedule" {
  description = "When the label program starts again and takes its newest version, in UTC."
  type        = string
  nullable    = false
}
