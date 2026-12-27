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
        values = [
          "arn:aws:logs:${local.region}:${local.account_id}:log-group:/aws/rds/*/shop-prod-orders*",
          "arn:aws:logs:${local.region}:${local.account_id}:log-group:/aws/rds/instance/shop-prod-billing*",
          "arn:aws:logs:${local.region}:${local.account_id}:log-group:/aws/rds/instance/shop-prod-erp*",
        ]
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
    secrets                     = { reports = { arn = "${local.secrets}:shop-prod-reports-AbCdEf", iam_login = false, kms_key_arn = module.kms.arn } }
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
  subnet_ids            = module.vpc.subnet_ids["database"]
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
  subnet_ids         = module.vpc.subnet_ids["database"]
  security_group_ids = ["sg-0a1b2c3d4e5f60001"]
  kms_key_arn        = module.kms.arn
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

module "backup_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = "shop"
  environment      = "prod"
  name             = "billing-backups"
  description      = "Lets the billing database read and write .bak files in its bucket."
  trusted_services = ["rds.amazonaws.com"]

  trust_conditions = {
    "rds.amazonaws.com" = {
      source_accounts = ["111122223333"]
      source_arns     = ["arn:aws:rds:us-east-1:111122223333:db:shop-prod-billing", "arn:aws:rds:us-east-1:111122223333:og:shop-prod-billing-*"]
    }
  }

  inline_policies = {
    backups = {
      json = jsonencode({
        Version = "2012-10-17"
        Statement = [
          { Sid = "FindBucket", Effect = "Allow", Action = ["s3:ListBucket", "s3:GetBucketLocation"], Resource = "arn:aws:s3:::shop-prod-billing-backups" },
          { Sid = "UseFiles", Effect = "Allow", Action = ["s3:GetObjectAttributes", "s3:GetObject", "s3:PutObject", "s3:ListMultipartUploadParts", "s3:AbortMultipartUpload"], Resource = "arn:aws:s3:::shop-prod-billing-backups/*" },
        ]
      })
    }
  }
}

module "billing_database" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/rds/instance?ref=<version>"

  application        = "shop"
  environment        = "prod"
  name               = "billing"
  engine             = "sqlserver-se"
  engine_version     = "16.00"
  license_model      = "license-included"
  instance_class     = "db.r7i.xlarge"
  subnet_ids         = module.vpc.subnet_ids["database"]
  security_group_ids = ["sg-0a1b2c3d4e5f60001"]
  kms_key_arn        = module.kms.arn
  storage            = { size_gb = 200, iops = 6000, throughput = 250 }
  logs               = { create = true, types = ["error", "agent"] }
  parameters         = { "max degree of parallelism" = "4" }

  master_user = {
    name       = "billingadmin"
    secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop-prod-billing-db-AbCdEf"
  }

  domain = {
    directory_id = "d-1234567890"
    role_arn     = "arn:aws:iam::111122223333:role/shop-prod-rds-directory"
  }

  options = {
    SQLSERVER_BACKUP_RESTORE = { settings = { IAM_ROLE_ARN = module.backup_role.arn } }
    SQLSERVER_AUDIT          = { settings = { PUBLISH_TO_CLOUDWATCH = "true" } }
  }

  sql_server = {
    collation = "Latin1_General_CI_AS"
    time_zone = "W. Europe Standard Time"
  }
}

module "ledger_database" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/rds/instance?ref=<version>"

  application        = "shop"
  environment        = "prod"
  name               = "ledger"
  engine             = "db2-se"
  engine_version     = "12.1"
  license_model      = "bring-your-own-license"
  instance_class     = "db.r7i.large"
  database_name      = "ledger"
  subnet_ids         = module.vpc.subnet_ids["database"]
  security_group_ids = [module.ledger_security_group.id]
  kms_key_arn        = module.kms.arn

  master_user = {
    name       = "ledgeradmin"
    secret_arn = "${local.secrets}:shop-prod-ledger-db-AbCdEf"
  }

  db2 = {
    customer_id = "1234567"
    site_id     = "1234567890"
    tls_port    = 50443
    time_zone   = "Europe/Berlin"
  }
}

module "ledger_security_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "ledger-database"
  vpc_id      = module.vpc.id
  ingress     = { app = { security_group_id = module.app_security_group.id, from_port = 50443 } }
}
