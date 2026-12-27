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

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "runner"

  service_principals = {
    logs = {
      service            = "logs.eu-west-1.amazonaws.com"
      actions            = ["kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey", "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey"]
      encryption_context = { "aws:logs:arn" = "arn:aws:logs:eu-west-1:111122223333:log-group:/aws/lambda-microvms/shop-prod-runner" }
    }
  }
}

module "releases" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/standard?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "releases"
  kms_key_arn = module.kms.arn
}

module "vpc" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "runner"
  cidr_block  = "10.0.0.0/16"
  encryption  = "aws_key"

  subnets = {
    private = {
      type        = "private"
      cidr_blocks = { "eu-west-1a" = "10.0.10.0/24", "eu-west-1b" = "10.0.11.0/24" }
    }
  }
}

module "runner_security_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "runner"
  vpc_id      = module.vpc.id
  egress      = { database = { cidr_ipv4 = "10.0.10.0/23", from_port = 5432, to_port = 5432, description = "PostgreSQL" } }
}

module "runner" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/compute/lambda-microvm?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "runner"
  tags        = { Team = "platform" }
  description = "Runs the code of our customers"
  kms_key_arn = module.kms.arn

  code                  = { bucket = module.releases.ready.name, key = "runner/1.0.0.zip", kms_key_arn = module.kms.arn }
  base_image            = { name = "al2023-1" }
  environment_variables = { LOG_LEVEL = "info" }
  all_os_capabilities   = true
  ecr_repository_arns   = ["arn:aws:ecr:eu-west-1:111122223333:repository/shop/runner-base"]

  build_role = { managed_policy_arns = ["arn:aws:iam::aws:policy/AWSCodeArtifactReadOnlyAccess"] }

  execution_role = {
    inline_policies = {
      read-jobs = jsonencode({
        Version = "2012-10-17"
        Statement = [{
          Effect   = "Allow"
          Action   = ["dynamodb:GetItem"]
          Resource = "arn:aws:dynamodb:eu-west-1:111122223333:table/jobs"
        }]
      })
    }
  }

  permissions_boundary_arn = "arn:aws:iam::111122223333:policy/boundary"

  network = {
    subnet_ids         = module.vpc.subnet_ids["private"]
    security_group_ids = [module.runner_security_group.id]
  }

  logs = { create = true, retention_in_days = 30 }
}

module "runner_dev" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/compute/lambda-microvm?ref=<version>"

  application = "shop"
  environment = "dev"
  name        = "runner"
  code        = { bucket = module.releases.ready.name, key = "runner/1.0.0.zip", kms_key_arn = module.kms.arn }
  base_image  = { name = "al2023-1" }
  encryption  = "aws_key"
  logs        = { create = true }
}

module "app_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = "shop"
  environment      = "prod"
  name             = "runner-app"
  trusted_services = ["ecs-tasks.amazonaws.com"]
  inline_policies  = { run-microvms = { json = module.runner.runner_policy_json } }
}

output "app_settings" {
  value       = { MICROVM_RUN_PARAMETERS = module.runner.run_parameters }
  description = "Environment variable for the app that starts the MicroVMs."
}
