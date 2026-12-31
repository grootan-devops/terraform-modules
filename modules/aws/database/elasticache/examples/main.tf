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
  alias  = "ireland"
  region = "eu-west-1"
}

locals {
  account_id = "111122223333"
  region     = "us-east-1"
  topic_arn  = "arn:aws:sns:${local.region}:${local.account_id}:shop-prod-cache-alerts"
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

module "vpc_ireland" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc?ref=<version>"
  providers = { aws = aws.ireland }

  application = "shop"
  environment = "prod"
  name        = "main"
  cidr_block  = "10.30.0.0/16"
  encryption  = "aws_key"

  subnets = {
    app   = { type = "isolated", cidr_blocks = { eu-west-1a = "10.30.16.0/20", eu-west-1b = "10.30.32.0/20", eu-west-1c = "10.30.48.0/20" } }
    cache = { type = "isolated", cidr_blocks = { eu-west-1a = "10.30.64.0/24", eu-west-1b = "10.30.65.0/24", eu-west-1c = "10.30.66.0/24" } }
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
    valkey     = { security_group_id = module.cache_security_group.id, from_port = 6379 }
    reads      = { security_group_id = module.cache_security_group.id, from_port = 6380 }
    memcached  = { security_group_id = module.cache_security_group.id, from_port = 11211 }
    more-reads = { security_group_id = module.cache_security_group.id, from_port = 11212 }
  }
}

module "cache_security_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "caches"
  description = "Caches of the shop"
  vpc_id      = module.vpc.id

  ingress = {
    valkey     = { security_group_id = module.app_security_group.id, from_port = 6379 }
    reads      = { security_group_id = module.app_security_group.id, from_port = 6380 }
    memcached  = { security_group_id = module.app_security_group.id, from_port = 11211 }
    more-reads = { security_group_id = module.app_security_group.id, from_port = 11212 }
  }
}

module "cache_security_group_ireland" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"
  providers = { aws = aws.ireland }

  application = "shop"
  environment = "prod"
  name        = "caches"
  description = "Caches of the shop"
  vpc_id      = module.vpc_ireland.id

  ingress = {
    apps = { cidr_ipv4 = "10.30.0.0/18", from_port = 6379 }
  }
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "caches"

  key_policy_statements = {
    logs = {
      principals = { Service = ["logs.${local.region}.amazonaws.com"] }
      actions = [
        "kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey",
        "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey",
      ]
      conditions = [
        { test = "ArnLike", variable = "kms:EncryptionContext:aws:logs:arn", values = ["arn:aws:logs:${local.region}:${local.account_id}:log-group:/aws/vendedlogs/elasticache/shop-prod-orders/*"] },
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

module "kms_ireland" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"
  providers = { aws = aws.ireland }

  application = "shop"
  environment = "prod"
  name        = "caches"
}

module "alerts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "cache-alerts"
  kms_key_arn = module.kms.arn

  policy_statements = {
    AlarmsAndEvents = {
      actions            = ["SNS:Publish"]
      service_principals = ["cloudwatch.amazonaws.com", "events.amazonaws.com"]
      conditions         = [{ test = "StringEquals", variable = "aws:SourceAccount", values = [local.account_id] }]
    }
  }
}

module "orders_cache" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/elasticache?ref=<version>"

  type                   = "cluster"
  application            = "shop"
  environment            = "prod"
  name                   = "orders"
  cluster_name           = "shop-prod-orders"
  description            = "Cache of the orders app"
  tags                   = { Team = "orders" }
  engine                 = "valkey"
  engine_version         = "9.1"
  node_type              = "cache.r7g.large"
  cluster_mode           = "disabled"
  replicas               = 2
  subnet_ids             = module.vpc.subnet_ids["cache"]
  security_group_ids     = [module.cache_security_group.id]
  network_type           = "ipv4"
  port                   = 6379
  encryption             = "customer_key"
  kms_key_arn            = module.kms.arn
  parameters             = { maxmemory-policy = "allkeys-lru" }
  global                 = { create = true }
  backup_retention_days  = 7
  backup_window          = "02:00-03:00"
  final_snapshot         = true
  restore                = { snapshot_name = "shop-prod-orders-before-move" }
  maintenance_window     = "sun:03:00-sun:04:00"
  apply_immediately      = false
  notification_topic_arn = "arn:aws:sns:${local.region}:${local.account_id}:cache-messages"

  users = {
    app     = { access_string = "on ~* +@all" }
    partner = { access_string = "on ~orders:* -@all +@read +@connection +cluster|slots +cluster|shards" }

    old-reports = {
      access_string = "on ~reports:* -@all +@read +@write +@connection"

      password = {
        secret_arn        = "arn:aws:secretsmanager:${local.region}:${local.account_id}:secret:shop-prod-old-reports-AbCdEf"
        secret_version_id = "11111111-1111-4111-8111-111111111111"
        password_version  = 1
      }
    }
  }

  logs = {
    create         = true
    types          = ["engine", "slow"]
    retention_days = 3
  }

  alarms = {
    create        = true
    sns_topic_arn = module.alerts.arn
    disabled      = ["traffic"]
    thresholds    = { connections = 5000, evictions = 0, memory = 75 }
  }
}

module "orders_cache_ireland" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/elasticache?ref=<version>"
  providers = { aws = aws.ireland }

  type               = "cluster"
  application        = "shop"
  environment        = "prod"
  name               = "orders"
  global             = { id = module.orders_cache.global_id }
  replicas           = 1
  subnet_ids         = module.vpc_ireland.subnet_ids["cache"]
  security_group_ids = [module.cache_security_group_ireland.id]
  kms_key_arn        = module.kms_ireland.arn

  users = {
    app = { access_string = "on ~* +@all" }
  }

  alarms = {
    create     = true
    thresholds = { global_lag = 5 }
  }
}

module "search_cache" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/elasticache?ref=<version>"

  type                  = "serverless"
  application           = "shop"
  environment           = "prod"
  name                  = "search"
  cluster_name          = "shop-prod-search"
  description           = "Cache of the search"
  tags                  = { Team = "search" }
  engine                = "valkey"
  engine_version        = "9"
  encryption            = "customer_key"
  kms_key_arn           = module.kms.arn
  network_type          = "ipv4"
  subnet_ids            = module.vpc.subnet_ids["cache"]
  security_group_ids    = [module.cache_security_group.id]
  backup_retention_days = 7
  backup_window         = "03:00"
  restore               = { snapshot_arns = ["arn:aws:elasticache:${local.region}:${local.account_id}:serverlesscachesnapshot:shop-prod-search-before-move"] }

  users = {
    app     = { access_string = "on ~* +@all" }
    partner = { access_string = "on ~search:* -@all +@read +@connection +cluster|slots +cluster|shards" }

    old-reports = {
      access_string = "on ~reports:* -@all +@read +@write +@connection"

      password = {
        secret_arn        = "arn:aws:secretsmanager:${local.region}:${local.account_id}:secret:shop-prod-old-reports-AbCdEf"
        secret_version_id = "11111111-1111-4111-8111-111111111111"
        password_version  = 1
      }
    }
  }

  usage_limits = {
    storage_gb      = { min = 1, max = 100 }
    ecpu_per_second = { min = 1000, max = 50000 }
  }

  alarms = {
    create        = true
    sns_topic_arn = module.alerts.arn
    disabled      = ["iam_throttled"]
    thresholds    = { connections = 5000, evictions = 0, hit_rate = 60 }
  }

  alerts = {
    problems = { sns_topic_arn = module.alerts.arn }
    changes  = { sns_topic_arn = module.alerts.arn, events = ["changed"], enabled = false }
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
    connect-to-cache  = { json = module.orders_cache.connect_policy_json["app"] }
    connect-to-search = { json = module.search_cache.connect_policy_json["app"] }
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
    connect-to-cache  = { json = module.orders_cache.connect_policy_json["partner"] }
    connect-to-search = { json = module.search_cache.connect_policy_json["partner"] }
  }
}

module "sessions_cache" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/elasticache?ref=<version>"

  type               = "cluster"
  application        = "shop"
  environment        = "prod"
  name               = "sessions"
  engine             = "redis"
  engine_version     = "7.1"
  node_type          = "cache.r7g.large"
  cluster_mode       = "enabled"
  shards             = 2
  replicas           = 1
  subnet_ids         = module.vpc.subnet_ids["cache"]
  security_group_ids = [module.cache_security_group.id]
  kms_key_arn        = module.kms.arn
  user_group_id      = "company-redis-users"

  auto_scaling = {
    shards = { min = 2, max = 6, metric = "memory", target_percent = 60, scale_in = false }

    replicas = {
      min            = 1
      max            = 3
      target_percent = 60

      wait_after_adding_seconds   = 300
      wait_after_removing_seconds = 1800

      schedules = {
        morning = { expression = "cron(0 7 ? * MON-FRI *)", timezone = "Europe/Berlin", min = 2, max = 3 }
        evening = { expression = "cron(0 20 * * ? *)", timezone = "Europe/Berlin", min = 1, max = 2 }
        sale    = { expression = "cron(0 7 * * ? *)", timezone = "Europe/Berlin", min = 3, max = 3, start = "2027-11-20T00:00:00Z", end = "2027-11-30T00:00:00Z" }
      }
    }
  }
}

module "carts_cache" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/elasticache?ref=<version>"

  type               = "cluster"
  application        = "shop"
  environment        = "prod"
  name               = "carts"
  engine_version     = "9.1"
  node_type          = "cache.m7g.large"
  cluster_mode       = "enabled"
  replicas           = 1
  durability         = "sync"
  subnet_ids         = module.vpc.subnet_ids["cache"]
  security_group_ids = [module.cache_security_group.id]
  encryption         = "aws_key"
  parameters         = { maxmemory-policy = "noeviction" }

  users = {
    app = { access_string = "on ~* +@all" }
  }
}

module "pages_cache" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/elasticache?ref=<version>"

  type               = "cluster"
  application        = "shop"
  environment        = "prod"
  name               = "pages"
  engine             = "memcached"
  engine_version     = "1.6.22"
  node_type          = "cache.t4g.medium"
  memcached          = { nodes = 3, tls = true }
  encryption         = "off"
  subnet_ids         = module.vpc.subnet_ids["cache"]
  security_group_ids = [module.cache_security_group.id]
}

module "tokens_cache" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/elasticache?ref=<version>"

  application        = "shop"
  environment        = "prod"
  name               = "tokens"
  engine             = "redis"
  engine_version     = "7"
  encryption         = "aws_key"
  subnet_ids         = module.vpc.subnet_ids["cache"]
  security_group_ids = [module.cache_security_group.id]
  user_group_id      = "company-redis-users"
}

module "snippets_cache" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/elasticache?ref=<version>"

  application        = "shop"
  environment        = "prod"
  name               = "snippets"
  engine             = "memcached"
  engine_version     = "1.6"
  kms_key_arn        = module.kms.arn
  subnet_ids         = module.vpc.subnet_ids["cache"]
  security_group_ids = [module.cache_security_group.id]
}

module "demo_cache" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/elasticache?ref=<version>"

  application    = "shop"
  environment    = "dev"
  name           = "demo"
  engine_version = "9"
  kms_key_arn    = module.kms.arn
  public_access  = true

  users = {
    laptop = { access_string = "on ~* +@all" }
  }

  usage_limits = {
    storage_gb      = { max = 1 }
    ecpu_per_second = { max = 1000 }
  }
}

output "orders_cache" {
  description = "What the orders app needs to connect."
  value = {
    name            = module.orders_cache.id
    endpoint        = module.orders_cache.endpoint
    reader_endpoint = module.orders_cache.reader_endpoint
    port            = module.orders_cache.port
    user_name       = module.orders_cache.user_names["app"]
  }
}

output "search_cache" {
  description = "What the search needs to connect."
  value = {
    name        = module.search_cache.id
    endpoint    = module.search_cache.endpoint
    port        = module.search_cache.port
    reader_port = module.search_cache.reader_port
    user_name   = module.search_cache.user_names["app"]
  }
}
