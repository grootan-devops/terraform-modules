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

locals {
  account_id = "111122223333"
  region     = "us-east-1"
  topic_arn  = "arn:aws:sns:${local.region}:${local.account_id}:shop-prod-proxy-alerts"
}

module "vpc" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "main"
  cidr_block  = "10.20.0.0/16"
  encryption  = "aws_key"

  subnets = {
    app      = { type = "isolated", cidr_blocks = { us-east-1a = "10.20.16.0/20", us-east-1b = "10.20.32.0/20" } }
    database = { type = "isolated", cidr_blocks = { us-east-1a = "10.20.64.0/24", us-east-1b = "10.20.65.0/24" } }
  }
}

module "reports_vpc" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "reports"
  cidr_block  = "10.30.0.0/16"
  encryption  = "aws_key"
  subnets     = { app = { type = "isolated", cidr_blocks = { us-east-1a = "10.30.16.0/20", us-east-1b = "10.30.32.0/20" } } }
}

module "app_security_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "orders-app"
  description = "Functions of the orders app"
  vpc_id      = module.vpc.id
  egress      = { proxy = { security_group_id = module.proxy_security_group.id, from_port = 5432 } }
}

module "proxy_security_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "orders-proxy"
  description = "Proxy of the orders database"
  vpc_id      = module.vpc.id
  ingress     = { app = { security_group_id = module.app_security_group.id, from_port = 5432 } }
  egress      = { database = { security_group_id = module.database_security_group.id, from_port = 5432 } }
}

module "database_security_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "orders-database"
  description = "Orders database"
  vpc_id      = module.vpc.id
  ingress     = { proxy = { security_group_id = module.proxy_security_group.id, from_port = 5432 } }
}

module "reports_security_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "reports-proxy"
  description = "Endpoint of the orders proxy in the VPC of the reports"
  vpc_id      = module.reports_vpc.id
  ingress     = { app = { cidr_ipv4 = "10.30.0.0/16", from_port = 5432 } }
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "orders-proxy"

  key_policy_statements = {
    logs = {
      principals = { Service = ["logs.${local.region}.amazonaws.com"] }
      actions    = ["kms:Decrypt", "kms:DescribeKey", "kms:Encrypt", "kms:GenerateDataKey", "kms:ReEncryptFrom", "kms:ReEncryptTo"]

      conditions = [
        { test = "ArnLike", variable = "kms:EncryptionContext:aws:logs:arn", values = ["arn:aws:logs:${local.region}:${local.account_id}:log-group:/aws/rds/proxy/shop-prod-*"] },
      ]
    }
  }

  service_principals = {
    cloudwatch = {
      service            = "cloudwatch.amazonaws.com"
      actions            = ["kms:GenerateDataKey", "kms:Decrypt"]
      encryption_context = { "aws:sns:topicArn" = local.topic_arn }
    }

    events = {
      service            = "events.amazonaws.com"
      actions            = ["kms:GenerateDataKey", "kms:Decrypt"]
      encryption_context = { "aws:sns:topicArn" = local.topic_arn }
    }
  }
}

module "alerts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "proxy-alerts"
  kms_key_arn = module.kms.arn

  policy_statements = {
    AlarmsAndEvents = {
      actions            = ["SNS:Publish"]
      service_principals = ["cloudwatch.amazonaws.com", "events.amazonaws.com"]
      conditions         = [{ test = "StringEquals", variable = "aws:SourceAccount", values = [local.account_id] }]
    }
  }
}

module "reports_secret" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/secrets-manager?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "orders-reports-user"
  kms_key_arn = module.kms.arn
}

module "orders_proxy" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/rds/proxy?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "orders-and-customers"
  proxy_name  = "shop-prod-orders"
  tags        = { Team = "orders" }
  engine      = "aurora-postgresql"
  target      = { type = "cluster", id = "shop-prod-orders", resource_id = "cluster-ABCDEFGHIJKLMNOPQRSTUVWXYZ" }
  iam_users   = ["orders_app"]

  secrets = {
    reports = { arn = module.reports_secret.arn, kms_key_arn = module.kms.arn }
    batch   = { arn = "arn:aws:secretsmanager:${local.region}:${local.account_id}:secret:shop-prod-orders-batch-user-AbCdEf", iam_login = false }
  }

  managed_policy_arns      = ["arn:aws:iam::${local.account_id}:policy/company-baseline"]
  permissions_boundary_arn = "arn:aws:iam::${local.account_id}:policy/company-boundary"
  subnet_ids               = module.vpc.subnet_ids["database"]
  security_group_ids       = [module.proxy_security_group.id]
  network_type             = { endpoint = "ipv4", database = "ipv4" }

  endpoints = {
    reader = {}
    reports = {
      role               = "read_only"
      subnet_ids         = module.reports_vpc.subnet_ids["app"]
      security_group_ids = [module.reports_security_group.id]
    }
  }

  pool = {
    max_connections_percent      = 90
    max_idle_connections_percent = 30
    borrow_timeout_seconds       = 30
    init_query                   = "SET statement_timeout = '30s'"
    ignore_set_statements        = false
  }

  idle_client_timeout_seconds = 900
  logs                        = { retention_days = 7 }
  encryption                  = "customer_key"
  kms_key_arn                 = module.kms.arn

  alarms = {
    create        = true
    sns_topic_arn = module.alerts.arn
    disabled      = ["login_failures"]
    thresholds    = { connections = 80, borrow_latency = 500, client_connections = 5000, pinned = 50 }
  }

  alerts = {
    team = {
      sns_topic_arn = module.alerts.arn
      events        = ["deleted", "no_addresses", "target_removed", "throttled"]
      enabled       = true
    }
  }
}

module "orders_app_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application         = "shop"
  environment         = "prod"
  name                = "orders-app"
  trusted_services    = ["lambda.amazonaws.com"]
  managed_policy_arns = ["arn:aws:iam::aws:policy/service-role/AWSLambdaVPCAccessExecutionRole"]
  inline_policies     = { log-in = { json = module.orders_proxy.user_connect_policy_json["orders_app"] } }
}

module "products_proxy" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/rds/proxy?ref=<version>"

  application        = "shop"
  environment        = "prod"
  name               = "products"
  engine             = "mysql"
  target             = { type = "instance", id = "shop-prod-products" }
  secrets            = { products_app = { arn = "arn:aws:secretsmanager:${local.region}:${local.account_id}:secret:shop-prod-products-user-AbCdEf" } }
  role               = { arn = "arn:aws:iam::${local.account_id}:role/products-proxy" }
  subnet_ids         = module.vpc.subnet_ids["database"]
  security_group_ids = ["sg-0a1b2c3d4e5f60009"]
  pool               = { ignore_set_statements = true }
  encryption         = "aws_key"
}

module "billing_proxy" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/rds/proxy?ref=<version>"

  application        = "shop"
  environment        = "prod"
  name               = "billing"
  engine             = "sqlserver"
  target             = { type = "instance", id = "shop-prod-billing" }
  secrets            = { billing_app = { arn = "arn:aws:secretsmanager:${local.region}:${local.account_id}:secret:shop-prod-billing-user-AbCdEf" } }
  subnet_ids         = module.vpc.subnet_ids["database"]
  security_group_ids = ["sg-0a1b2c3d4e5f60010"]
  encryption         = "aws_key"
}

output "orders_endpoint" {
  description = "Host name of the proxy for the orders app."
  value       = module.orders_proxy.endpoint
}

output "orders_reader_endpoint" {
  description = "Host name that reads from the readers of the cluster."
  value       = module.orders_proxy.endpoints["reader"]
}
