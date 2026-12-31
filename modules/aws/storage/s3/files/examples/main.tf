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
  name        = "files"
  service_principals = {
    alarms = {
      service         = "cloudwatch.amazonaws.com"
      actions         = ["kms:GenerateDataKey", "kms:Decrypt"]
      source_accounts = ["111122223333"]
    }
  }
}

module "bucket" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/standard?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "files"
  kms_key_arn = module.kms.arn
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

  application             = "shop"
  environment             = "prod"
  name                    = "app"
  create_instance_profile = true

  inline_policies = {
    use-files = { json = module.files.writer_policy_json }
  }
}

module "report_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = "shop"
  environment      = "prod"
  name             = "reports"
  trusted_services = ["lambda.amazonaws.com"]
}

module "agent_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = "shop"
  environment      = "prod"
  name             = "agent"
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
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/files?ref=<version>"

  application         = "shop"
  environment         = "prod"
  name                = "files"
  tags                = { Team = "data" }
  bucket_arn          = module.bucket.ready.arn
  bucket_kms_key_arns = ["arn:aws:kms:eu-west-1:111122223333:key/1e5c4d8f-9a2b-4c3d-8e4f-6a7b8c9d0e1f"]
  prefix              = "data/"
  accept_large_bucket = false
  encryption          = "customer_key"
  kms_key_arn         = module.kms.arn
  subnets             = module.vpc.subnet_ids_by_zone["private"]
  security_group_ids  = [module.security_group.id]
  ip_type             = "ipv4"
  allow_outside_vpc   = true

  cache = {
    max_bytes   = 131072
    load_on     = "file"
    unused_days = 7
    folders = {
      "settings/" = { max_bytes = 1048576, load_on = "folder" }
      "archive/"  = { max_bytes = 0 }
    }
  }

  access_points = {
    app     = { path = "/app", uid = 1000, gid = 1000, permissions = "0750" }
    reports = { path = "/app/reports", uid = 1001, gid = 1000, secondary_gids = [1002] }
  }

  clients = {
    app     = { role_arns = [module.app_role.arn], access_points = ["app"] }
    reports = { role_arns = [module.report_role.arn], access_points = ["reports"], write = false }
  }

  blocked_role_arns = [module.agent_role.arn]

  sync_role = {
    managed_policy_arns      = []
    permissions_boundary_arn = "arn:aws:iam::111122223333:policy/platform-boundary"
  }

  alarms = {
    create        = true
    sns_topic_arn = module.alerts.arn
    disabled      = ["import_late"]
    thresholds    = { stored_bytes = 500000000000 }
  }
}
