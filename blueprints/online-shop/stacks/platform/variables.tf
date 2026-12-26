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

variable "internal_zone" {
  description = "Private zone, for the names that only our network and the warehouse find."
  type        = object({ id = string, name = string })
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

variable "label_port" {
  description = "Port of the label program on its server."
  type        = number
  nullable    = false
}

variable "upload_paths" {
  description = "Paths of the shop that take files and bodies above 8 KB. The web firewall blocks them everywhere else."
  type        = list(string)
  nullable    = false
}

variable "switches" {
  description = "Name of each switch that the team turns while the shop runs, to its text in the console. All start turned off."
  type        = map(string)
  nullable    = false
}

variable "zone_test_windows" {
  description = "When AWS may test each week that the shop lives without one zone, in UTC, such as Tue:09:00-Tue:15:00."
  type        = list(string)
  nullable    = false
}

variable "edge_locations" {
  description = "Where CloudFront answers: cheapest, most or all."
  type        = string
  nullable    = false
}

variable "alarm_email" {
  description = "Address that gets the alarms of CloudFront. Null sends none."
  type        = string
  default     = null
}

variable "kubernetes_version" {
  description = "Version of Kubernetes, such as 1.36. Raise it one environment after the other."
  type        = string
  nullable    = false
}

variable "nodes" {
  description = "Servers of the cluster: types of the same size and processor, and how many. The Cluster Autoscaler moves between min and max."
  type        = object({ instance_types = list(string), min = number, max = number })
  nullable    = false
}

variable "spot" {
  description = "Take spare servers of AWS: cheaper, and AWS may take one back with two minutes notice."
  type        = bool
  nullable    = false
}

variable "cluster_admin_arns" {
  description = "Label to the role of people or pipelines that may do everything in the cluster."
  type        = map(string)
  nullable    = false

  validation {
    condition     = length(var.cluster_admin_arns) > 0
    error_message = "cluster_admin_arns needs at least one role, or nobody gets into the cluster."
  }
}

variable "shop_team_arns" {
  description = "Label to the role of people that may change the namespace shop, and look at the rest."
  type        = map(string)
  nullable    = false
}

variable "database" {
  description = "Address of the database and the policy to log in as shop."
  type        = object({ host = string, port = number, connect_policy_json = string })
  nullable    = false
}

variable "cache" {
  description = "Address of the cache and the policy to log in."
  type        = object({ host = string, port = number, user = string, connect_policy_json = string })
  nullable    = false
}

variable "tables" {
  description = "DynamoDB tables of the layer data."
  type        = map(object({ name = string, reader_policy_json = string }))
  nullable    = false
}

variable "invoices_bucket" {
  description = "Bucket with the invoices."
  type        = object({ name = string, reader_policy_json = string })
  nullable    = false
}

variable "labels" {
  description = "File system with the labels of the warehouse."
  type        = object({ arn = string })
  nullable    = false
}

variable "clicks" {
  description = "Stream for the clicks of the customers."
  type        = object({ name = string, producer_policy_json = string })
  nullable    = false
}

variable "events" {
  description = "Event bus of the shop."
  type        = object({ arn = string, publisher_policy_json = string })
  nullable    = false
}

variable "customers" {
  description = "Login of the customers."
  type        = object({ issuer_url = string, client_id = string, sign_in_domain = string })
  nullable    = false
}

variable "order_rights" {
  description = "Store with the rules who may see which order."
  type        = object({ id = string, ask_policy_json = string })
  nullable    = false
}

variable "live" {
  description = "API that changes the screens of the customers."
  type        = object({ http_host = string, realtime_host = string, publish_policy_json = string })
  nullable    = false
}

variable "returns" {
  description = "Workflow of the returns and its queue."
  type        = object({ arn = string, queue_url = string, start_policy_json = string, consumer_policy_json = string })
  nullable    = false
}

variable "search" {
  description = "Role, addresses and model of the search."
  type        = object({ role_arn = string, endpoint = string, collection_name = string, vectors_bucket = string, embedding_model = string })
  nullable    = false
}

variable "assistant" {
  description = "The assistant and the policy to call it."
  type        = object({ arn = string, invoke_policy_json = string })
  nullable    = false
}
