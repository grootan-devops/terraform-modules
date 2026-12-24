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

provider "aws" {
  alias  = "oregon"
  region = "us-west-2"
}

locals {
  account_id  = "111122223333"
  region      = "us-east-1"
  copy_region = "us-west-2"
  topic_arn   = "arn:aws:sns:${local.region}:${local.account_id}:shop-prod-database-alerts"
  secrets     = "arn:aws:secretsmanager:${local.region}:${local.account_id}:secret"
  database    = "arn:aws:rds:${local.region}:${local.account_id}:db:shop-prod-orders"

  log_actions = [
    "kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey",
    "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey",
  ]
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

module "app_security_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "orders-app"
  description = "Functions of the orders app"
  vpc_id      = module.vpc.id

  egress = {
    database = { security_group_id = module.database_security_group.id, from_port = 5432 }
    proxy    = { security_group_id = module.proxy_security_group.id, from_port = 5432 }
  }
}

module "proxy_security_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "orders-proxy"
  description = "RDS Proxy of the orders database"
  vpc_id      = module.vpc.id

  ingress = {
    app = { security_group_id = module.app_security_group.id, from_port = 5432 }
  }

  egress = {
    database = { security_group_id = module.database_security_group.id, from_port = 5432 }
  }
}

module "database_security_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "orders-database"
  description = "Database of the orders app"
  vpc_id      = module.vpc.id

  ingress = {
    app   = { security_group_id = module.app_security_group.id, from_port = 5432 }
    proxy = { security_group_id = module.proxy_security_group.id, from_port = 5432 }
  }
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "orders-database"

  key_policy_statements = {
    logs = {
      principals = { Service = ["logs.${local.region}.amazonaws.com"] }
      actions    = local.log_actions
      conditions = [{
        test     = "ArnLike"
        variable = "kms:EncryptionContext:aws:logs:arn"
        values   = ["arn:aws:logs:${local.region}:${local.account_id}:log-group:/aws/rds/*/shop-prod-orders*"]
      }]
    }
  }

  service_principals = {
    alarms = {
      service            = "cloudwatch.amazonaws.com"
      actions            = ["kms:Decrypt", "kms:GenerateDataKey"]
      encryption_context = { "aws:sns:topicArn" = local.topic_arn }
    }

    events = {
      service            = "events.amazonaws.com"
      actions            = ["kms:Decrypt", "kms:GenerateDataKey"]
      encryption_context = { "aws:sns:topicArn" = local.topic_arn }
    }

    redshift = {
      service            = "redshift.amazonaws.com"
      actions            = ["kms:CreateGrant"]
      encryption_context = { "aws:servicename:id" = "Redshift" }
    }
  }
}

module "kms_oregon" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"
  providers = { aws = aws.oregon }

  application = "shop"
  environment = "prod"
  name        = "orders-database"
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

module "import_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = "shop"
  environment      = "prod"
  name             = "orders-database-import"
  trusted_services = ["rds.amazonaws.com"]

  trust_conditions = {
    "rds.amazonaws.com" = { source_accounts = [local.account_id], source_arns = [local.database] }
  }

  inline_policies = {
    read-files = {
      json = jsonencode({
        Version = "2012-10-17"
        Statement = [{
          Sid      = "ReadFiles"
          Effect   = "Allow"
          Action   = ["s3:GetObject", "s3:ListBucket"]
          Resource = ["arn:aws:s3:::shop-prod-imports", "arn:aws:s3:::shop-prod-imports/*"]
        }]
      })
    }
  }
}

module "orders_database" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/rds/instance?ref=<version>"

  application         = "shop"
  environment         = "prod"
  name                = "orders"
  tags                = { Team = "orders" }
  engine              = "postgres"
  engine_version      = "17"
  instance_class      = "db.r8g.large"
  database_name       = "orders"
  subnet_ids          = module.vpc.subnet_ids["database"]
  security_group_ids  = [module.database_security_group.id]
  multi_az            = true
  public_access       = false
  encryption          = "customer_key"
  kms_key_arn         = module.kms.arn
  deletion_protection = true
  final_snapshot      = true

  master_user = {
    name             = "dbadmin"
    secret_arn       = "${local.secrets}:shop-prod-orders-db-AbCdEf"
    password_version = 1
  }

  storage = {
    size_gb     = 500
    max_size_gb = 2000
    type        = "gp3"
    iops        = 16000
    throughput  = 1000
  }

  iam_login = true
  iam_users = ["orders_app"]

  parameters = {
    log_min_duration_statement = "1000"
    max_connections            = "1000"
    "pg_stat_statements.max"   = "10000"
  }

  replicas = {
    reports = {
      instance_class      = "db.r8g.xlarge"
      multi_az            = false
      availability_zone   = "us-east-1b"
      deletion_protection = true
    }
  }

  backup_retention_days = 14
  backup_window         = "01:00-02:00"
  maintenance_window    = "sun:03:00-sun:04:00"
  backup_copy           = { region = local.copy_region, kms_key_arn = module.kms_oregon.arn, retention_days = 7 }
  updates               = { immediately = false, auto_minor = true, allow_major = false }
  associated_roles      = { s3Import = module.import_role.arn }

  integrations = {
    analytics = {
      target_arn  = "arn:aws:redshift-serverless:${local.region}:${local.account_id}:namespace/11111111-1111-4111-8111-111111111111"
      data_filter = "include: orders.public.*"
    }
  }

  proxy = {
    name                        = "shop-prod-orders"
    iam_users                   = ["orders_app"]
    secrets                     = { reports = { arn = "${local.secrets}:shop-prod-reports-AbCdEf", iam_login = false } }
    subnet_ids                  = module.vpc.subnet_ids["database"]
    security_group_ids          = [module.proxy_security_group.id]
    managed_policy_arns         = ["arn:aws:iam::${local.account_id}:policy/company-baseline"]
    permissions_boundary_arn    = "arn:aws:iam::${local.account_id}:policy/company-boundary"
    pool                        = { max_connections_percent = 80, max_idle_connections_percent = 40, borrow_timeout_seconds = 30 }
    idle_client_timeout_seconds = 900
    logs                        = { retention_days = 14 }
    alarms                      = { create = true, sns_topic_arn = module.alerts.arn, thresholds = { pinned = 20 } }
    alerts                      = { problems = { sns_topic_arn = module.alerts.arn } }
  }

  insights                 = "standard"
  enhanced_monitoring      = { interval_seconds = 60 }
  managed_policy_arns      = ["arn:aws:iam::${local.account_id}:policy/company-baseline"]
  permissions_boundary_arn = "arn:aws:iam::${local.account_id}:policy/company-boundary"
  logs                     = { create = true, types = ["postgresql", "upgrade", "iam-db-auth-error"], retention_days = 7 }

  alarms = {
    create        = true
    sns_topic_arn = module.alerts.arn
    disabled      = ["reports_cpu"]
    thresholds    = { connections = 800, cpu = 80 }
  }

  alerts = {
    team = {
      sns_topic_arn = module.alerts.arn
      events        = ["availability", "deletion", "failover", "failure", "low_storage", "maintenance"]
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

  inline_policies = {
    log-in-to-database = { json = module.orders_database.connect_policy_json }
    log-in-to-proxy    = { json = module.orders_database.proxy.user_connect_policy_json["orders_app"] }
  }
}

module "orders_database_oregon" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/rds/instance?ref=<version>"
  providers = { aws = aws.oregon }

  application        = "shop"
  environment        = "prod"
  name               = "orders"
  engine             = "postgres"
  engine_version     = "17"
  instance_class     = "db.r8g.large"
  replica_of         = { arn = module.orders_database.arn }
  storage            = { size_gb = 500, max_size_gb = 2000 }
  subnet_ids         = ["subnet-0a1b2c3d4e5f60011", "subnet-0a1b2c3d4e5f60012"]
  security_group_ids = ["sg-0a1b2c3d4e5f60011"]
  kms_key_arn        = module.kms_oregon.arn
}

module "orders_test_database" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/rds/instance?ref=<version>"

  application           = "shop"
  environment           = "staging"
  name                  = "orders-copy"
  engine                = "postgres"
  engine_version        = "17"
  instance_class        = "db.t4g.medium"
  restore               = { source_instance = "shop-prod-orders", time = "2026-12-24T10:00:00Z" }
  storage               = { size_gb = 500 }
  multi_az              = false
  subnet_ids            = module.vpc.subnet_ids["database"]
  security_group_ids    = [module.database_security_group.id]
  kms_key_arn           = module.kms.arn
  backup_retention_days = 2
  deletion_protection   = false
  final_snapshot        = false
}

output "orders_database_endpoints" {
  description = "Give them to the orders app, together with port 5432 and the user orders_app: the database for apps that keep connections open, the proxy for functions."
  value = {
    database = module.orders_database.endpoint
    proxy    = module.orders_database.proxy.endpoint
  }
}
