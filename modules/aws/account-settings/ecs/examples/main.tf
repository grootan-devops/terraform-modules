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
  region = "eu-west-1"
}

provider "aws" {
  alias  = "workload"
  region = "us-west-2"

  assume_role {
    role_arn = "arn:aws:iam::444455556666:role/terraform"
  }
}

module "ecs_settings" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/account-settings/ecs?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "ecs"

  container_insights       = "enhanced"
  fargate_update_wait_days = 14
  fargate_update_windows   = true
  fargate_fips             = false
  ipv6_addresses           = true
  more_tasks_per_server    = true
  default_log_mode         = "non-blocking"
}

module "ecs_settings_workload" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/account-settings/ecs?ref=<version>"
  providers = { aws = aws.workload }

  application = "shop"
  environment = "prod"
  name        = "ecs"

  fargate_update_wait_days = 7
}
