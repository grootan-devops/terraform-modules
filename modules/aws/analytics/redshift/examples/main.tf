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

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "warehouse"

  service_principals = {
    zero-etl = {
      service         = "redshift.amazonaws.com"
      actions         = ["kms:CreateGrant", "kms:Decrypt"]
      source_accounts = ["111122223333"]
      source_arns     = ["arn:aws:redshift:eu-west-1:111122223333:integration:*"]
    }
    alarms = {
      service         = "cloudwatch.amazonaws.com"
      actions         = ["kms:GenerateDataKey", "kms:Decrypt"]
      source_accounts = ["111122223333"]
    }
    alerts = {
      service         = "redshift.amazonaws.com"
      actions         = ["kms:GenerateDataKey", "kms:Decrypt"]
      source_accounts = ["111122223333"]
    }
  }

  key_policy_statements = {
    logs = {
      principals = { Service = ["logs.eu-west-1.amazonaws.com"] }
      actions    = ["kms:Decrypt", "kms:DescribeKey", "kms:Encrypt", "kms:GenerateDataKey", "kms:GenerateDataKeyWithoutPlaintext", "kms:ReEncryptFrom", "kms:ReEncryptTo"]
      conditions = [{ test = "ArnLike", variable = "kms:EncryptionContext:aws:logs:arn", values = ["arn:aws:logs:eu-west-1:111122223333:log-group:/aws/redshift/*"] }]
    }
  }
}

module "kms_spare" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"
  providers = { aws = aws.spare }

  application = "shop"
  environment = "prod"
  name        = "warehouse-spare"
}

module "vpc" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "warehouse"
  cidr_block  = "10.0.0.0/16"
  encryption  = "aws_key"

  subnets = {
    private = {
      type        = "private"
      cidr_blocks = { "eu-west-1a" = "10.0.10.0/24", "eu-west-1b" = "10.0.11.0/24", "eu-west-1c" = "10.0.12.0/24" }
    }
  }

  gateway_endpoints = { s3 = { enabled = true }, dynamodb = { enabled = true } }
}

module "security_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "warehouse"
  vpc_id      = module.vpc.id

  ingress = {
    sql = { cidr_ipv4 = "10.0.0.0/16", from_port = 5439, to_port = 5439, description = "SQL from the VPC" }
  }
}

module "alerts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "warehouse"
  kms_key_arn = module.kms.arn
  publishers  = { alarms = "arn:aws:cloudwatch:eu-west-1:111122223333:alarm:*" }

  policy_statements = {
    Redshift = {
      actions            = ["SNS:Publish"]
      service_principals = ["redshift.amazonaws.com"]
      conditions         = [{ test = "StringEquals", variable = "aws:SourceAccount", values = ["111122223333"] }]
    }
  }
}

module "files" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/standard?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "warehouse-files"
  kms_key_arn = module.kms.arn
}

module "report_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = "shop"
  environment      = "prod"
  name             = "reports"
  trusted_services = ["lambda.amazonaws.com"]

  inline_policies = {
    use-warehouse = { json = module.warehouse.client_policy_json }
  }
}

module "warehouse" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/analytics/redshift?ref=<version>"

  type           = "serverless"
  application    = "shop"
  environment    = "prod"
  name           = "reports"
  warehouse_name = "shop-reports"
  tags           = { Team = "data" }
  database_name  = "analytics"

  master_user = {
    name              = "warehouse_admin"
    secret_arn        = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:shop-prod-warehouse-AbCdEf"
    secret_version_id = null
    password_version  = 1
  }

  serverless = {
    base_capacity     = 8
    max_capacity      = 64
    price_performance = null
    custom_domain     = { name = "warehouse.example.com", certificate_arn = "arn:aws:acm:eu-west-1:111122223333:certificate/1e5c4d8f-9a2b-4c3d-8e4f-6a7b8c9d0e1f" }
  }

  max_query_seconds = 3600

  usage_limits = {
    warn = { type = "compute", amount = 400, period = "monthly", action = "metric" }
    stop = { type = "compute", amount = 40, period = "daily", action = "stop" }
  }

  subnet_ids         = values(module.vpc.subnet_ids_by_zone["private"])
  security_group_ids = [module.security_group.id]
  port               = 5439
  vpc_routing        = true
  public_access      = false

  endpoints = {
    offices = { subnet_ids = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"], security_group_ids = ["sg-0123456789abcdef0"] }
  }

  encryption     = "customer_key"
  kms_key_arn    = module.kms.arn
  case_sensitive = true
  fips           = false
  parameters     = { auto_mv = "true" }
  track          = "current"

  data_access = {
    buckets = {
      load   = { arn = module.files.arn, prefix = "load/" }
      unload = { arn = module.files.arn, prefix = "unload/", write = true }
    }

    read_databases           = ["shop_prod_bronze"]
    write_databases          = ["shop_prod_exports"]
    table_buckets            = { lake = { arn = "arn:aws:s3tables:eu-west-1:111122223333:bucket/shop-prod-lake", read = ["silver", "gold"] } }
    stream_arns              = ["arn:aws:kinesis:eu-west-1:111122223333:stream/shop-prod-clicks"]
    function_arns            = ["arn:aws:lambda:eu-west-1:111122223333:function:shop-prod-convert"]
    secret_arns              = ["arn:aws:secretsmanager:eu-west-1:111122223333:secret:shop-prod-orders-reader-AbCdEf"]
    model_arns               = ["arn:aws:bedrock:eu-west-1::foundation-model/amazon.nova-lite-v1:0"]
    kms_key_arns             = [module.kms.arn]
    lake_formation           = true
    statements               = { ReadQueue = { actions = ["sqs:GetQueueUrl"], resources = ["arn:aws:sqs:eu-west-1:111122223333:shop-prod-orders"] } }
    managed_policy_arns      = []
    permissions_boundary_arn = "arn:aws:iam::111122223333:policy/platform-boundary"
  }

  role_arns = ["arn:aws:iam::111122223333:role/finance-files"]

  integrations = {
    carts = { source_arn = "arn:aws:dynamodb:eu-west-1:111122223333:table/shop-prod-carts" }
  }

  allowed_sources = {
    arns         = ["arn:aws:rds:eu-west-1:111122223333:cluster:shop-prod-orders"]
    creator_arns = ["arn:aws:iam::444455556666:root"]
  }

  shares          = { sales = { share = "sales", account_id = "444455556666", writes = false } }
  received_shares = { stock = { arn = "arn:aws:redshift:eu-west-1:444455556666:datashare:2f6b1c3d-1111-4222-8333-444455556666/stock" } }
  snapshots       = { before-upgrade = 30 }
  backup          = { plan_id = "0a1b2c3d-1111-2222-3333-444455556666", role_arn = "arn:aws:iam::111122223333:role/backup" }

  logs = { create = true, types = ["connectionlog", "userlog"], retention_days = 3 }

  alarms = {
    create        = true
    sns_topic_arn = module.alerts.arn
    disabled      = ["connections"]
    thresholds    = { queries_failed = 20 }
  }
}

module "finance" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/analytics/redshift?ref=<version>"

  type        = "cluster"
  application = "shop"
  environment = "prod"
  name        = "finance"
  kms_key_arn = module.kms.arn

  cluster = {
    node_type             = "rg.xlarge"
    nodes                 = 2
    multi_az              = false
    change_zone           = true
    maintenance_window    = "sun:03:00-sun:04:00"
    backup_retention_days = 14
    manual_snapshot_days  = 180
    backup_schedule       = ["rate(12 hours)"]
    backup_copy           = { region = "eu-central-1", kms_key_arn = module.kms_spare.arn, retention_days = 7, manual_snapshot_days = 90 }
    final_snapshot        = true
    endpoint_accounts     = { partner = { account_id = "444455556666", vpc_ids = ["vpc-0123456789abcdef0"] } }

    schedules = {
      evening = { action = "pause", schedule = "cron(0 20 ? * MON-FRI *)", enabled = true }
      morning = { action = "resume", schedule = "cron(0 5 ? * MON-FRI *)", start_time = "2027-01-01T00:00:00Z", end_time = "2027-12-31T00:00:00Z" }
    }

    schedule_role = {
      managed_policy_arns      = []
      permissions_boundary_arn = "arn:aws:iam::111122223333:policy/platform-boundary"
    }
  }

  master_user = {
    name       = "finance_admin"
    secret_arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:shop-prod-finance-AbCdEf"
  }

  subnet_ids         = values(module.vpc.subnet_ids_by_zone["private"])
  security_group_ids = [module.security_group.id]
  data_access        = { buckets = { load = { arn = module.files.arn, prefix = "finance/" } }, kms_key_arns = [module.kms.arn] }
  usage_limits       = { extra = { type = "concurrency_scaling", amount = 60, period = "daily", action = "stop" } }
  logs               = { create = true, types = ["connectionlog"] }

  alarms = {
    create        = true
    sns_topic_arn = module.alerts.arn
    thresholds    = { cpu = 90 }
  }

  alerts = {
    team = { sns_topic_arn = module.alerts.arn, events = ["management", "monitoring"], severity = "ERROR", enabled = true }
  }
}
