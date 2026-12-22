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
  description = "ARN of a customer managed symmetric key in us-east-1 with the key policy statements from the module README (KP1 for the deploy role, KP2 for /aws/neptune/social-prod-graph/*)."
  type        = string
}

variable "private_subnet_ids" {
  description = "Private subnet IDs in three AZs of one VPC, keyed by a stable label."
  type        = map(string)
}

variable "graph_security_group_id" {
  description = "Caller-owned security group that allows port 8182 from the application only."
  type        = string
}

variable "bulk_loader_role_arn" {
  description = "Caller-owned IAM role that trusts rds.amazonaws.com and reads the bulk-load S3 bucket."
  type        = string
}

variable "alerts_topic_arn" {
  description = "SNS topic for alarm notifications; its policy lets cloudwatch.amazonaws.com publish."
  type        = string
}

# Serverless 2.5 to 64 NCUs, a writer and two readers over three AZs, audit and slow-query logs for a
# year, 35-day backups with fixed windows, the S3 bulk loader role, tuned query timeouts and alarms.
module "neptune" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/neptune?ref=<version>"

  application = "social"
  environment = "prod"
  name        = "graph"
  kms_key_arn = var.kms_key_arn
  tags        = { CostCentre = "cc-1234" }

  network = {
    subnets            = var.private_subnet_ids
    security_group_ids = [var.graph_security_group_id]
  }

  database    = { engine_version = "1.4.5.0", port = 8182 }
  capacity    = { instance_class = "db.serverless", serverless = { min_capacity = 2.5, max_capacity = 64 } }
  ha          = { multi_az = true, reader_count = 2, reader_promotion_tier = 1 }
  backup      = { retention_days = 35, preferred_window = "02:00-03:00" }
  maintenance = { preferred_window = "sun:04:00-sun:05:00" }
  protection  = { deletion_protection = true }
  access      = { iam_database_authentication = true }
  logging     = { exports = ["audit", "slowquery"], retention_in_days = 365 }

  parameters = {
    neptune_query_timeout            = "60000"
    neptune_slow_query_log_threshold = "2000"
  }

  associated_roles = {
    bulk_loader = var.bulk_loader_role_arn
  }

  alarms = {
    create        = true
    sns_topic_arn = var.alerts_topic_arn
    thresholds    = { cpu_utilization = 75 }
  }
}

output "endpoint" {
  description = "Writer endpoint."
  value       = module.neptune.endpoint
}

output "reader_endpoint" {
  description = "Reader endpoint."
  value       = module.neptune.reader_endpoint
}

output "consumer_policy_json" {
  description = "Read and write identity policies to attach to application roles."
  value       = module.neptune.consumer_policy_json
}

output "alarm_arns" {
  description = "Alarm key to ARN."
  value       = module.neptune.alarm_arns
}
