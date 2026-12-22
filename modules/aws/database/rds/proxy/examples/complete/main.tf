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
  description = "Private subnet IDs in three AZs of the Aurora cluster's VPC, for example module.vpc.subnet_ids[\"private\"]."
  type        = list(string)
}

variable "proxy_security_group_id" {
  description = "Caller-owned security group for the proxy and its endpoints: inbound 5432 from the clients, outbound 5432 to the database security group."
  type        = string
}

variable "app_secret_arn" {
  description = "Secret of the application database user, encrypted with a customer managed key."
  type        = string
}

variable "migrations_secret_arn" {
  description = "Secret of the schema migration user, encrypted with a customer managed key."
  type        = string
}

variable "aurora_cluster_arn" {
  description = "ARN of the Aurora PostgreSQL cluster (arn:aws:rds:us-east-1:111122223333:cluster:<id>), for example the database module's arn output; it may be unknown at plan."
  type        = string
}

variable "alarm_topic_arn" {
  description = "SNS topic for alarm and OK notifications (its policy allows cloudwatch.amazonaws.com to publish)."
  type        = string
}

variable "permissions_boundary_arn" {
  description = "Permissions boundary the organization requires on every role."
  type        = string
}

# Aurora PostgreSQL target with a reader endpoint, two secrets, a smaller pool share, alarms on.
module "proxy" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/rds/proxy?ref=<version>"

  application = "orders"
  environment = "prod"
  name        = "core"

  network = {
    subnets            = { for index, id in var.private_subnet_ids : "az${index}" => id }
    security_group_ids = [var.proxy_security_group_id]
  }

  secret_arns = {
    app        = var.app_secret_arn
    migrations = var.migrations_secret_arn
  }

  # type is a literal; arn can come from a cluster created in the same apply.
  target = {
    type = "cluster"
    arn  = var.aurora_cluster_arn
  }

  auth = {
    iam_auth                  = "REQUIRED"
    client_password_auth_type = "POSTGRES_SCRAM_SHA_256"
  }

  connection = {
    idle_client_timeout       = 900
    max_connections_percent   = 75
    connection_borrow_timeout = 60
  }

  endpoints = {
    reader = { target_role = "READ_ONLY" }
  }

  alarms = {
    create        = true
    sns_topic_arn = var.alarm_topic_arn
    thresholds    = { connection_pool_saturation = 85 }
  }

  permissions_boundary_arn = var.permissions_boundary_arn

  tags = {
    DataClassification = "internal"
  }
}

output "proxy" {
  description = "Endpoints, ID and role of the proxy."
  value = {
    endpoint  = module.proxy.endpoint
    endpoints = module.proxy.endpoints
    id        = module.proxy.id
    role_arn  = module.proxy.role_arn
  }
}

output "alarm_arns" {
  description = "Alarm key to ARN."
  value       = module.proxy.alarm_arns
}
