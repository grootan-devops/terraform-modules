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
  alias  = "frankfurt"
  region = "eu-central-1"
}

module "kms_ireland" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "files"

  key_policy_statements = {
    partner = {
      principals = { AWS = ["arn:aws:iam::444455556666:role/reports"] }
      actions    = ["kms:Decrypt"]
      conditions = [{ test = "StringEquals", variable = "kms:ViaService", values = ["s3.eu-west-1.amazonaws.com"] }]
    }
  }
}

module "kms_frankfurt" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"
  providers = { aws = aws.frankfurt }

  application = "shop"
  environment = "prod"
  name        = "files"

  key_policy_statements = {
    partner = {
      principals = { AWS = ["arn:aws:iam::444455556666:role/reports"] }
      actions    = ["kms:Decrypt"]
      conditions = [{ test = "StringEquals", variable = "kms:ViaService", values = ["s3.eu-central-1.amazonaws.com"] }]
    }
  }
}

module "bucket_ireland" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/standard?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "files"
  kms_key_arn = module.kms_ireland.arn

  replication = {
    frankfurt = {
      bucket_arn     = module.bucket_frankfurt.ready.arn
      kms_key_arn    = module.kms_frankfurt.arn
      delete_markers = true
      two_way        = true
      time_control   = true
    }
  }

  policy_statements = {
    MultiRegionAccessPoint = {
      actions    = ["s3:GetObject", "s3:GetObjectVersion", "s3:ListBucket"]
      principals = [{ type = "AWS", identifiers = ["*"] }]
      conditions = [{ test = "StringEquals", variable = "s3:DataAccessPointArn", values = [module.files.arn] }]
    }
  }
}

module "bucket_frankfurt" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/standard?ref=<version>"
  providers = { aws = aws.frankfurt }

  application = "shop"
  environment = "prod"
  name        = "files"
  kms_key_arn = module.kms_frankfurt.arn

  replication = {
    ireland = {
      bucket_arn     = module.bucket_ireland.ready.arn
      kms_key_arn    = module.kms_ireland.arn
      delete_markers = true
      two_way        = true
      time_control   = true
    }
  }

  policy_statements = {
    MultiRegionAccessPoint = {
      actions    = ["s3:GetObject", "s3:GetObjectVersion", "s3:ListBucket"]
      principals = [{ type = "AWS", identifiers = ["*"] }]
      conditions = [{ test = "StringEquals", variable = "s3:DataAccessPointArn", values = [module.files.arn] }]
    }
  }
}

module "app_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = "shop"
  environment      = "prod"
  name             = "app"
  trusted_services = ["ecs-tasks.amazonaws.com"]

  inline_policies = {
    use-files = { json = module.files.writer_policy_json }
  }
}

module "files" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/multi-region-access-point?ref=<version>"

  application       = "shop"
  environment       = "prod"
  name              = "files"
  access_point_name = "shop-prod-files-europe"
  failover_region   = "us-west-2"
  only_from_vpc_ids = ["vpc-0123456789abcdef0", "vpc-0123456789abcdef1"]

  buckets = {
    eu-west-1 = {
      name        = module.bucket_ireland.name
      account_id  = "111122223333"
      kms_key_arn = module.kms_ireland.arn
      active      = true
    }

    eu-central-1 = {
      name        = module.bucket_frankfurt.name
      account_id  = "111122223333"
      kms_key_arn = module.kms_frankfurt.arn
      active      = false
    }
  }

  allow = {
    partner = {
      principal_arns = ["arn:aws:iam::444455556666:role/reports"]
      access         = "read"
      prefix         = "reports/"
    }
  }
}
