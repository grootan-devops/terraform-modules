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
  name        = "cache"
  service_principals = {
    alarms = {
      service         = "cloudwatch.amazonaws.com"
      actions         = ["kms:GenerateDataKey", "kms:Decrypt"]
      source_accounts = ["111122223333"]
    }
    inventory = {
      service         = "s3express.amazonaws.com"
      actions         = ["kms:GenerateDataKey"]
      source_accounts = ["111122223333"]
    }
  }
}

module "vpc" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "cache"
  cidr_block  = "10.0.0.0/16"
  encryption  = "aws_key"

  subnets = {
    private = {
      type        = "private"
      cidr_blocks = { "eu-west-1a" = "10.0.10.0/24", "eu-west-1b" = "10.0.11.0/24" }
    }
  }
}

module "reports" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/standard?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "reports"
  kms_key_arn = module.kms.arn

  policy_statements = {
    ExpressInventory = {
      actions           = ["s3:PutObject"]
      resource_suffixes = ["/express/*"]
      principals        = [{ type = "Service", identifiers = ["s3express.amazonaws.com"] }]
      conditions = [
        { test = "StringEquals", variable = "aws:SourceAccount", values = ["111122223333"] },
        { test = "ArnLike", variable = "aws:SourceArn", values = ["arn:aws:s3express:eu-west-1:111122223333:bucket/shop-prod-cache--euw1-az1--x-s3"] },
      ]
    }
  }
}

module "trainer_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application             = "shop"
  environment             = "prod"
  name                    = "trainer"
  create_instance_profile = true

  inline_policies = {
    use-cache = { json = module.cache.writer_policy_json }
  }
}

module "reader_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = "shop"
  environment      = "prod"
  name             = "features"
  trusted_services = ["ecs-tasks.amazonaws.com"]

  # The access point lets this role into its folders. The files are encrypted with the key.
  inline_policies = {
    use-key = {
      statements = { UseKey = { actions = ["kms:Decrypt", "kms:GenerateDataKey"], resources = [module.kms.arn] } }
    }
  }
}

module "alerts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "cache"
  kms_key_arn = module.kms.arn
  publishers  = { alarms = "arn:aws:cloudwatch:eu-west-1:111122223333:alarm:*" }
}

module "cache" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/express?ref=<version>"

  application     = "shop"
  environment     = "prod"
  name            = "cache"
  tags            = { Team = "data" }
  bucket_name     = "shop-prod-cache"
  zone_id         = "euw1-az1"
  local_zone      = false
  force_destroy   = false
  encryption      = "customer_key"
  kms_key_arn     = module.kms.arn
  min_tls_version = "1.3"

  allow = {
    partner = { principal_arns = ["arn:aws:iam::444455556666:role/partner"], access = "read" }
  }

  access_points = {
    features = {
      vpc         = { id = module.vpc.id }
      prefixes    = ["features/*"]
      permissions = ["GetObject", "ListBucket"]
      allow = {
        features = { principal_arns = [module.reader_role.arn], access = "read" }
      }
    }
  }

  retention = { delete_after_days = 30, abort_uploads_after_days = 1 }

  lifecycle_rules = {
    scratch = { prefix = "scratch/", delete_after_days = 1 }
    big     = { prefix = "models/", larger_than_bytes = 1073741824, delete_after_days = 7 }
  }

  inventories = {
    weekly = {
      frequency = "Weekly"
      format    = "Parquet"
      fields    = ["Size", "LastModifiedDate"]
      bucket    = { arn = module.reports.arn, prefix = "express", kms_key = { arn = module.kms.arn } }
    }
  }

  alarms = {
    create        = true
    sns_topic_arn = module.alerts.arn
    disabled      = ["client_errors"]
    thresholds    = { first_byte_latency = 20, bucket_size = 500 }
  }
}
