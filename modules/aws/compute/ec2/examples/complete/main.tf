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

data "aws_caller_identity" "current" {}

data "aws_partition" "current" {}

variable "vpc_id" {
  description = "VPC ID, for example network/vpc output id."
  type        = string
}

variable "private_subnet_ids" {
  description = "Private subnets in three AZs, for example network/vpc output subnet_ids[\"private\"]."
  type        = list(string)
}

variable "vpc_cidr" {
  description = "VPC IPv4 CIDR, for the egress rule to the VPC endpoints."
  type        = string
  default     = "10.0.0.0/16"
}

variable "target_group_arn" {
  description = "Target group of the load balancer in front of the fleet (network/alb), same account, Region and VPC."
  type        = string
}

variable "alb_security_group_id" {
  description = "Security group of the load balancer; the instances accept traffic on 8080 from it only."
  type        = string
}

variable "sns_topic_arn" {
  description = "SNS topic for alarm notifications (integration/sns)."
  type        = string
}

variable "dr_vault_arn" {
  description = "Backup vault in another Region that receives a copy of each recovery point."
  type        = string
}

locals {
  # The Auto Scaling service-linked role launches the instances and needs the key (KP1, KP2). It must
  # exist before the key policy names it: create it in the account foundation stack first.
  autoscaling_service_linked_role_arn = "arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:role/aws-service-role/autoscaling.amazonaws.com/AWSServiceRoleForAutoScaling"
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  providers = {
    aws         = aws
    aws.replica = aws
  }

  application = "orders"
  environment = "prod"
  name        = "web-ebs"

  # KP1: encrypt, decrypt, re-encrypt, data keys, describe. KP2: CreateGrant with GrantIsForAWSResource.
  key_user_arns   = { asg_slr = local.autoscaling_service_linked_role_arn }
  grant_user_arns = { asg_slr = local.autoscaling_service_linked_role_arn }
}

# Three AZs, two instance types with a 30 percent Spot share above two On-Demand instances, load
# balancer traffic, a gp3 data volume, alarms to SNS, backup with a cross-Region copy.
module "ec2" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/compute/ec2?ref=<version>"

  application = "orders"
  environment = "prod"
  name        = "web"
  kms_key_arn = module.kms.arn
  tags        = { Team = "storefront" }

  network = {
    vpc_id     = var.vpc_id
    subnet_ids = var.private_subnet_ids
  }

  image = {
    ssm_parameter_name = "/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64"
  }

  instance = {
    types     = ["m7i.large", "m6i.large"]
    user_data = "#!/bin/bash\ndnf install -y nginx\nsystemctl enable --now nginx\n"
  }

  root_volume = { size = 30, type = "gp3" }

  data_volumes = {
    data = { device_name = "/dev/sdf", size = 100, type = "gp3", throughput = 250 }
  }

  security_group = {
    ingress = {
      alb = { ip_protocol = "tcp", from_port = 8080, to_port = 8080, referenced_security_group_id = var.alb_security_group_id, description = "From the load balancer" }
    }
    egress = {
      https = { ip_protocol = "tcp", from_port = 443, to_port = 443, cidr_ipv4 = var.vpc_cidr, description = "HTTPS to VPC endpoints" }
    }
  }

  group = {
    min_size                = 3
    max_size                = 9
    default_instance_warmup = 120
  }

  purchase = {
    on_demand_base_capacity         = 2
    on_demand_percentage_above_base = 70
    spot_allocation_strategy        = "price-capacity-optimized"
  }

  target_group_arns = { web = var.target_group_arn }

  instance_refresh = {
    min_healthy_percentage = 90
    max_healthy_percentage = 120
    instance_warmup        = 120
  }

  backup = {
    retention_days    = 35
    copy_to_vault_arn = var.dr_vault_arn
  }

  alarms = {
    create        = true
    sns_topic_arn = var.sns_topic_arn
    thresholds    = { cpu_high = 80 }
  }
}

output "autoscaling_group_name" {
  description = "Auto Scaling group name, for management/auto-scaling policies."
  value       = module.ec2.autoscaling_group_name
}

output "launch_template_id" {
  description = "Launch template ID."
  value       = module.ec2.launch_template_id
}

output "security_group_id" {
  description = "Instance security group ID."
  value       = module.ec2.security_group_id
}

output "alarm_arns" {
  description = "Alarm key to ARN."
  value       = module.ec2.alarm_arns
}
