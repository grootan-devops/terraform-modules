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

module "files_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = "shop"
  environment      = "prod"
  name             = "erp-files"
  description      = "Lets the ERP database read and write files in its bucket."
  trusted_services = ["rds.amazonaws.com"]

  trust_conditions = {
    "rds.amazonaws.com" = {
      source_accounts = ["111122223333"]
      source_arns     = ["arn:aws:rds:us-east-1:111122223333:db:shop-prod-erp"]
    }
  }

  inline_policies = {
    files = {
      json = jsonencode({
        Version = "2012-10-17"
        Statement = [
          { Sid = "ListBucket", Effect = "Allow", Action = "s3:ListBucket", Resource = "arn:aws:s3:::shop-prod-erp-files" },
          { Sid = "UseFiles", Effect = "Allow", Action = ["s3:GetObject", "s3:PutObject", "s3:AbortMultipartUpload", "s3:ListMultipartUploadParts"], Resource = "arn:aws:s3:::shop-prod-erp-files/*" },
        ]
      })
    }
  }
}

module "erp_database" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/rds/instance?ref=<version>"

  application        = "shop"
  environment        = "prod"
  name               = "erp"
  engine             = "oracle-se2-cdb"
  engine_version     = "19"
  license_model      = "license-included"
  instance_class     = "db.r7i.xlarge"
  database_name      = "ERP"
  subnet_ids         = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"]
  security_group_ids = ["sg-0a1b2c3d4e5f60001"]
  kms_key_arn        = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
  storage            = { size_gb = 200 }
  logs               = { create = true, types = ["alert", "listener"] }
  associated_roles   = { S3_INTEGRATION = module.files_role.arn }

  master_user = {
    name       = "erpadmin"
    secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop-prod-erp-db-AbCdEf"
  }

  options = {
    S3_INTEGRATION = {}
    Timezone       = { settings = { TIME_ZONE = "Europe/Berlin" } }
  }

  oracle = {
    character_set = "AL32UTF8"
    multi_tenant  = true

    tenant_databases = {
      reports = {
        name = "REPORTS"

        master_user = {
          name       = "reportsadmin"
          secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop-prod-reports-db-AbCdEf"
        }
      }
    }
  }
}
