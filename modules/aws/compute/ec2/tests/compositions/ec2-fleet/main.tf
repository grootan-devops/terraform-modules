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

data "aws_caller_identity" "current" {}

data "aws_partition" "current" {}

locals {
  application = "orders"
  environment = "dev"
  name        = "web"

  autoscaling_service_linked_role_arn = "arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:role/aws-service-role/autoscaling.amazonaws.com/AWSServiceRoleForAutoScaling"

  target_group_arn = "arn:aws:elasticloadbalancing:us-east-1:111122223333:targetgroup/orders-dev-web/0123456789abcdef"
}

module "kms" {
  source = "../../../../../security/kms"

  application = local.application
  environment = local.environment
  name        = "web-ebs"

  key_user_arns   = { asg_slr = local.autoscaling_service_linked_role_arn }
  grant_user_arns = { asg_slr = local.autoscaling_service_linked_role_arn }
}

module "vpc" {
  source = "../../../../../network/vpc"

  application = local.application
  environment = local.environment
  name        = "core"
  kms_key_arn = module.kms.arn
  cidr_block  = "10.0.0.0/16"

  subnets = {
    public  = { type = "public", cidr_blocks = { "us-east-1a" = "10.0.0.0/24", "us-east-1b" = "10.0.1.0/24", "us-east-1c" = "10.0.2.0/24" } }
    private = { type = "private", cidr_blocks = { "us-east-1a" = "10.0.16.0/20", "us-east-1b" = "10.0.32.0/20", "us-east-1c" = "10.0.48.0/20" } }
  }
}

module "ec2" {
  source = "../../.."

  application        = local.application
  environment        = local.environment
  name               = local.name
  instance_type      = "m7i.large"
  security_group_ids = ["sg-0aaaaaaaaaaaaaaa0"]
  target_group_arns  = { web = local.target_group_arn }
  kms_key_arn        = module.kms.arn
  group              = { subnet_ids = module.vpc.subnet_ids["private"] }

  alarms = {
    create        = true
    sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:ops-alerts"
  }
}

output "kms_key_arn" {
  description = "Key created by security/kms."
  value       = module.kms.arn
}

output "key_user_arns" {
  description = "Principals the key policy names as key users and grant users."
  value       = [local.autoscaling_service_linked_role_arn]
}

output "private_subnet_ids" {
  description = "Subnets network/vpc hands to the EC2 module."
  value       = module.vpc.subnet_ids["private"]
}

output "ec2" {
  description = "Outputs of the EC2 module that the composition checks."
  value = {
    id                 = module.ec2.id
    launch_template_id = module.ec2.launch_template_id
    role_arn           = module.ec2.role_arn
    alarm_arns         = module.ec2.alarm_arns
  }
}
