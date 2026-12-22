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

variable "private_subnet_ids" {
  description = "At least two private subnet IDs in different AZs of the database's VPC, for example module.vpc.subnet_ids[\"private\"]."
  type        = list(string)
}

variable "proxy_security_group_id" {
  description = "Caller-owned security group for the proxy: inbound 5432 from the clients, outbound 5432 to the database security group."
  type        = string
}

variable "secret_arn" {
  description = "Secrets Manager secret holding {\"username\", \"password\"} of a database user, encrypted with a customer managed key (security/secrets-manager arn)."
  type        = string
}

variable "db_instance_arn" {
  description = "ARN of the RDS for PostgreSQL instance (arn:aws:rds:us-east-1:111122223333:db:<id>), for example the database module's arn output."
  type        = string
}

# TLS required, Secrets Manager authentication, IAM authentication required from clients, no alarms.
module "proxy" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/rds/proxy?ref=<version>"

  application = "orders"
  environment = "dev"
  name        = "core"

  network = {
    subnets            = { for index, id in var.private_subnet_ids : "az${index}" => id }
    security_group_ids = [var.proxy_security_group_id]
  }

  secret_arns = {
    app = var.secret_arn
  }

  target = {
    type = "instance"
    arn  = var.db_instance_arn
  }
}

output "proxy_endpoint" {
  description = "Default read/write endpoint (port 5432, sslmode=require or stricter)."
  value       = module.proxy.endpoint
}

output "proxy_id" {
  description = "Proxy resource ID for the clients' rds-db:connect policy."
  value       = module.proxy.id
}
