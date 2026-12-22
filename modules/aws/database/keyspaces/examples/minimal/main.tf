terraform {
  required_version = ">= 1.17.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.75.0"
    }
  }
}

provider "aws" {
  region = "us-east-1"
}

variable "kms_key_arn" {
  description = "ARN of a customer managed symmetric key in us-east-1 whose key policy gives the applying role the table-creator statement KP1 from the module README."
  type        = string
}

# One keyspace (orders_dev_orders) with one on-demand table, PITR on and the caller's key.
module "keyspaces" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/keyspaces?ref=<version>"

  application = "orders"
  environment = "dev"
  name        = "orders"
  kms_key_arn = var.kms_key_arn

  tables = {
    orders = {
      columns        = { order_id = "uuid", status = "text" }
      partition_keys = ["order_id"]
    }
  }
}

output "keyspace_name" {
  description = "Keyspace name."
  value       = module.keyspaces.name
}

output "table_arns" {
  description = "Table key to ARN."
  value       = module.keyspaces.table_arns
}
