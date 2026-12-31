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
  alias  = "oregon"
  region = "us-west-2"
}

locals {
  account_id = "111122223333"
  region     = "us-east-1"
  topic_arn  = "arn:aws:sns:${local.region}:${local.account_id}:shop-prod-db-alerts"
  app_access = "resetchannels -@all +@read +@write +@connection -@dangerous +cluster|slots +cluster|shards +info"
  sessions   = { engine_version = "7.3", node_type = "db.r7g.xlarge", shards = 1 }
}

module "vpc" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "main"
  cidr_block  = "10.20.0.0/16"
  encryption  = "aws_key"

  subnets = {
    app = { type = "isolated", cidr_blocks = { us-east-1a = "10.20.16.0/20", us-east-1b = "10.20.32.0/20", us-east-1c = "10.20.48.0/20" } }
    db  = { type = "isolated", cidr_blocks = { us-east-1a = "10.20.64.0/24", us-east-1b = "10.20.65.0/24", us-east-1c = "10.20.66.0/24" } }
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
    db = { security_group_id = module.db_security_group.id, from_port = 6379 }
  }
}

module "db_security_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "orders-db"
  description = "MemoryDB clusters of the orders app"
  vpc_id      = module.vpc.id

  ingress = {
    app = { security_group_id = module.app_security_group.id, from_port = 6379 }
  }
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "orders-db"

  service_principals = {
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
}

module "kms_oregon" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"
  providers = { aws = aws.oregon }

  application = "shop"
  environment = "prod"
  name        = "orders-db"
}

module "alerts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "db-alerts"
  kms_key_arn = module.kms.arn

  policy_statements = {
    AlarmsAndEvents = {
      actions            = ["SNS:Publish"]
      service_principals = ["cloudwatch.amazonaws.com", "events.amazonaws.com"]
      conditions         = [{ test = "StringEquals", variable = "aws:SourceAccount", values = [local.account_id] }]
    }
  }
}

module "orders_db" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/memorydb?ref=<version>"

  application            = "shop"
  environment            = "prod"
  name                   = "orders-and-customers-of-all-shops"
  cluster_name           = "shop-prod-orders"
  description            = "Orders and customers"
  tags                   = { Team = "orders" }
  engine                 = "valkey"
  engine_version         = "7.3"
  node_type              = "db.r7g.large"
  shards                 = 2
  replicas               = 2
  subnet_ids             = module.vpc.subnet_ids["db"]
  security_group_ids     = [module.db_security_group.id]
  network_type           = "ipv4"
  parameters             = { maxmemory-policy = "volatile-lru", timeout = "300" }
  encryption             = "customer_key"
  kms_key_arn            = module.kms.arn
  backup_retention_days  = 14
  backup_window          = "01:00-02:00"
  final_snapshot         = true
  maintenance_window     = "sun:03:00-sun:04:00"
  notification_topic_arn = "arn:aws:sns:${local.region}:${local.account_id}:memorydb-messages"
  restore                = { s3_arns = ["arn:aws:s3:::shop-old-redis/orders.rdb"] }

  users = {
    app     = { access_string = "on ~orders:* ~customers:* ${local.app_access}" }
    reports = { access_string = "on ~orders:* resetchannels -@all +@read +@connection -@dangerous +cluster|slots +cluster|shards +info" }
  }

  existing_users = ["shop-prod-old-batch"]

  alarms = {
    create        = true
    sns_topic_arn = module.alerts.arn
    disabled      = ["denied_keys"]
    thresholds    = { connections = 5000, evictions = 100, engine_cpu = 80 }
  }

  alerts = {
    team = { sns_topic_arn = module.alerts.arn, events = ["access_changed", "changed", "deleted"], enabled = true }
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
    connect-to-db = { json = module.orders_db.connect_policy_json["app"] }
  }
}

module "partner_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "partner-reads-orders"

  trusted_principals = {
    reports = { arns = ["arn:aws:iam::444455556666:role/reports"] }
  }

  inline_policies = {
    connect-to-db = { json = module.orders_db.connect_policy_json["reports"] }
  }
}

module "sessions_virginia" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/memorydb?ref=<version>"

  application        = "shop"
  environment        = "prod"
  name               = "sessions"
  engine_version     = local.sessions.engine_version
  node_type          = local.sessions.node_type
  shards             = local.sessions.shards
  replicas           = 1
  subnet_ids         = module.vpc.subnet_ids["db"]
  security_group_ids = [module.db_security_group.id]
  kms_key_arn        = module.kms.arn
  global             = { create = true }
  users              = { app = { access_string = "on ~* ${local.app_access}" } }

  alarms = {
    create        = true
    sns_topic_arn = module.alerts.arn
    thresholds    = { global_lag = 30000 }
  }
}

module "sessions_oregon" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/memorydb?ref=<version>"
  providers = { aws = aws.oregon }

  application        = "shop"
  environment        = "prod"
  name               = "sessions"
  engine_version     = local.sessions.engine_version
  node_type          = local.sessions.node_type
  shards             = local.sessions.shards
  replicas           = 2
  subnet_ids         = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002", "subnet-0a1b2c3d4e5f60003"]
  security_group_ids = ["sg-0a1b2c3d4e5f60001"]
  kms_key_arn        = module.kms_oregon.arn
  global             = { id = module.sessions_virginia.global_id }
  users              = { app = { access_string = "on ~* ${local.app_access}" } }
}

module "search_test" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/memorydb?ref=<version>"

  application           = "shop"
  environment           = "dev"
  name                  = "search"
  engine                = "redis"
  engine_version        = "7.1"
  node_type             = "db.t4g.medium"
  replicas              = 0
  subnet_ids            = module.vpc.subnet_ids["db"]
  security_group_ids    = [module.db_security_group.id]
  encryption            = "aws_key"
  open_access           = true
  parameters            = { search-enabled = "yes" }
  backup_retention_days = 0
  final_snapshot        = false
}

output "orders_db" {
  description = "Give it to the orders app."
  value       = { host = module.orders_db.endpoint, port = module.orders_db.port, user = module.orders_db.user_names["app"] }
}
