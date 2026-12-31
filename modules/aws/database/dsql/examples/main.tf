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
  region = local.region
}

provider "aws" {
  alias  = "ohio"
  region = "us-east-2"
}

locals {
  account_id = "111122223333"
  region     = "us-east-1"
  topic_arn  = "arn:aws:sns:${local.region}:${local.account_id}:shop-prod-database-alerts"

  key_actions = ["kms:Decrypt", "kms:DescribeKey", "kms:Encrypt", "kms:GenerateDataKey", "kms:ReEncryptFrom", "kms:ReEncryptTo"]
}

module "vpc" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "main"
  cidr_block  = "10.20.0.0/16"
  encryption  = "aws_key"
  subnets     = { app = { type = "isolated", cidr_blocks = { us-east-1a = "10.20.16.0/20", us-east-1b = "10.20.32.0/20" } } }
}

module "app_security_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "orders-app"
  description = "Functions of the orders app"
  vpc_id      = module.vpc.id
  egress      = { database = { security_group_id = module.database_security_group.id, from_port = 5432 } }
}

module "database_security_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "orders-database"
  description = "VPC endpoint of the orders database"
  vpc_id      = module.vpc.id
  ingress     = { app = { security_group_id = module.app_security_group.id, from_port = 5432 } }
}

module "vpc_endpoint" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc-endpoint?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "orders-database"
  vpc_id      = module.vpc.id
  subnet_ids  = module.vpc.subnet_ids["app"]

  endpoints = {
    orders = {
      service_name       = module.orders_database.vpc_endpoint_service_name
      security_group_ids = { database = module.database_security_group.id }
      private_dns        = { enabled = true }
    }
  }
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "orders-database"

  service_principals = {
    dsql = {
      service     = "dsql.amazonaws.com"
      actions     = local.key_actions
      source_arns = ["arn:aws:dsql:${local.region}:${local.account_id}:cluster/*"]
    }

    cloudwatch = {
      service            = "cloudwatch.amazonaws.com"
      actions            = ["kms:Decrypt", "kms:GenerateDataKey"]
      encryption_context = { "aws:sns:topicArn" = local.topic_arn }
    }

    events = {
      service            = "events.amazonaws.com"
      actions            = ["kms:Decrypt", "kms:GenerateDataKey"]
      encryption_context = { "aws:sns:topicArn" = local.topic_arn }
    }
  }
  key_policy_statements = {
    dsql-audit = {
      principals = { Service = ["dsql.amazonaws.com"] }
      actions    = ["kms:GenerateDataKey"]
      conditions = [{ test = "ArnLike", variable = "kms:EncryptionContext:SourceArn", values = ["arn:aws:logs:${local.region}:${local.account_id}:*"] }]
    }

    audit-delivery = {
      principals = { Service = ["delivery.logs.amazonaws.com"] }
      actions    = ["kms:Decrypt", "kms:GenerateDataKey"]
      conditions = [{ test = "ArnLike", variable = "kms:EncryptionContext:SourceArn", values = ["arn:aws:logs:${local.region}:${local.account_id}:*"] }]
    }
  }
}

module "kms_ohio" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  providers = { aws = aws.ohio }

  application = "shop"
  environment = "prod"
  name        = "orders-database"

  service_principals = {
    dsql = {
      service     = "dsql.amazonaws.com"
      actions     = local.key_actions
      source_arns = ["arn:aws:dsql:us-east-2:${local.account_id}:cluster/*"]
    }
  }
}

module "alerts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "database-alerts"
  kms_key_arn = module.kms.arn

  policy_statements = {
    AlarmsAndEvents = {
      actions            = ["SNS:Publish"]
      service_principals = ["cloudwatch.amazonaws.com", "events.amazonaws.com"]
      conditions         = [{ test = "StringEquals", variable = "aws:SourceAccount", values = [local.account_id] }]
    }
  }
}

module "orders_database" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/dsql?ref=<version>"

  application         = "shop"
  environment         = "prod"
  name                = "orders"
  tags                = { Team = "orders" }
  encryption          = "customer_key"
  kms_key_arn         = module.kms.arn
  deletion_protection = true
  witness_region      = "us-west-2"
  peer                = { arn = module.orders_database_ohio.arn }
  public_access       = false
  vpc_ids             = [module.vpc.id]

  policy_statements = {
    OnlyMigrationsAsAdmin = {
      effect     = "Deny"
      actions    = ["dsql:DbConnectAdmin"]
      principals = ["*"]
      conditions = [{ test = "StringNotEquals", variable = "aws:PrincipalArn", values = ["arn:aws:iam::${local.account_id}:role/shop-prod-orders-migrations"] }]
    }
  }

  streams = {
    search = {
      kinesis_stream_arn = "arn:aws:kinesis:${local.region}:${local.account_id}:stream/shop-prod-order-changes"
      kms_key_arn        = "arn:aws:kms:${local.region}:${local.account_id}:key/22222222-2222-4222-8222-222222222222"
    }
  }

  managed_policy_arns      = ["arn:aws:iam::${local.account_id}:policy/company-baseline"]
  permissions_boundary_arn = "arn:aws:iam::${local.account_id}:policy/company-boundary"

  backup = {
    plan_id  = "33333333-3333-4333-8333-333333333333"
    role_arn = "arn:aws:iam::${local.account_id}:role/aws-backup"
  }

  alarms = {
    create        = true
    sns_topic_arn = module.alerts.arn
    disabled      = ["storage"]
    thresholds    = { conflicts = 5, dpu = 13699, search_lag = 120 }
  }

  alerts = {
    team = {
      sns_topic_arn = module.alerts.arn
      events        = ["deleted", "policy_changed", "stream_deleted"]
      enabled       = true
    }
  }
}

module "orders_database_ohio" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/dsql?ref=<version>"

  providers = { aws = aws.ohio }

  application    = "shop"
  environment    = "prod"
  name           = "orders"
  kms_key_arn    = module.kms_ohio.arn
  witness_region = "us-west-2"
  peer           = { arn = module.orders_database.arn }
}

module "audit_logs" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/observability/cloudwatch/export?ref=<version>"

  application      = "shop"
  environment      = "prod"
  name             = "orders-audit"
  log_sources      = { database = { resource_arn = module.orders_database.arn, log_type = "AUDIT_LOGS" } }
  log_destinations = { bucket = { arn = "arn:aws:s3:::shop-prod-audit-logs", output_format = "json" } }
  log_deliveries   = { audit = { source = "database", destination = "bucket" } }
}

module "orders_app_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application         = "shop"
  environment         = "prod"
  name                = "orders-app"
  trusted_services    = ["lambda.amazonaws.com"]
  managed_policy_arns = ["arn:aws:iam::aws:policy/service-role/AWSLambdaVPCAccessExecutionRole"]
  inline_policies     = { connect = { json = module.orders_database.connect_policy_json } }
}

module "migrations_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application         = "shop"
  environment         = "prod"
  name                = "orders-migrations"
  trusted_services    = ["lambda.amazonaws.com"]
  managed_policy_arns = ["arn:aws:iam::aws:policy/service-role/AWSLambdaVPCAccessExecutionRole"]
  inline_policies     = { connect-as-admin = { json = module.orders_database.admin_connect_policy_json } }
}

module "test_database" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/dsql?ref=<version>"

  application         = "shop"
  environment         = "dev"
  name                = "products"
  encryption          = "aws_key"
  deletion_protection = false
  public_access       = true
  streams             = { changes = { kinesis_stream_arn = "arn:aws:kinesis:${local.region}:${local.account_id}:stream/shop-dev-product-changes" } }
  role                = { arn = "arn:aws:iam::${local.account_id}:role/products-changes" }
}

output "orders_host" {
  description = "Host name for the orders app in the VPC."
  value       = module.orders_database.private_endpoint
}
