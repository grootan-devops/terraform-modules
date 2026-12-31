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
  tables     = "arn:aws:dynamodb:${local.region}:${local.account_id}:table"
}

module "vpc" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "main"
  cidr_block  = "10.20.0.0/16"
  encryption  = "aws_key"

  subnets = {
    app   = { type = "isolated", cidr_blocks = { us-east-1a = "10.20.16.0/20", us-east-1b = "10.20.32.0/20", us-east-1c = "10.20.48.0/20" } }
    cache = { type = "isolated", cidr_blocks = { us-east-1a = "10.20.64.0/24", us-east-1b = "10.20.65.0/24", us-east-1c = "10.20.66.0/24" } }
  }
}

module "app_security_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "orders-app"
  description = "Functions of the orders app"
  vpc_id      = module.vpc.id

  egress = {
    cache = { security_group_id = module.cache_security_group.id, from_port = 9111 }
  }
}

module "cache_security_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "orders-cache"
  description = "DAX cluster of the orders app"
  vpc_id      = module.vpc.id

  ingress = {
    app = { security_group_id = module.app_security_group.id, from_port = 9111 }
  }
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "orders"

  service_principals = {
    alarms = {
      service         = "cloudwatch.amazonaws.com"
      actions         = ["kms:Decrypt", "kms:GenerateDataKey"]
      source_accounts = [local.account_id]
    }
  }
}

module "alerts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "cache-alerts"
  kms_key_arn = module.kms.arn

  publishers = {
    alarms = "arn:aws:cloudwatch:${local.region}:${local.account_id}:alarm:shop-prod-*"
  }
}

module "orders_cache" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/dax?ref=<version>"

  application        = "shop"
  environment        = "prod"
  name               = "orders-and-customers"
  cluster_name       = "shop-prod-orders"
  description        = "Cache of the orders app"
  tags               = { Team = "orders" }
  node_type          = "dax.r7i.large"
  node_count         = 3
  subnet_ids         = module.vpc.subnet_ids["cache"]
  security_group_ids = [module.cache_security_group.id]

  tables = {
    orders = {
      arn         = "${local.tables}/shop-prod-orders"
      access      = "read_write"
      indexes     = ["by-customer", "by-status"]
      kms_key_arn = module.kms.arn
    }

    customers = {
      arn    = "${local.tables}/shop-prod-customers"
      access = "read"
    }
  }

  managed_policy_arns      = ["arn:aws:iam::${local.account_id}:policy/company-baseline"]
  permissions_boundary_arn = "arn:aws:iam::${local.account_id}:policy/company-boundary"
  item_ttl_seconds         = 600
  query_ttl_seconds        = 30
  maintenance_window       = "sun:03:00-sun:04:00"

  alarms = {
    create        = true
    sns_topic_arn = module.alerts.arn
    disabled      = ["network_in"]
    thresholds    = { cpu = 70, hit_rate = 60 }
  }
}

module "orders_app_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application         = "shop"
  environment         = "prod"
  name                = "orders-app"
  trusted_services    = ["lambda.amazonaws.com"]
  managed_policy_arns = ["arn:aws:iam::aws:policy/service-role/AWSLambdaVPCAccessExecutionRole"]

  inline_policies = {
    read-cache  = { json = module.orders_cache.reader_policy_json }
    write-cache = { json = module.orders_cache.writer_policy_json }
  }
}

module "partner_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "partner-reads-cache"

  trusted_principals = {
    reports = { arns = ["arn:aws:iam::444455556666:role/reports"] }
  }

  inline_policies = {
    read-cache = { json = module.orders_cache.reader_policy_json }
  }
}

module "test_cache" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/dax?ref=<version>"

  application        = "shop"
  environment        = "dev"
  name               = "products"
  node_type          = "dax.t3.small"
  node_count         = 1
  subnet_ids         = module.vpc.subnet_ids["cache"]
  security_group_ids = [module.cache_security_group.id]
  role               = { arn = "arn:aws:iam::${local.account_id}:role/products-cache" }
}

output "orders_cache_endpoint" {
  description = "Give it to the DAX client of the orders app."
  value       = module.orders_cache.endpoint
}
