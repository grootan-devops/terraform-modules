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

# Placeholders for resources created elsewhere: the key (security/kms), the network
# (VPC module), the security groups, the secrets, and the job role (IAM).
locals {
  kms_key_arn       = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
  subnet_ids        = ["subnet-0123456789abcdef0", "subnet-0fedcba9876543210"]
  security_group_id = "sg-0123456789abcdef0"
  db_secret_arn     = "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop/prod/db-AbCdEf"
  job_role_arn      = "arn:aws:iam::111122223333:role/shop-prod-batch-job"
}

module "batch" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/compute/batch?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "batch"
  kms_key_arn = local.kms_key_arn
  tags        = { Team = "data" }

  logs = {
    retention_in_days = 90
  }

  compute_environments = {
    standard = {
      subnets            = local.subnet_ids
      security_group_ids = [local.security_group_id]
      max_vcpus          = 64
    }
    spot = {
      subnets            = local.subnet_ids
      security_group_ids = [local.security_group_id]
      max_vcpus          = 128
      fargate_spot       = true
    }
  }

  scheduling_policies = {
    fair = {
      share_decay_seconds = 3600
      share_distribution = [
        { share_identifier = "reports", weight_factor = 2 },
        { share_identifier = "imports", weight_factor = 1 },
      ]
    }
  }

  job_queues = {
    priority = {
      priority                 = 100
      compute_environment_keys = ["standard", "spot"]
      scheduling_policy_key    = "fair"
    }
  }

  job_definitions = {
    report = {
      image                 = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/report:2.0.0"
      command               = ["python", "run.py"]
      vcpu                  = 2
      memory_mib            = 8192
      ephemeral_storage_gib = 50
      environment           = { REPORT_FORMAT = "parquet" }
      secrets               = { DB_PASSWORD = local.db_secret_arn }
      job_role_arn          = local.job_role_arn
      retry_attempts        = 3
      timeout_seconds       = 7200
    }
  }
}

output "job_queue_arns" {
  value = module.batch.job_queue_arns
}

output "job_definition_arns" {
  value = module.batch.job_definition_arns
}
