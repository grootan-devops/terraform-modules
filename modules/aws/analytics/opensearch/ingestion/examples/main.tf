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

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "search"

  key_policy_statements = {
    logs = {
      principals = { Service = ["logs.eu-west-1.amazonaws.com"] }
      actions    = ["kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey", "kms:DescribeKey"]
      conditions = [{ test = "ArnLike", variable = "kms:EncryptionContext:aws:logs:arn", values = ["arn:aws:logs:eu-west-1:111122223333:*"] }]
    }
  }

  service_principals = {
    alarms = {
      service         = "cloudwatch.amazonaws.com"
      actions         = ["kms:GenerateDataKey", "kms:Decrypt"]
      source_accounts = ["111122223333"]
    }
  }
}

module "vpc" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "search"
  cidr_block  = "10.0.0.0/16"
  encryption  = "aws_key"

  subnets = {
    private = {
      type        = "private"
      cidr_blocks = { "eu-west-1a" = "10.0.10.0/24", "eu-west-1b" = "10.0.11.0/24" }
    }
  }
}

module "security_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "ingestion"
  vpc_id      = module.vpc.id

  ingress = {
    https = { cidr_ipv4 = "10.0.0.0/16", from_port = 443, to_port = 443, description = "Apps that send records" }
  }
}

module "endpoints" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc-endpoint?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "search"
  vpc_id      = module.vpc.id
  subnet_ids  = module.vpc.subnet_ids["private"]

  security_group = {
    allowed_cidr_blocks = { vpc = "10.0.0.0/16" }
  }

  endpoints = {
    search = { service = "aoss-data" }
  }
}

module "files" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/standard?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "search-files"
  kms_key_arn = module.kms.arn
}

module "orders_stream" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/analytics/kinesis?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "orders"
  kms_key_arn = module.kms.arn
}

module "alerts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "ingestion"
  kms_key_arn = module.kms.arn
  publishers  = { alarms = "arn:aws:cloudwatch:eu-west-1:111122223333:alarm:*" }
}

module "search" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/analytics/opensearch/serverless?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "orders"
  type        = "search"
  kms_key_arn = module.kms.arn
  network     = { vpc_endpoint_ids = [module.endpoints.ids["search"]] }

  writer_arns = {
    orders = module.orders.role_arn
    events = module.events.role_arn
  }
}

module "events" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/analytics/opensearch/ingestion?ref=<version>"

  application       = "shop"
  environment       = "prod"
  name              = "events"
  tags              = { Team = "search" }
  encryption        = "customer_key"
  kms_key_arn       = module.kms.arn
  source_data       = { http = { path = "/events" } }
  units             = { min = 2, max = 8 }
  persistent_buffer = true

  processors = jsonencode([
    { date = { from_time_received = true, destination = "@timestamp" } },
    { delete_entries = { with_keys = ["password", "card_number"] } },
  ])

  sink = {
    collection = {
      arn      = module.search.arn
      endpoint = module.search.endpoint
      name     = module.search.name
      index    = "events"
      public   = false
    }

    s3 = {
      bucket_arn  = module.files.arn
      path        = "events/%%{yyyy}/%%{MM}/%%{dd}/"
      format      = "ndjson"
      compression = "gzip"
      seconds     = 300
      kms_key_arn = module.kms.arn
    }
  }

  failed_records = { bucket_arn = module.files.arn, path = "failed/events/", kms_key_arn = module.kms.arn }

  network = {
    subnet_ids         = module.vpc.subnet_ids["private"]
    security_group_ids = [module.security_group.id]
    public             = false
  }

  extra_vpcs = {
    tools = { subnet_ids = ["subnet-0123456789abcdef2"], security_group_ids = ["sg-0123456789abcdef2"] }
  }

  allowed_account_ids = ["444455556666"]

  pipeline_role = {
    managed_policy_arns      = []
    permissions_boundary_arn = "arn:aws:iam::111122223333:policy/platform-boundary"
  }

  logs = { create = true, retention_in_days = 3 }

  alarms = {
    create        = true
    sns_topic_arn = module.alerts.arn
    disabled      = ["refused_documents"]
    thresholds    = { failed_records = 10 }
  }
}

module "orders" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/analytics/opensearch/ingestion?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "orders"
  kms_key_arn = module.kms.arn

  source_data = {
    kinesis = { stream_arn = module.orders_stream.arn, format = "json", kms_key_arn = module.kms.arn }
  }

  sink = {
    collection = {
      arn         = module.search.arn
      endpoint    = module.search.endpoint
      name        = module.search.name
      index       = "orders"
      document_id = "$${order_id}"
    }
  }

  failed_records = { bucket_arn = module.files.arn, path = "failed/orders/", kms_key_arn = module.kms.arn }
}

module "documents" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/analytics/opensearch/ingestion?ref=<version>"

  application   = "shop"
  environment   = "prod"
  name          = "documents"
  pipeline_name = "shop-prod-documents"
  kms_key_arn   = module.kms.arn

  definition = yamlencode({
    version = "2"
    documents = {
      source = { http = { path = "/documents" } }
      route  = [{ invoices = "/type == \"invoice\"" }]
      sink = [
        { s3 = {
          bucket     = module.files.name
          object_key = { path_prefix = "documents/" }
          routes     = ["invoices"]
          threshold  = { event_collect_timeout = "300s" }
          codec      = { ndjson = null }
          aws        = { region = "eu-west-1" }
        } },
      ]
    }
  })

  access = {
    WriteDocuments = { actions = ["s3:PutObject"], resources = ["${module.files.arn}/documents/*"] }
    UseKey         = { actions = ["kms:Decrypt", "kms:GenerateDataKey"], resources = [module.kms.arn] }
  }

  network = {
    subnet_ids         = module.vpc.subnet_ids["private"]
    security_group_ids = [module.security_group.id]
  }
}
