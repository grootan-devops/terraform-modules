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

variable "vpc_id" {
  description = "VPC of the private subnets (for example network/vpc id)."
  type        = string
}

variable "private_subnet_ids" {
  description = "Private subnet IDs, one per AZ, all in vpc_id (for example network/vpc subnet_ids[\"private\"])."
  type        = list(string)
}

variable "client_security_group_id" {
  description = "Security group of the compute that mounts the file system (ECS tasks, Lambda, EC2)."
  type        = string
}

variable "app_role_arn" {
  description = "IAM role of the application that reads and writes /data through the app access point."
  type        = string
}

variable "reporting_role_arn" {
  description = "IAM role of the reporting job that only reads the file system."
  type        = string
}

variable "deployer_role_arn" {
  description = "IAM role that runs Terraform. It needs kms:CreateGrant and the key-user actions on the key (KP1 in the module README)."
  type        = string
}

variable "alarm_topic_arn" {
  description = "SNS topic ARN that receives alarm notifications."
  type        = string
}

data "aws_caller_identity" "current" {}

# KP1: the deployer is a key user and may create grants for AWS resources.
# KP2: the EFS service principal, scoped to this account.
module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  providers = {
    aws         = aws
    aws.replica = aws
  }

  application = "orders"
  environment = "prod"
  name        = "files"

  key_user_arns   = { deployer = var.deployer_role_arn }
  grant_user_arns = { deployer = var.deployer_role_arn }

  service_principals = {
    efs = {
      service         = "elasticfilesystem.amazonaws.com"
      actions         = ["kms:Decrypt", "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey", "kms:CreateGrant"]
      source_accounts = [data.aws_caller_identity.current.account_id]
    }
  }
}

# The caller owns the mount target group: NFS (TCP 2049) from the client group only.
resource "aws_security_group" "efs" {
  name        = "orders-prod-files-efs"
  description = "EFS mount targets of orders-prod-files: NFS from the application tier only"
  vpc_id      = var.vpc_id

  tags = {
    Name = "orders-prod-files-efs"
  }
}

resource "aws_vpc_security_group_ingress_rule" "nfs" {
  security_group_id            = aws_security_group.efs.id
  description                  = "NFS over TLS from the application tier"
  ip_protocol                  = "tcp"
  from_port                    = 2049
  to_port                      = 2049
  referenced_security_group_id = var.client_security_group_id
}

module "efs" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/efs?ref=<version>"

  application = "orders"
  environment = "prod"
  name        = "files"
  kms_key_arn = module.kms.arn

  tags = {
    CostCentre = "platform"
  }

  network = {
    subnets            = { for index, id in var.private_subnet_ids : "az${index}" => id }
    security_group_ids = [aws_security_group.efs.id]
  }

  throughput = { mode = "elastic" }

  lifecycle_policy = {
    transition_to_ia      = "AFTER_30_DAYS"
    transition_to_archive = "AFTER_180_DAYS"
  }

  access_points = {
    app = {
      posix_user = { uid = 1000, gid = 1000 }
      root_directory = {
        path          = "/data"
        creation_info = { owner_uid = 1000, owner_gid = 1000, permissions = "0750" }
      }
    }
  }

  client_role_arns = {
    app       = { arn = var.app_role_arn, access = "write", access_point_key = "app" }
    reporting = { arn = var.reporting_role_arn }
  }

  alarms = {
    create        = true
    sns_topic_arn = var.alarm_topic_arn
    thresholds    = { percent_io_limit = 80 }
  }
}

output "file_system_arn" {
  description = "File system ARN."
  value       = module.efs.arn
}

output "dns_name" {
  description = "File system DNS name."
  value       = module.efs.dns_name
}

output "access_point_arns" {
  description = "Access point ARNs by key. Mount with: sudo mount -t efs -o tls,iam,accesspoint=<id> <fs-id>:/ /mnt/data"
  value       = module.efs.access_point_arns
}

output "alarm_arns" {
  description = "Alarm ARNs by key."
  value       = module.efs.alarm_arns
}
