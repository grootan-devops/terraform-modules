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

# Placeholders for resources created elsewhere: the key (security/kms), the network (VPC),
# the target group (ALB), the secret, the SNS topic (integration/sns) and the job role (IAM).
locals {
  kms_key_arn    = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
  vpc_id         = "vpc-0123456789abcdef0"
  subnet_ids     = ["subnet-0123456789abcdef0", "subnet-0fedcba9876543210"]
  alb_sg_id      = "sg-0123456789abcdef0"
  target_group   = "arn:aws:elasticloadbalancing:us-east-1:111122223333:targetgroup/shop-prod-api/0123456789abcdef"
  db_secret_arn  = "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop/prod/db-AbCdEf"
  alerts_topic   = "arn:aws:sns:us-east-1:111122223333:shop-prod-alerts"
  api_secret_kms = "arn:aws:kms:us-east-1:111122223333:key/9876fedc-ba98-7654-3210-abcdef123456"
}

module "ecs" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/compute/ecs?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "platform"
  kms_key_arn = local.kms_key_arn
  tags        = { Team = "platform" }

  cluster = {
    container_insights = "enhanced"
  }

  logging = {
    retention_in_days = 90
  }

  capacity = {
    fargate_spot = true
    default_strategy = [
      { provider = "FARGATE", weight = 1, base = 2 },
      { provider = "FARGATE_SPOT", weight = 3 },
    ]
  }

  services = {
    api = {
      task = {
        cpu                   = 1024
        memory                = 2048
        architecture          = "ARM64"
        ephemeral_storage_gib = 30
        containers = {
          app = {
            image                    = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/api:2.0.0"
            ports                    = [8080]
            environment              = { LOG_LEVEL = "info" }
            secrets                  = { DB_PASSWORD = local.db_secret_arn }
            readonly_root_filesystem = false
          }
        }
      }
      desired_count = 3
      network = {
        vpc_id     = local.vpc_id
        subnet_ids = local.subnet_ids
        ingress = [{
          port                         = 8080
          referenced_security_group_id = local.alb_sg_id
          description                  = "From the ALB"
        }]
        egress = [{
          port        = 443
          cidr_ipv4   = "0.0.0.0/0"
          description = "HTTPS to AWS APIs"
        }]
      }
      load_balancers = [{
        target_group_arn = local.target_group
        container_name   = "app"
        container_port   = 8080
      }]
      health_check_grace_period_seconds = 60
      exec                              = true
      secret_kms_key_arns               = [local.api_secret_kms]
    }
  }

  alarms = {
    create        = true
    sns_topic_arn = local.alerts_topic
  }
}

output "service_arns" {
  value = module.ecs.service_arns
}

output "task_role_arns" {
  value = module.ecs.task_role_arns
}
