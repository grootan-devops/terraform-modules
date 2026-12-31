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

module "vpc" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "documents"
  cidr_block  = "10.0.0.0/16"
  encryption  = "aws_key"

  subnets = {
    data = {
      type        = "isolated"
      cidr_blocks = { "eu-west-1a" = "10.0.0.0/24", "eu-west-1b" = "10.0.1.0/24", "eu-west-1c" = "10.0.2.0/24" }
    }
  }
}

module "vpc_spare" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc?ref=<version>"
  providers = { aws = aws.spare }

  application = "shop"
  environment = "prod"
  name        = "documents-spare"
  cidr_block  = "10.1.0.0/16"
  encryption  = "aws_key"

  subnets = {
    data = {
      type        = "isolated"
      cidr_blocks = { "eu-central-1a" = "10.1.0.0/24", "eu-central-1b" = "10.1.1.0/24", "eu-central-1c" = "10.1.2.0/24" }
    }
  }
}

module "security_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "documents"
  vpc_id      = module.vpc.id

  ingress = {
    apps = { cidr_ipv4 = "10.0.0.0/16", from_port = 27017, to_port = 27017, description = "MongoDB from the VPC" }
  }
}

module "security_group_spare" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"
  providers = { aws = aws.spare }

  application = "shop"
  environment = "prod"
  name        = "documents"
  vpc_id      = module.vpc_spare.id

  ingress = {
    apps = { cidr_ipv4 = "10.1.0.0/16", from_port = 27017, to_port = 27017, description = "MongoDB from the VPC" }
  }
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "documents"
  service_principals = {
    alarms = {
      service         = "cloudwatch.amazonaws.com"
      actions         = ["kms:GenerateDataKey", "kms:Decrypt"]
      source_accounts = ["111122223333"]
    }

    events = {
      service            = "events.rds.amazonaws.com"
      actions            = ["kms:GenerateDataKey", "kms:Decrypt"]
      encryption_context = { "aws:sns:topicArn" = "arn:aws:sns:eu-west-1:111122223333:shop-prod-documents-alerts" }
    }
  }

  key_policy_statements = {
    logs = {
      principals = { Service = ["logs.eu-west-1.amazonaws.com"] }
      actions    = ["kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey", "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey"]
      conditions = [{ test = "ArnLike", variable = "kms:EncryptionContext:aws:logs:arn", values = ["arn:aws:logs:eu-west-1:111122223333:log-group:/aws/docdb/shop-prod-documents/*"] }]
    }
  }
}

module "kms_spare" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"
  providers = { aws = aws.spare }

  application = "shop"
  environment = "prod"
  name        = "documents-spare"

}

module "secret" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/secrets-manager?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "documents"
  kms_key_arn = module.kms.arn
}

module "alerts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "documents-alerts"
  kms_key_arn = module.kms.arn

  policy_statements = {
    AlarmsAndEvents = {
      actions            = ["SNS:Publish"]
      service_principals = ["cloudwatch.amazonaws.com", "events.rds.amazonaws.com"]
      conditions         = [{ test = "StringEquals", variable = "aws:SourceAccount", values = ["111122223333"] }]
    }
  }
}

module "documents" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/documentdb?ref=<version>"

  application        = "shop"
  environment        = "prod"
  name               = "documents"
  cluster_name       = "shop-prod-documents"
  tags               = { Team = "shop" }
  engine_version     = "8.0.3"
  updates            = { immediately = false, allow_major = false }
  instance_class     = "db.r8g.large"
  subnet_ids         = module.vpc.subnet_ids["data"]
  security_group_ids = [module.security_group.id]
  port               = 27017
  ip_type            = "ipv4"
  minimum_tls        = "1.2"
  ca_certificate     = "rds-ca-rsa2048-g1"
  encryption         = "customer_key"
  kms_key_arn        = module.kms.arn
  master_user        = { name = "root1", secret_arn = module.secret.arn }

  instances = {
    a       = { promotion_tier = 0 }
    b       = { promotion_tier = 1 }
    reports = { instance_class = "db.r8g.xlarge", promotion_tier = 15 }
  }

  io_optimized          = true
  backup_retention_days = 14
  backup_window         = "01:00-02:00"
  maintenance_window    = "sun:03:00-sun:04:00"
  deletion_protection   = true
  final_snapshot        = true
  performance_insights  = true
  snapshots             = ["before-launch"]
  parameters            = { change_stream_log_retention_duration = "86400" }

  global = { create = true }
  logs   = { create = true, audit_events = ["ddl", "dml_write"], slow_ms = 200 }
  alarms = { create = true, sns_topic_arn = module.alerts.arn, thresholds = { connections = 2500 } }
  alerts = { team = { sns_topic_arn = module.alerts.arn } }
}

module "documents_spare" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/documentdb?ref=<version>"
  providers = { aws = aws.spare }

  application        = "shop"
  environment        = "prod"
  name               = "documents"
  engine_version     = "8.0.3"
  instance_class     = "db.r8g.large"
  subnet_ids         = module.vpc_spare.subnet_ids["data"]
  security_group_ids = [module.security_group_spare.id]
  kms_key_arn        = module.kms_spare.arn
  instances          = { a = {} }

  global = { id = module.documents.global_id }
}

module "documents_test" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/documentdb?ref=<version>"

  application         = "shop"
  environment         = "dev"
  name                = "documents"
  engine_version      = "8.0.3"
  instance_class      = "db.serverless"
  serverless          = { min_capacity = 0.5, max_capacity = 4 }
  instances           = { a = {} }
  subnet_ids          = module.vpc.subnet_ids["data"]
  security_group_ids  = [module.security_group.id]
  kms_key_arn         = module.kms.arn
  restore             = { source_cluster = module.documents.id, clone = true }
  deletion_protection = false
  final_snapshot      = false
}
