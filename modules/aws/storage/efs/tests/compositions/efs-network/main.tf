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
  description = "IAM role that runs Terraform (KP1: key user plus grants for AWS resources)."
  type        = string
  default     = "arn:aws:iam::111122223333:role/terraform"
}

data "aws_caller_identity" "current" {}

locals {
  application = "orders"
  environment = "dev"

  # KP2 from the EFS module README: the EFS service principal, scoped to this account.
  kms_service_principals = {
    efs = {
      service         = "elasticfilesystem.amazonaws.com"
      actions         = ["kms:Decrypt", "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey", "kms:CreateGrant"]
      source_accounts = [data.aws_caller_identity.current.account_id]
    }
  }

  # The storage/backup selection covers the file system (the EFS native policy is off).
  backup_selection_resources = [module.efs.arn]
}

module "kms" {
  source = "../../../../../security/kms"

  providers = {
    aws         = aws
    aws.replica = aws
  }

  application = local.application
  environment = local.environment
  name        = "files"

  key_user_arns      = { deployer = var.deployer_role_arn }
  grant_user_arns    = { deployer = var.deployer_role_arn }
  service_principals = local.kms_service_principals
}

module "vpc" {
  source = "../../../../../network/vpc"

  application = local.application
  environment = local.environment
  name        = "core"
  kms_key_arn = module.kms.arn
  cidr_block  = "10.0.0.0/16"

  subnets = {
    private = { cidrs = ["10.0.16.0/20", "10.0.32.0/20", "10.0.48.0/20"] }
  }

  nat     = { mode = "none" }
  logging = { create = false }
}

resource "aws_security_group" "efs" {
  name        = "orders-dev-files-efs"
  description = "EFS mount targets of orders-dev-files: NFS from the VPC"
  vpc_id      = module.vpc.id
}

resource "aws_vpc_security_group_ingress_rule" "nfs" {
  security_group_id = aws_security_group.efs.id
  description       = "NFS from the VPC"
  ip_protocol       = "tcp"
  from_port         = 2049
  to_port           = 2049
  cidr_ipv4         = "10.0.0.0/16"
}

# The subnet IDs are unknown until the VPC exists; only the list length must be known for the keys.
module "efs" {
  source = "../../.."

  application = local.application
  environment = local.environment
  name        = "files"
  kms_key_arn = module.kms.arn

  network = {
    subnets            = { for index, id in module.vpc.subnet_ids["private"] : "az${index}" => id }
    security_group_ids = [aws_security_group.efs.id]
  }

  # One backup stream: storage/backup below, encrypted with the caller's key.
  backup = { enabled = false }
}

module "backup" {
  source = "../../../../backup"

  application = local.application
  environment = local.environment
  name        = "files"
  kms_key_arn = module.kms.arn

  selections = {
    efs = { resources = local.backup_selection_resources }
  }
}

output "kms_key_arn" {
  description = "Key created by security/kms."
  value       = module.kms.arn
}

output "kms_service_principals" {
  description = "Service principal statements passed to security/kms."
  value       = local.kms_service_principals
}

output "private_subnet_ids" {
  description = "VPC private subnet IDs (unknown at plan)."
  value       = module.vpc.subnet_ids["private"]
}

output "efs" {
  description = "EFS module outputs the composition checks."
  value = {
    arn              = module.efs.arn
    kms_key_arn      = module.efs.kms_key_arn
    mount_target_ids = module.efs.mount_target_ids
  }
}

output "backup_selection_resources" {
  description = "Resources the storage/backup selection covers."
  value       = local.backup_selection_resources
}
