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
  region = "eu-central-1"
}

provider "aws" {
  alias  = "ireland"
  region = "eu-west-1"
}

locals {
  account_id     = "111122223333"
  region         = "eu-central-1"
  engine_version = "1.5.0.1"
  graph_logs     = "arn:aws:logs:${local.region}:${local.account_id}:log-group:/aws/neptune/shop-prod-graph"
  topic_arn      = "arn:aws:sns:${local.region}:${local.account_id}:shop-prod-graph-alerts"
}

data "aws_ec2_managed_prefix_list" "s3" {
  name = "com.amazonaws.${local.region}.s3"
}

module "vpc" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc?ref=<version>"

  application       = "shop"
  environment       = "prod"
  name              = "main"
  cidr_block        = "10.20.0.0/16"
  encryption        = "aws_key"
  gateway_endpoints = { s3 = { enabled = true } }

  subnets = {
    public = { type = "public", cidr_blocks = { eu-central-1a = "10.20.0.0/24", eu-central-1b = "10.20.1.0/24", eu-central-1c = "10.20.2.0/24" } }
    app    = { type = "isolated", cidr_blocks = { eu-central-1a = "10.20.16.0/20", eu-central-1b = "10.20.32.0/20", eu-central-1c = "10.20.48.0/20" } }
    graph  = { type = "isolated", cidr_blocks = { eu-central-1a = "10.20.64.0/24", eu-central-1b = "10.20.65.0/24", eu-central-1c = "10.20.66.0/24" } }
  }
}

module "app_security_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "recommendations"
  description = "Functions of the recommendations app"
  vpc_id      = module.vpc.id

  egress = {
    graph     = { security_group_id = module.graph_security_group.id, from_port = 8182 }
    analytics = { security_group_id = module.graph_security_group.id, from_port = 443 }
  }
}

module "graph_security_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "graph"
  description = "Neptune cluster of the recommendations app"
  vpc_id      = module.vpc.id

  ingress = {
    app       = { security_group_id = module.app_security_group.id, from_port = 8182 }
    analytics = { security_group_id = module.app_security_group.id, from_port = 443 }
  }

  egress = {
    s3 = { prefix_list_id = data.aws_ec2_managed_prefix_list.s3.id, from_port = 443 }
  }
}

module "fraud_security_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "graph-fraud"
  description = "Private endpoint of the fraud graph"
  vpc_id      = module.vpc.id

  ingress = {
    vpc = { cidr_ipv4 = "10.20.0.0/16", from_port = 443 }
  }
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "graph"

  service_principals = merge(
    {
      cloudwatch = {
        service            = "cloudwatch.amazonaws.com"
        actions            = ["kms:Decrypt", "kms:GenerateDataKey"]
        encryption_context = { "aws:sns:topicArn" = local.topic_arn }
      }

      rds_events = {
        service            = "events.rds.amazonaws.com"
        actions            = ["kms:Decrypt", "kms:GenerateDataKey"]
        encryption_context = { "aws:sns:topicArn" = local.topic_arn }
      }
    },
    {
      for type in ["audit", "slowquery"] : "logs_${type}" => {
        service            = "logs.${local.region}.amazonaws.com"
        actions            = ["kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey", "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey"]
        encryption_context = { "aws:logs:arn" = "${local.graph_logs}/${type}" }
      }
    },
  )
}

module "alerts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "graph-alerts"
  kms_key_arn = module.kms.arn

  publishers = {
    alarms    = "arn:aws:cloudwatch:${local.region}:${local.account_id}:alarm:shop-prod-*"
    clusters  = "arn:aws:rds:${local.region}:${local.account_id}:cluster:shop-prod-graph"
    instances = "arn:aws:rds:${local.region}:${local.account_id}:db:shop-prod-graph-*"
  }
}

module "graph_load_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = "shop"
  environment      = "prod"
  name             = "graph-load"
  trusted_services = ["rds.amazonaws.com"]

  inline_policies = {
    read-graph-files = {
      json = jsonencode({
        Version = "2012-10-17"
        Statement = [
          { Sid = "ListFiles", Effect = "Allow", Action = ["s3:ListBucket"], Resource = "arn:aws:s3:::shop-prod-graph-files" },
          { Sid = "ReadFiles", Effect = "Allow", Action = ["s3:GetObject"], Resource = "arn:aws:s3:::shop-prod-graph-files/*" },
        ]
      })
    }
  }
}

module "graph" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/neptune?ref=<version>"

  application    = "shop"
  environment    = "prod"
  name           = "graph-of-recommendations"
  cluster_name   = "shop-prod-graph"
  tags           = { Team = "recommendations" }
  engine_version = local.engine_version
  instance_class = "db.r6g.large"

  instances = {
    a       = {}
    b       = {}
    reports = { instance_class = "db.r6g.2xlarge", promotion_tier = 15 }
  }

  reader_auto_scaling = {
    max_readers = 6
    cpu_percent = 60
    scale_in    = true

    schedules = {
      morning = { expression = "cron(0 7 ? * MON-FRI *)", timezone = "Europe/Berlin", min = 3, max = 6 }
      evening = { expression = "cron(0 20 * * ? *)", timezone = "Europe/Berlin", min = 2, max = 3 }
    }
  }

  updates = {
    immediately = false
    auto_minor  = false
    allow_major = false
  }

  endpoints = {
    reports = { type = "any", instances = ["reports"] }
    apps    = { type = "reader", excluded_instances = ["reports"] }
  }

  subnet_ids            = module.vpc.subnet_ids["graph"]
  security_group_ids    = [module.graph_security_group.id]
  port                  = 8182
  public_access         = false
  encryption            = "customer_key"
  kms_key_arn           = module.kms.arn
  iam_login             = true
  associated_roles      = { load = module.graph_load_role.arn }
  io_optimized          = false
  backup_retention_days = 14
  backup_window         = "01:00-02:00"
  maintenance_window    = "sun:03:00-sun:04:00"
  deletion_protection   = true
  final_snapshot        = true
  global                = { create = true }

  parameters = {
    neptune_query_timeout            = "60000"
    neptune_slow_query_log_threshold = "2000"
    neptune_streams                  = "1"
    neptune_streams_expiry_days      = "3"
    neptune_result_cache             = "1"
  }

  logs = {
    create         = true
    types          = ["audit", "slowquery"]
    retention_days = 3
  }

  alarms = {
    create        = true
    sns_topic_arn = module.alerts.arn
    disabled      = ["queued_requests"]
    thresholds    = { cpu = 70, free_memory = 1073741824, global_lag = 60000 }
  }

  alerts = {
    operations = {
      sns_topic_arn = module.alerts.arn
      events        = ["failover", "failure", "maintenance", "notification", "recovery"]
      enabled       = true
    }
  }

  analytics_graphs = {
    similar = {
      id               = "g-0123456789"
      type             = "provisioned"
      private_endpoint = true
    }

    fraud = {
      id                 = "g-9876543210"
      type               = "session"
      subnet_ids         = module.vpc.subnet_ids["app"]
      security_group_ids = [module.fraud_security_group.id]
    }
  }

  analytics_import = {
    bucket_arn               = "arn:aws:s3:::shop-prod-graph-files"
    kms_key_arn              = module.kms.arn
    managed_policy_arns      = ["arn:aws:iam::${local.account_id}:policy/company-baseline"]
    permissions_boundary_arn = "arn:aws:iam::${local.account_id}:policy/company-boundary"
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
    graph = { type = "isolated", cidr_blocks = { eu-west-1a = "10.30.64.0/24", eu-west-1b = "10.30.65.0/24" } }
  }
}

module "graph_security_group_ireland" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"
  providers = { aws = aws.ireland }

  application = "shop"
  environment = "prod"
  name        = "graph"
  description = "Neptune cluster of the recommendations app"
  vpc_id      = module.vpc_ireland.id

  ingress = {
    vpc = { cidr_ipv4 = "10.30.0.0/16", from_port = 8182 }
  }
}

module "kms_ireland" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"
  providers = { aws = aws.ireland }

  application = "shop"
  environment = "prod"
  name        = "graph-ireland"
}

module "graph_ireland" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/neptune?ref=<version>"
  providers = { aws = aws.ireland }

  application        = "shop"
  environment        = "prod"
  name               = "graph-ireland"
  engine_version     = local.engine_version
  instance_class     = "db.r6g.large"
  subnet_ids         = module.vpc_ireland.subnet_ids["graph"]
  security_group_ids = [module.graph_security_group_ireland.id]
  kms_key_arn        = module.kms_ireland.arn
  global             = { id = module.graph.global_id }

  parameters = {
    neptune_query_timeout       = "60000"
    neptune_streams             = "1"
    neptune_streams_expiry_days = "3"
  }
}

module "recommendations_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application         = "shop"
  environment         = "prod"
  name                = "recommendations"
  trusted_services    = ["lambda.amazonaws.com"]
  managed_policy_arns = ["arn:aws:iam::aws:policy/service-role/AWSLambdaVPCAccessExecutionRole"]

  inline_policies = {
    use-graph  = { json = module.graph.writer_policy_json }
    load-graph = { json = module.graph.loader_policy_json }
    analyze    = { json = module.graph.analytics_reader_policy_json["similar"] }
    find-fraud = { json = module.graph.analytics_writer_policy_json["fraud"] }
  }
}

module "import_operator_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "graph-import"

  trusted_principals = {
    data-team = { arns = ["arn:aws:iam::${local.account_id}:role/data-team"] }
  }

  inline_policies = {
    import-graphs = { json = module.graph.analytics_import_policy_json }
  }
}

module "partner_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "partner-reads-graph"

  trusted_principals = {
    reports = { arns = ["arn:aws:iam::444455556666:role/reports"] }
  }

  inline_policies = {
    read-graph = { json = module.graph.reader_policy_json }
  }
}

module "office_security_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = "shop"
  environment = "dev"
  name        = "graph-test"
  description = "Neptune test cluster, only from the office"
  vpc_id      = module.vpc.id

  ingress = {
    office = { cidr_ipv4 = "203.0.113.0/24", from_port = 8182 }
  }
}

module "graph_test" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/neptune?ref=<version>"

  application         = "shop"
  environment         = "dev"
  name                = "graph-test"
  engine_version      = local.engine_version
  instance_class      = "db.serverless"
  instances           = { a = {} }
  serverless          = { min_capacity = 1, max_capacity = 4 }
  subnet_ids          = module.vpc.subnet_ids["public"]
  security_group_ids  = [module.office_security_group.id]
  public_access       = true
  encryption          = "aws_key"
  deletion_protection = false
  final_snapshot      = false
  restore             = { snapshot_id = "shop-test-graph" }
}

output "graph_endpoints" {
  description = "Host names for the app: the writer, all readers and the own endpoints."
  value       = { writer = module.graph.endpoint, readers = module.graph.reader_endpoint, custom = module.graph.custom_endpoints }
}

output "analytics" {
  description = "Host name of each graph for analysis, and the role for an import."
  value       = { endpoints = module.graph.analytics_endpoints, import_role = module.graph.analytics_import_role_arn }
}
