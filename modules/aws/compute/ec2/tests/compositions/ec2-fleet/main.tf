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

provider "aws" {
  alias  = "replica"
  region = "us-east-1"
}

data "aws_caller_identity" "current" {}

data "aws_partition" "current" {}

locals {
  application = "orders"
  environment = "dev"
  name        = "web"

  # KP1 and KP2 name the Auto Scaling service-linked role, not the instance role: the key does not
  # depend on anything the EC2 module creates, so there is no cycle and no same-apply principal risk.
  autoscaling_service_linked_role_arn = "arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:role/aws-service-role/autoscaling.amazonaws.com/AWSServiceRoleForAutoScaling"

  # network/alb is not built yet; a literal target group stands in for it.
  target_group_arn      = "arn:aws:elasticloadbalancing:us-east-1:111122223333:targetgroup/orders-dev-web/0123456789abcdef"
  alb_security_group_id = "sg-0cccccccccccccc01"
}

module "kms" {
  source = "../../../../../security/kms"

  providers = {
    aws         = aws
    aws.replica = aws.replica
  }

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
    public  = { cidrs = ["10.0.0.0/24", "10.0.1.0/24", "10.0.2.0/24"] }
    private = { cidrs = ["10.0.16.0/20", "10.0.32.0/20", "10.0.48.0/20"] }
  }
}

module "ec2" {
  source = "../../.."

  application = local.application
  environment = local.environment
  name        = local.name
  kms_key_arn = module.kms.arn

  network = {
    vpc_id     = module.vpc.id
    subnet_ids = module.vpc.subnet_ids["private"]
  }

  image = {
    ssm_parameter_name = "/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64"
  }

  security_group = {
    ingress = {
      alb = { ip_protocol = "tcp", from_port = 8080, to_port = 8080, referenced_security_group_id = local.alb_security_group_id }
    }
    egress = {
      https = { ip_protocol = "tcp", from_port = 443, to_port = 443, cidr_ipv4 = "10.0.0.0/16" }
    }
  }

  target_group_arns = { web = local.target_group_arn }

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
  description = "EC2 module outputs the composition checks."
  value = {
    name                   = module.ec2.name
    autoscaling_group_name = module.ec2.autoscaling_group_name
    launch_template_id     = module.ec2.launch_template_id
    kms_key_arn            = module.ec2.kms_key_arn
    role_arn               = module.ec2.role_arn
    security_group_id      = module.ec2.security_group_id
    alarm_arns             = module.ec2.alarm_arns
    backup_tag             = module.ec2.backup_tag
    backup_plan_arn        = module.ec2.backup_plan_arn
  }
}
