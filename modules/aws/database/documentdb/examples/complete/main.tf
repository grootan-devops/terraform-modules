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
  description = "ARN of a customer managed symmetric key in us-east-1 with the key policy statements from the module README (KP1 for the deploy role, KP2 for /aws/docdb/orders-prod-catalog/audit and /profiler)."
  type        = string
}

variable "vpc_id" {
  description = "VPC of the private subnets and the application security group."
  type        = string
}

variable "private_subnet_ids" {
  description = "Private subnet IDs in three AZs of the VPC."
  type        = list(string)
}

variable "application_security_group_id" {
  description = "Security group of the application tasks that connect to the cluster."
  type        = string
}

variable "alarm_topic_arn" {
  description = "SNS topic that receives alarm notifications."
  type        = string
}

variable "master_password" {
  description = "Master user password. Ephemeral: never stored in plan or state. Keep it in Secrets Manager and pass it with TF_VAR_master_password."
  type        = string
  ephemeral   = true
  sensitive   = true
}

variable "master_password_version" {
  description = "Bump to send a new master_password."
  type        = number
  default     = 1
}

module "documentdb" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/documentdb?ref=<version>"

  application = "orders"
  environment = "prod"
  name        = "catalog"
  tags        = { DataClassification = "confidential" }
  kms_key_arn = var.kms_key_arn

  engine_version          = "8.0.0"
  instance_class          = "db.r6g.xlarge"
  master_username         = "docdbadmin"
  master_password         = var.master_password
  master_password_version = var.master_password_version

  network = {
    vpc_id                     = var.vpc_id
    subnet_ids                 = var.private_subnet_ids
    ingress_security_group_ids = [var.application_security_group_id]
    port                       = 27017
  }

  ha          = { instance_count = 3 }
  backup      = { retention_days = 35, preferred_window = "03:00-04:00" }
  deletion    = { protection = true, final_snapshot = true }
  maintenance = { preferred_window = "sun:05:00-sun:06:00", apply_immediately = false }
  tls         = "tls1.3+"

  logging = {
    exports           = ["audit", "profiler"]
    audit_events      = "ddl,dml_write"
    retention_in_days = 731
  }

  parameters = {
    profiler_threshold_ms = "200"
  }

  alarms = {
    create        = true
    sns_topic_arn = var.alarm_topic_arn
    thresholds    = { cpu_utilization = 70 }
  }
}

output "endpoint" {
  description = "Cluster (writer) endpoint."
  value       = module.documentdb.endpoint
}

output "reader_endpoint" {
  description = "Reader endpoint."
  value       = module.documentdb.reader_endpoint
}

output "arn" {
  description = "Cluster ARN, for storage/backup selection."
  value       = module.documentdb.arn
}

output "alarm_arns" {
  description = "Alarm ARNs by key."
  value       = module.documentdb.alarm_arns
}
