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
  description = "ARN of a customer managed symmetric key in us-east-1 whose policy lets the Auto Scaling service-linked role use it (statements KP1 and KP2 in the module README)."
  type        = string
}

variable "vpc_id" {
  description = "VPC ID, for example network/vpc output id."
  type        = string
}

variable "private_subnet_ids" {
  description = "Private subnets in at least two AZs, for example network/vpc output subnet_ids[\"private\"]."
  type        = list(string)
}

# Two t3.micro instances over the private subnets, IMDSv2 only, encrypted root volume, no public IP,
# SSM Session Manager access, daily EBS backup kept 35 days. The one egress rule lets the SSM agent
# reach the VPC interface endpoints (or a NAT gateway inside the VPC CIDR).
module "ec2" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/compute/ec2?ref=<version>"

  application = "orders"
  environment = "dev"
  name        = "web"
  kms_key_arn = var.kms_key_arn

  network = {
    vpc_id     = var.vpc_id
    subnet_ids = var.private_subnet_ids
  }

  image = {
    ssm_parameter_name = "/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64"
  }

  security_group = {
    egress = {
      https = { ip_protocol = "tcp", from_port = 443, to_port = 443, cidr_ipv4 = "10.0.0.0/16", description = "HTTPS to VPC endpoints" }
    }
  }
}

output "autoscaling_group_name" {
  description = "Auto Scaling group name."
  value       = module.ec2.autoscaling_group_name
}

output "role_arn" {
  description = "Instance role ARN."
  value       = module.ec2.role_arn
}
