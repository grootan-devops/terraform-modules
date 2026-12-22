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

variable "alarm_topic_arn" {
  description = "SNS topic that receives the collection alarms."
  type        = string
}

variable "admin_role_arn" {
  description = "Existing operator role in this account that administers the collection data."
  type        = string
}

# Customer managed key. The Terraform apply role needs kms:DescribeKey and kms:CreateGrant on it,
# scoped to aoss.<region>.amazonaws.com (see the module README, Caller key policy).
module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  providers = {
    aws         = aws
    aws.replica = aws
  }

  application = "search"
  environment = "prod"
  name        = "catalog"
  description = "Encrypts the search-prod-catalog OpenSearch Serverless collection."
}

# VPC with an aoss-data PrivateLink endpoint (private DNS on, TCP 443 from the VPC CIDR).
module "vpc" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc?ref=<version>"

  application = "search"
  environment = "prod"
  name        = "network"
  kms_key_arn = module.kms.arn
  cidr_block  = "10.20.0.0/16"

  subnets = {
    private = {
      cidrs = ["10.20.0.0/20", "10.20.16.0/20", "10.20.32.0/20"]
    }
  }

  endpoints = {
    interface = {
      services = {
        "aoss-data" = {}
      }
    }
  }
}

# Ingestion role. It gets the identity-side data plane policy from the module; the data access
# policy grants it writer permissions.
module "ingest_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = "search"
  environment      = "prod"
  name             = "catalog-ingest"
  trusted_services = ["lambda.amazonaws.com"]

  inline_policies = {
    aoss-data-plane = module.search.data_plane_policy_json
  }
}

module "search" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/analytics/opensearch/serverless?ref=<version>"

  application = "search"
  environment = "prod"
  name        = "catalog"
  kms_key_arn = module.kms.arn

  tags = {
    DataClassification = "internal"
  }

  collection = {
    type        = "SEARCH"
    description = "Product catalog search"
  }

  collection_group = {
    description = "Product catalog search capacity"
    capacity = {
      min_indexing_ocu = 2
      max_indexing_ocu = 32
      min_search_ocu   = 2
      max_search_ocu   = 64
    }
  }

  network = {
    dashboards       = true
    vpc_endpoint_ids = [module.vpc.vpc_endpoint_ids["interface:aoss-data"]]
  }

  writer_arns = {
    ingest = module.ingest_role.arn
  }

  admin_arns = {
    operators = var.admin_role_arn
  }

  alarms = {
    create        = true
    sns_topic_arn = var.alarm_topic_arn
    disabled      = ["ingestion_latency"]
    thresholds = {
      search_latency = 500
    }
  }
}

output "endpoint" {
  value = module.search.endpoint
}

output "dashboard_endpoint" {
  value = module.search.dashboard_endpoint
}

output "alarm_arns" {
  value = module.search.alarm_arns
}
