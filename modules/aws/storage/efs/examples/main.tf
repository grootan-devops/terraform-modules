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
  alias  = "spare"
  region = "eu-central-1"
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "files"
  service_principals = {
    alarms = {
      service         = "cloudwatch.amazonaws.com"
      actions         = ["kms:GenerateDataKey", "kms:Decrypt"]
      source_accounts = ["111122223333"]
    }
  }
}

module "kms_spare" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"
  providers = { aws = aws.spare }

  application = "shop"
  environment = "prod"
  name        = "files-spare"
}

module "vpc" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "files"
  cidr_block  = "10.0.0.0/16"
  encryption  = "aws_key"

  subnets = {
    private = {
      type        = "private"
      cidr_blocks = { "eu-west-1a" = "10.0.10.0/24", "eu-west-1b" = "10.0.11.0/24" }
    }
  }
}

module "security_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "files"
  vpc_id      = module.vpc.id

  ingress = {
    nfs = { cidr_ipv4 = "10.0.10.0/23", from_port = 2049, to_port = 2049, description = "NFS from the private subnets" }
  }
}

module "app_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = "shop"
  environment      = "prod"
  name             = "app"
  trusted_services = ["ecs-tasks.amazonaws.com"]
}

module "report_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = "shop"
  environment      = "prod"
  name             = "reports"
  trusted_services = ["lambda.amazonaws.com"]
}

module "alerts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "files"
  kms_key_arn = module.kms.arn
  publishers  = { alarms = "arn:aws:cloudwatch:eu-west-1:111122223333:alarm:*" }
}

module "files" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/efs?ref=<version>"

  application        = "shop"
  environment        = "prod"
  name               = "files"
  tags               = { Team = "shop" }
  kms_key_arn        = module.kms.arn
  subnets            = module.vpc.subnet_ids_by_zone["private"]
  security_group_ids = [module.security_group.id]
  move_unused_files  = { after_days = 30, archive_after_days = 90, back_on_access = true }
  automatic_backup   = true
  ip_type            = "ipv4"
  fixed_ips          = { "eu-west-1a" = { ipv4 = "10.0.10.10" }, "eu-west-1b" = { ipv4 = "10.0.11.10" } }

  access_points = {
    app     = { path = "/app", uid = 1000, gid = 1000, permissions = "0750" }
    reports = { path = "/app/reports", uid = 1001, gid = 1000 }
  }

  clients = {
    app     = { role_arns = [module.app_role.arn], access_point = "app" }
    reports = { role_arns = [module.report_role.arn], access_point = "reports", write = false }
  }

  replica = { region = "eu-central-1", kms_key_arn = module.kms_spare.arn }

  alarms = { create = true, sns_topic_arn = module.alerts.arn, thresholds = { stored_bytes = 500000000000 } }
}

module "cache" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/efs?ref=<version>"

  application        = "shop"
  environment        = "prod"
  name               = "cache"
  encryption         = "aws_key"
  one_zone           = "eu-west-1a"
  subnets            = { "eu-west-1a" = module.vpc.subnet_ids_by_zone["private"]["eu-west-1a"] }
  security_group_ids = [module.security_group.id]
  throughput         = { mode = "provisioned", mib_per_second = 20 }
  allow_root         = true
  automatic_backup   = false
}

module "archive_spare" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/efs?ref=<version>"
  providers = { aws = aws.spare }

  application            = "shop"
  environment            = "prod"
  name                   = "archive-spare"
  kms_key_arn            = module.kms_spare.arn
  subnets                = { "eu-central-1a" = "subnet-0123456789abcdef0", "eu-central-1b" = "subnet-0123456789abcdef1" }
  security_group_ids     = ["sg-0123456789abcdef0"]
  allow_becoming_replica = true
}

module "archive" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/efs?ref=<version>"

  application        = "shop"
  environment        = "prod"
  name               = "archive"
  kms_key_arn        = module.kms.arn
  subnets            = module.vpc.subnet_ids_by_zone["private"]
  security_group_ids = [module.security_group.id]
  replica            = { region = "eu-central-1", file_system_id = module.archive_spare.id }
}
