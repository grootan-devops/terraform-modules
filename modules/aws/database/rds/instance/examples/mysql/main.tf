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

module "blog_database" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/rds/instance?ref=<version>"

  application           = "shop"
  environment           = "dev"
  name                  = "blog-and-all-pages-of-the-marketing-team-and-its-partners"
  instance_name         = "shop-dev-blog"
  engine                = "mysql"
  engine_version        = "8.4"
  instance_class        = "db.t4g.medium"
  port                  = 3307
  multi_az              = false
  availability_zone     = "us-east-1a"
  subnet_ids            = ["subnet-0a1b2c3d4e5f60021", "subnet-0a1b2c3d4e5f60022"]
  security_group_ids    = ["sg-0a1b2c3d4e5f60021"]
  encryption            = "aws_key"
  ca_certificate        = "rds-ca-ecc384-g1"
  enhanced_monitoring   = { interval_seconds = 60 }
  role                  = { arn = "arn:aws:iam::111122223333:role/rds-monitoring" }
  backup_retention_days = 3

  master_user = {
    name              = "dbadmin"
    secret_arn        = "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop-dev-blog-db-AbCdEf"
    secret_version_id = "11111111-1111-4111-8111-111111111111"
  }

  storage = {
    size_gb              = 1000
    max_size_gb          = 0
    type                 = "io2"
    iops                 = 3000
    dedicated_log_volume = true
  }

  logs = {
    create               = true
    types                = ["error", "slowquery", "audit"]
    audit_events         = ["CONNECT", "QUERY_DDL"]
    audit_excluded_users = ["rdsadmin", "monitoring"]
  }
}
