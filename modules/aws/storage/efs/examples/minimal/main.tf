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
  description = "ARN of a customer managed symmetric key in us-east-1 whose policy lets EFS use it (statements KP1 and KP2 in the module README)."
  type        = string
}

variable "private_subnet_ids" {
  description = "Private subnet IDs, one per AZ, all in one VPC (for example network/vpc subnet_ids[\"private\"])."
  type        = list(string)
}

variable "mount_target_security_group_id" {
  description = "Caller-owned security group for the mount targets that allows inbound TCP 2049 from the clients. Not the VPC default group."
  type        = string
}

# Regional file system, Elastic throughput, IA after 30 days, native backups on, TLS-only policy.
module "efs" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/efs?ref=<version>"

  application = "orders"
  environment = "dev"
  name        = "shared"
  kms_key_arn = var.kms_key_arn

  network = {
    subnets            = { for index, id in var.private_subnet_ids : "az${index}" => id }
    security_group_ids = [var.mount_target_security_group_id]
  }
}

output "file_system_id" {
  description = "File system ID."
  value       = module.efs.id
}

output "dns_name" {
  description = "Mount with: sudo mount -t efs -o tls <id>:/ /mnt/efs (amazon-efs-utils)."
  value       = module.efs.dns_name
}
