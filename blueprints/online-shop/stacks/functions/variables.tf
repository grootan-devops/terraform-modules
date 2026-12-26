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

variable "secret_arns" {
  description = "Label to the secret of the layer access."
  type        = map(string)
  nullable    = false
}

variable "secrets_key_arn" {
  description = "Key of the secrets."
  type        = string
  nullable    = false
}

variable "data_key_arn" {
  description = "Key of the queue, the buckets and the tables."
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

variable "timezone" {
  description = "Time zone of all schedules, such as Europe/Berlin."
  type        = string
  nullable    = false
}

variable "pipeline_role_arns" {
  description = "Label to the role of a pipeline that may release the code of the functions, and nothing else. Empty for none."
  type        = map(string)
  nullable    = false
}

variable "functions" {
  description = "Runtime and size of the functions, and how many copies may run for one queue."
  type        = object({ runtime = string, memory_size = number, max_copies = number })
  nullable    = false
}

variable "function_timeout" {
  description = "Longest run of a function in seconds."
  type        = number
  nullable    = false
}

variable "tracing" {
  description = "Send traces to X-Ray, for a price."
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

variable "database" {
  description = "Address of the database and the policy to log in as shop."
  type        = object({ host = string, port = number, connect_policy_json = string })
  nullable    = false
}

variable "tables" {
  description = "DynamoDB tables of the layer data."
  type        = map(object({ name = string, stream_arn = string, writer_policy_json = string }))
  nullable    = false
}

variable "invoices_bucket" {
  description = "Bucket for invoices and exports."
  type        = object({ name = string, writer_policy_json = string })
  nullable    = false
}

variable "invoice_queue" {
  description = "Queue with the paid orders that wait for their invoice."
  type        = object({ arn = string })
  nullable    = false
}

variable "events" {
  description = "Event bus of the shop."
  type        = object({ arn = string, publisher_policy_json = string })
  nullable    = false
}

variable "mail" {
  description = "Sender of the shop, and the template of the invoice."
  type        = object({ from = string, configuration_set = string, invoice_template = string, sender_policy_json = string })
  nullable    = false
}

variable "customers" {
  description = "Login of the customers, for the live news in the browser."
  type        = object({ id = string, client_id = string })
  nullable    = false
}

variable "order_rights" {
  description = "Store with the rules who may see which order."
  type        = object({ id = string, ask_policy_json = string })
  nullable    = false
}

variable "stock_schedule" {
  description = "When to ask the warehouse for the stock, such as rate(1 hour)."
  type        = string
  nullable    = false
}

variable "low_stock_below" {
  description = "Tell purchasing when fewer pieces than this are left."
  type        = number
  nullable    = false
}

variable "purchasing_email" {
  description = "Address that hears about few pieces. Null for none."
  type        = string
  default     = null
}

variable "return_days" {
  description = "Days that a customer has to send the parcel back."
  type        = number
  nullable    = false
}

variable "tax_schedule" {
  description = "When the export for the tax office runs."
  type        = string
  nullable    = false
}

variable "tax_export_image" {
  description = "Image of the export, in ECR, built for arm64."
  type        = string
  nullable    = false
}

variable "spot" {
  description = "Take spare servers of AWS for the exports: cheaper, and AWS may stop them."
  type        = bool
  nullable    = false
}

variable "sample_stock" {
  description = "Without a warehouse write invented numbers into the stock, to try the shop. Never where customers buy."
  type        = bool
  nullable    = false
}
