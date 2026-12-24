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

module "backup_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = "shop"
  environment      = "prod"
  name             = "billing-backups"
  description      = "Lets the billing database read and write .bak files in its bucket."
  trusted_services = ["rds.amazonaws.com"]

  trust_conditions = {
    "rds.amazonaws.com" = {
      source_accounts = ["111122223333"]
      source_arns     = ["arn:aws:rds:us-east-1:111122223333:db:shop-prod-billing", "arn:aws:rds:us-east-1:111122223333:og:shop-prod-billing-*"]
    }
  }

  inline_policies = {
    backups = {
      json = jsonencode({
        Version = "2012-10-17"
        Statement = [
          { Sid = "FindBucket", Effect = "Allow", Action = ["s3:ListBucket", "s3:GetBucketLocation"], Resource = "arn:aws:s3:::shop-prod-billing-backups" },
          { Sid = "UseFiles", Effect = "Allow", Action = ["s3:GetObjectAttributes", "s3:GetObject", "s3:PutObject", "s3:ListMultipartUploadParts", "s3:AbortMultipartUpload"], Resource = "arn:aws:s3:::shop-prod-billing-backups/*" },
        ]
      })
    }
  }
}

module "billing_database" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/rds/instance?ref=<version>"

  application        = "shop"
  environment        = "prod"
  name               = "billing"
  engine             = "sqlserver-se"
  engine_version     = "16.00"
  license_model      = "license-included"
  instance_class     = "db.r7i.xlarge"
  subnet_ids         = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"]
  security_group_ids = ["sg-0a1b2c3d4e5f60001"]
  kms_key_arn        = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
  storage            = { size_gb = 200, iops = 6000, throughput = 250 }
  logs               = { create = true, types = ["error", "agent"] }
  parameters         = { "max degree of parallelism" = "4" }

  master_user = {
    name       = "billingadmin"
    secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop-prod-billing-db-AbCdEf"
  }

  domain = {
    directory_id = "d-1234567890"
    role_arn     = "arn:aws:iam::111122223333:role/shop-prod-rds-directory"
  }

  options = {
    SQLSERVER_BACKUP_RESTORE = { settings = { IAM_ROLE_ARN = module.backup_role.arn } }
    SQLSERVER_AUDIT          = { settings = { PUBLISH_TO_CLOUDWATCH = "true" } }
  }

  sql_server = {
    collation = "Latin1_General_CI_AS"
    time_zone = "W. Europe Standard Time"
  }
}
