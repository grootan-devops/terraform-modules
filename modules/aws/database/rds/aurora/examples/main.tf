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
  topic_arn  = "arn:aws:sns:${local.region}:${local.account_id}:shop-prod-database-alerts"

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
    app      = { type = "isolated", cidr_blocks = { us-east-1a = "10.20.16.0/20", us-east-1b = "10.20.32.0/20", us-east-1c = "10.20.48.0/20" } }
    database = { type = "isolated", cidr_blocks = { us-east-1a = "10.20.64.0/24", us-east-1b = "10.20.65.0/24", us-east-1c = "10.20.66.0/24" } }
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
    database = { type = "isolated", cidr_blocks = { eu-west-1a = "10.30.64.0/24", eu-west-1b = "10.30.65.0/24" } }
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

module "database_security_group_ireland" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"
  providers = { aws = aws.ireland }

  application = "shop"
  environment = "prod"
  name        = "orders-database"
  description = "Database of the orders app"
  vpc_id      = module.vpc_ireland.id

  ingress = {
    vpc = { cidr_ipv4 = "10.30.0.0/16", from_port = 5432 }
  }
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "orders"

  key_policy_statements = {
    logs = {
      principals = { Service = ["logs.${local.region}.amazonaws.com"] }
      actions    = local.log_actions
      conditions = [{ test = "ArnLike", variable = "kms:EncryptionContext:aws:logs:arn", values = ["arn:aws:logs:${local.region}:${local.account_id}:log-group:/aws/rds/*/shop-*"] }]
    }
  }

  service_principals = {
    redshift = {
      service            = "redshift.amazonaws.com"
      actions            = ["kms:CreateGrant"]
      encryption_context = { aurora-cluster = "shop-prod-orders-virginia" }
    }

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
  name        = "orders"

  key_policy_statements = {
    logs = {
      principals = { Service = ["logs.eu-west-1.amazonaws.com"] }
      actions    = local.log_actions
      conditions = [{ test = "ArnLike", variable = "kms:EncryptionContext:aws:logs:arn", values = ["arn:aws:logs:eu-west-1:${local.account_id}:log-group:/aws/rds/cluster/shop-*"] }]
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

module "database_password" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/secrets-manager?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "orders-database"
  description = "Main user of the orders database. Store the value by hand before the database is made."
  kms_key_arn = module.kms.arn
}

module "import_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = "shop"
  environment      = "prod"
  name             = "orders-database-import"
  description      = "Lets the orders database read import files."
  trusted_services = ["rds.amazonaws.com"]
  trust_conditions = { "rds.amazonaws.com" = { source_accounts = [local.account_id] } }

  inline_policies = {
    read-files = {
      statements = {
        ListBucket = { actions = ["s3:ListBucket"], resources = ["arn:aws:s3:::shop-prod-imports"] }
        ReadFiles  = { actions = ["s3:GetObject"], resources = ["arn:aws:s3:::shop-prod-imports/*"] }
      }
    }
  }
}

module "orders_database" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/rds/aurora?ref=<version>"

  application        = "shop"
  environment        = "prod"
  name               = "orders"
  cluster_name       = "shop-prod-orders-virginia"
  tags               = { Team = "orders" }
  engine             = "aurora-postgresql"
  engine_version     = "17.7"
  database_name      = "orders"
  subnet_ids         = module.vpc.subnet_ids["database"]
  security_group_ids = [module.database_security_group.id]
  port               = 5432
  public_access      = false
  encryption         = "customer_key"
  kms_key_arn        = module.kms.arn
  master_user        = { name = "root1", secret_arn = module.database_password.arn, password_version = 1 }
  iam_login          = true
  iam_users          = ["orders_app"]
  data_api           = true
  instance_class     = "db.r8g.large"

  instances = {
    one     = { promotion_tier = 0, availability_zone = "us-east-1a" }
    two     = { promotion_tier = 0, availability_zone = "us-east-1b" }
    reports = { promotion_tier = 15, availability_zone = "us-east-1c", instance_class = "db.r8g.xlarge" }
  }

  reader_auto_scaling = {
    max_readers                 = 5
    cpu_percent                 = 60
    wait_after_adding_seconds   = 120
    wait_after_removing_seconds = 900

    schedules = {
      morning = { expression = "cron(0 7 ? * MON-FRI *)", timezone = "Europe/Berlin", min = 3, max = 5 }
      evening = { expression = "cron(0 20 * * ? *)", timezone = "Europe/Berlin", min = 2, max = 2 }
      sale    = { expression = "cron(0 6 * * ? *)", timezone = "Europe/Berlin", min = 5, max = 5, start = "2027-11-20T00:00:00Z", end = "2027-11-30T00:00:00Z" }
    }
  }

  endpoints = {
    app     = { type = "reader", excluded_instances = ["reports"] }
    reports = { type = "any", instances = ["reports"] }
  }

  global                = { create = true, write_forwarding = true }
  io_optimized          = true
  backup_retention_days = 14
  backup_window         = "02:00-03:00"
  maintenance_window    = "sun:03:30-sun:04:30"
  deletion_protection   = true
  final_snapshot        = true
  updates               = { auto_minor = true, allow_major = false, immediately = false }

  parameters = {
    log_min_duration_statement = "1000"
    shared_preload_libraries   = "pg_stat_statements,pg_cron"
  }

  associated_roles = { s3Import = module.import_role.arn }
  activity_stream  = "async"

  proxy = {
    name                        = "shop-prod-orders"
    iam_users                   = ["orders_app"]
    secrets                     = { reports = { arn = "arn:aws:secretsmanager:${local.region}:${local.account_id}:secret:shop-prod-reports-AbCdEf", iam_login = false, kms_key_arn = module.kms.arn } }
    subnet_ids                  = module.vpc.subnet_ids["database"]
    security_group_ids          = [module.proxy_security_group.id]
    managed_policy_arns         = ["arn:aws:iam::${local.account_id}:policy/company-baseline"]
    permissions_boundary_arn    = "arn:aws:iam::${local.account_id}:policy/company-boundary"
    endpoints                   = { reader = { role = "read_only" } }
    pool                        = { max_connections_percent = 80, max_idle_connections_percent = 40, borrow_timeout_seconds = 30 }
    idle_client_timeout_seconds = 900
    logs                        = { retention_days = 14 }
    alarms                      = { create = true, sns_topic_arn = module.alerts.arn, thresholds = { pinned = 20 } }
    alerts                      = { problems = { sns_topic_arn = module.alerts.arn } }
  }

  integrations = {
    sales = {
      target_arn  = "arn:aws:redshift-serverless:${local.region}:${local.account_id}:namespace/11111111-1111-4111-8111-111111111111"
      data_filter = "include: orders.public.*"
    }
  }

  insights = "advanced"

  enhanced_monitoring      = { interval_seconds = 30 }
  managed_policy_arns      = ["arn:aws:iam::${local.account_id}:policy/company-baseline"]
  permissions_boundary_arn = "arn:aws:iam::${local.account_id}:policy/company-boundary"

  logs = {
    create         = true
    types          = ["iam-db-auth-error", "postgresql"]
    retention_days = 14
  }

  alarms = {
    create        = true
    sns_topic_arn = module.alerts.arn
    disabled      = ["memory"]
    thresholds    = { connections = 800, cpu = 70 }
  }

  alerts = {
    problems = { sns_topic_arn = module.alerts.arn }
    changes  = { sns_topic_arn = module.alerts.arn, events = ["configuration_change", "maintenance"], enabled = false }
  }
}

module "orders_database_ireland" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/rds/aurora?ref=<version>"
  providers = { aws = aws.ireland }

  application         = "shop"
  environment         = "prod"
  name                = "orders"
  cluster_name        = "shop-prod-orders-ireland"
  engine              = "aurora-postgresql"
  engine_version      = "17.7"
  instance_class      = "db.r8g.large"
  subnet_ids          = module.vpc_ireland.subnet_ids["database"]
  security_group_ids  = [module.database_security_group_ireland.id]
  kms_key_arn         = module.kms_ireland.arn
  enhanced_monitoring = { interval_seconds = 60 }
  role                = { arn = "arn:aws:iam::${local.account_id}:role/rds-monitoring" }
  global              = { id = module.orders_database.global_id, primary_region = local.region, write_forwarding = true }
}

module "orders_database_test" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/rds/aurora?ref=<version>"

  application         = "shop"
  environment         = "dev"
  name                = "orders"
  engine              = "aurora-postgresql"
  engine_version      = "17.7"
  instances           = { one = {} }
  serverless          = { min_capacity = 0, max_capacity = 2, pause_after_seconds = 600 }
  subnet_ids          = module.vpc.subnet_ids["database"]
  security_group_ids  = [module.database_security_group.id]
  kms_key_arn         = module.kms.arn
  restore             = { source_cluster_id = module.orders_database.id, clone = true }
  deletion_protection = false
  final_snapshot      = false
}

module "ledger_database" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/rds/aurora?ref=<version>"

  application        = "shop"
  environment        = "prod"
  name               = "ledger"
  engine             = "aurora-postgresql"
  engine_version     = "16.11-limitless"
  subnet_ids         = module.vpc.subnet_ids["database"]
  security_group_ids = [module.database_security_group.id]
  kms_key_arn        = module.kms.arn
  master_user        = { name = "root1", secret_arn = "arn:aws:secretsmanager:${local.region}:${local.account_id}:secret:shop-prod-ledger-AbCdEf" }
  iam_users          = ["ledger_app"]
  limitless          = { min_capacity = 16, max_capacity = 400, standby_copies = 1 }
}

module "orders_app_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application         = "shop"
  environment         = "prod"
  name                = "orders-app"
  trusted_services    = ["lambda.amazonaws.com"]
  managed_policy_arns = ["arn:aws:iam::aws:policy/service-role/AWSLambdaVPCAccessExecutionRole"]

  inline_policies = {
    log-in-to-cluster = { json = module.orders_database.connect_policy_json }
    log-in-to-proxy   = { json = module.orders_database.proxy.user_connect_policy_json["orders_app"] }
  }
}

output "orders_database_endpoints" {
  description = "Give them to the orders app: writer in any Region, writer and readers in this Region, the reports, and the proxy for functions."
  value = {
    global  = module.orders_database.global_endpoint
    writer  = module.orders_database.endpoint
    readers = module.orders_database.custom_endpoints["app"]
    reports = module.orders_database.custom_endpoints["reports"]
    proxy   = module.orders_database.proxy.endpoint
  }
}
