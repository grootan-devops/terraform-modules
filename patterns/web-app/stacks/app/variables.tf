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

variable "vpc_id" {
  description = "ID of the network, from the network stack."
  type        = string
  nullable    = false
}

variable "public_subnet_ids" {
  description = "Subnets of the tier public, from the network stack."
  type        = list(string)
  nullable    = false
}

variable "app_subnet_ids" {
  description = "Subnets of the tier app, from the network stack."
  type        = list(string)
  nullable    = false
}

variable "load_balancer_security_group_id" {
  description = "Security group of the load_balancer, from the network stack."
  type        = string
  nullable    = false
}

variable "app_security_group_id" {
  description = "Security group of the app, from the network stack."
  type        = string
  nullable    = false
}

variable "alarm_topic_arn" {
  description = "SNS topic for alarms and alerts, from the network stack."
  type        = string
  nullable    = false
}

variable "domain_name" {
  description = "Address of the app, such as shop.example.com."
  type        = string
  nullable    = false
}

variable "hosted_zone" {
  description = "The Route 53 zone of the domain: id and name, such as example.com."
  type        = object({ id = string, name = string })
  nullable    = false
}

variable "image" {
  description = "Container image with its tag or digest."
  type        = string
  nullable    = false
}

variable "architecture" {
  description = "Processor that the image is built for: arm64 or x86_64."
  type        = string
  nullable    = false
}

variable "upload_paths" {
  description = "Paths that take files and bodies above 8 KB, by how they start. The firewall blocks them everywhere else."
  type        = list(string)
  nullable    = false
}

variable "app_port" {
  description = "Port that the app listens to."
  type        = number
  default     = 8080
  nullable    = false
}

variable "health_path" {
  description = "Path that answers 200 when the app works."
  type        = string
  default     = "/health"
  nullable    = false
}

variable "environment_variables" {
  description = "More plain settings of the app. No secrets."
  type        = map(string)
  default     = {}
  nullable    = false
}

variable "app_settings_secret_arn" {
  description = "Secret with the settings of the app, from the secrets stack."
  type        = string
  nullable    = false
}

variable "secrets_key_arn" {
  description = "KMS key of that secret, from the secrets stack."
  type        = string
  nullable    = false
}

variable "database" {
  description = "Where the database is, from the data stack: endpoint, port and connect_policy_json."
  type        = object({ endpoint = string, port = number, connect_policy_json = string })
  nullable    = false
}

variable "uploads_bucket" {
  description = "Bucket for files, from the data stack."
  type        = object({ name = string, writer_policy_json = string })
  nullable    = false
}

variable "service" {
  description = "Size of the app. vcpus and memory_mib of one copy, how many copies, and spot, which is cheaper but AWS can stop a copy at any time."
  type = object({
    vcpus      = number
    memory_mib = number
    min_copies = number
    max_copies = number
    spot       = bool
  })
  nullable = false
}

variable "container_insights" {
  description = "Metrics of containers: off, basic or enhanced (both paid)."
  type        = string
  nullable    = false
}

variable "protect" {
  description = "Refuse to delete the load balancer."
  type        = bool
  nullable    = false
}

variable "log_retention_in_days" {
  description = "Days that logs are kept."
  type        = number
  nullable    = false
}

variable "alarms" {
  description = "Create the CloudWatch alarms."
  type        = bool
  nullable    = false
}
