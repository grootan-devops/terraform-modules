terraform {
  required_version = ">= 1.9.0"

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

variable "deployer_role_arn" {
  description = "Existing IAM role that runs Terraform for this stack (KP2). Aurora DSQL uses the key on its behalf when the cluster is created or its key changes."
  type        = string
}

variable "app_vpc_id" {
  description = "VPC (in us-east-1) whose interface endpoint for the cluster's vpc_endpoint_service_name carries all client connections."
  type        = string
}

variable "peer_cluster_arn" {
  description = "ARN of the peer multi-Region cluster in us-east-2, created by the us-east-2 stack with the same witness Region. Leave empty on the first apply of both stacks, then set it in both within 30 minutes (see the README peering procedure)."
  type        = string
  default     = ""
}

variable "alarm_topic_arn" {
  description = "SNS topic ARN that receives alarm notifications."
  type        = string
}

variable "dr_vault_arn" {
  description = "Backup vault in us-east-2 (the peer Region) that receives a copy of each recovery point, so a multi-Region restore has the recovery point in both Regions."
  type        = string
  default     = "arn:aws:backup:us-east-2:111122223333:backup-vault:payments-prod-ledger"
}

data "aws_caller_identity" "current" {}

# Key for the cluster. KP1: dsql.amazonaws.com, scoped to clusters in this account and Region.
# KP2: the deployer is a key user. The deployer role exists before this apply (IAM eventual
# consistency). In us-east-2 the peer stack creates its own key.
module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  providers = {
    aws         = aws
    aws.replica = aws
  }

  application = "payments"
  environment = "prod"
  name        = "ledger-dsql"

  service_principals = {
    dsql = {
      service     = "dsql.amazonaws.com"
      actions     = ["kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey", "kms:DescribeKey"]
      source_arns = ["arn:aws:dsql:us-east-1:${data.aws_caller_identity.current.account_id}:cluster/*"]
    }
  }

  key_user_arns = {
    deployer = var.deployer_role_arn
  }
}

module "dsql" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/dsql?ref=<version>"

  application = "payments"
  environment = "prod"
  name        = "ledger"
  kms_key_arn = module.kms.arn

  tags = {
    DataClass = "confidential"
  }

  cluster = {
    deletion_protection_enabled = true
    force_destroy               = false
  }

  multi_region = {
    witness_region    = "us-west-2"
    peer_cluster_arns = var.peer_cluster_arn == "" ? [] : [var.peer_cluster_arn]
  }

  access = {
    allowed_vpc_ids = [var.app_vpc_id]
  }

  # Daily backup into a vault encrypted with the same key, copied to the peer Region.
  backup = {
    create            = true
    retention_days    = 35
    copy_to_vault_arn = var.dr_vault_arn
  }

  alarms = {
    create        = true
    sns_topic_arn = var.alarm_topic_arn
    thresholds = {
      total_dpu = 5000
    }
  }
}

output "cluster_arn" {
  description = "Cluster ARN; give it to the peer stack and to consumer IAM policies."
  value       = module.dsql.arn
}

output "cluster_id" {
  description = "Cluster identifier."
  value       = module.dsql.id
}

output "vpc_endpoint_service_name" {
  description = "Service name for the interface VPC endpoint in app_vpc_id."
  value       = module.dsql.vpc_endpoint_service_name
}

output "alarm_arns" {
  description = "Alarm key to alarm ARN."
  value       = module.dsql.alarm_arns
}

output "endpoint" {
  description = "Cluster endpoint <id>.dsql.us-east-1.on.aws."
  value       = module.dsql.endpoint
}

output "backup_plan_arn" {
  description = "AWS Backup plan that backs up the cluster."
  value       = module.dsql.backup_plan_arn
}
