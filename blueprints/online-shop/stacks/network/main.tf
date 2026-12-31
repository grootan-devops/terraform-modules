data "aws_caller_identity" "current" {}

data "aws_partition" "current" {}

data "aws_region" "current" {}

data "aws_ec2_managed_prefix_list" "cloudfront" {
  name = "com.amazonaws.global.cloudfront.origin-facing"
}

locals {
  account_id = data.aws_caller_identity.current.account_id
  partition  = data.aws_partition.current.partition
  region     = data.aws_region.current.region
  topic_arn  = "arn:${local.partition}:sns:${local.region}:${local.account_id}:${var.application}-${var.environment}-alarms"
  warehouse  = var.connect_warehouse ? var.warehouse : null

  tiers = { public = 0, app = 4, database = 8 }
  cidr_blocks = {
    for tier, first in local.tiers : tier => { for index, zone in var.zones : zone => cidrsubnet(var.cidr_block, 4, first + index) }
  }

  internet = { cidr_ipv4 = "0.0.0.0/0", from_port = 443, to_port = 443, description = "AWS services, images and partners" }
}

module "key" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application             = var.application
  environment             = var.environment
  name                    = "network"
  deletion_window_in_days = var.protect ? 30 : 7

  service_principals = {
    alarms = {
      service         = "cloudwatch.amazonaws.com"
      actions         = ["kms:GenerateDataKey", "kms:Decrypt"]
      source_accounts = [local.account_id]
    }
    alerts = {
      service            = "events.amazonaws.com"
      actions            = ["kms:GenerateDataKey", "kms:Decrypt"]
      encryption_context = { "aws:sns:topicArn" = local.topic_arn }
    }
  }

  key_policy_statements = {
    logs = {
      principals = { Service = ["logs.${local.region}.${data.aws_partition.current.dns_suffix}"] }
      actions    = ["kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey", "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey"]
      conditions = [{
        test     = "ArnLike"
        variable = "kms:EncryptionContext:aws:logs:arn"
        values   = ["arn:${local.partition}:logs:${local.region}:${local.account_id}:log-group:/aws/vpc/${var.application}-${var.environment}-*"]
      }]
    }
  }
}

module "vpc" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "main"
  cidr_block  = var.cidr_block
  kms_key_arn = module.key.arn

  subnets = {
    public   = { type = "public", cidr_blocks = local.cidr_blocks["public"] }
    app      = { type = "private", cidr_blocks = local.cidr_blocks["app"] }
    database = { type = "isolated", cidr_blocks = local.cidr_blocks["database"] }
  }

  nat = {
    mode = var.nat_mode
    zone = var.nat_mode == "single_zone" ? var.zones[0] : null
  }

  gateway_endpoints = { s3 = { enabled = true }, dynamodb = { enabled = true } }
  flow_logs         = { cloudwatch = { retention_in_days = var.log_retention_in_days } }
  alarms            = { create = var.alarms, sns_topic_arn = module.alarm_topic.arn }
}

module "private_endpoints" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc-endpoint?ref=<version>"
  count  = length(var.private_endpoints) == 0 ? 0 : 1

  application    = var.application
  environment    = var.environment
  name           = "aws"
  vpc_id         = module.vpc.id
  subnet_ids     = slice(module.vpc.subnet_ids["app"], 0, var.endpoint_zones)
  security_group = { allowed_cidr_blocks = { network = var.cidr_block } }
  endpoints      = { for service in var.private_endpoints : replace(service, ".", "-") => { service = service } }
}

module "load_balancer_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "load-balancer"
  vpc_id      = module.vpc.id

  ingress = merge(
    {
      cloudfront = { prefix_list_id = data.aws_ec2_managed_prefix_list.cloudfront.id, from_port = 443, to_port = 443, description = "Customers, only through CloudFront" }
      team       = { security_group_id = module.team_group.id, from_port = 443, to_port = 443 }
    },
    local.warehouse == null ? {} : {
      warehouse = { cidr_ipv4 = local.warehouse.cidr_block, from_port = 443, to_port = 443, description = "Scanners of the warehouse" }
    },
  )
  egress = { app = { security_group_id = module.app_group.id, from_port = var.app_port, to_port = var.app_port } }
}

#trivy:ignore:AWS-0104
module "app_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "app"
  vpc_id      = module.vpc.id

  ingress = { load_balancer = { security_group_id = module.load_balancer_group.id, from_port = var.app_port, to_port = var.app_port } }
  egress = {
    https    = local.internet
    proxy    = { security_group_id = module.proxy_group.id, from_port = 5432, to_port = 5432 }
    database = { security_group_id = module.database_group.id, from_port = 5432, to_port = 5432 }
    cache    = { security_group_id = module.cache_group.id, from_port = 6379, to_port = 6380 }
    files    = { security_group_id = module.files_group.id, from_port = 2049, to_port = 2049 }
    labels   = { security_group_id = module.servers_group.id, from_port = var.label_port, to_port = var.label_port }
  }
}

#trivy:ignore:AWS-0104
module "functions_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "functions"
  vpc_id      = module.vpc.id

  egress = {
    https    = local.internet
    proxy    = { security_group_id = module.proxy_group.id, from_port = 5432, to_port = 5432 }
    database = { security_group_id = module.database_group.id, from_port = 5432, to_port = 5432 }
  }
}

#trivy:ignore:AWS-0104
module "servers_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "servers"
  vpc_id      = module.vpc.id

  ingress = { app = { security_group_id = module.app_group.id, from_port = var.label_port, to_port = var.label_port } }
  egress = {
    https = local.internet
    files = { security_group_id = module.files_group.id, from_port = 2049, to_port = 2049 }
  }
}

module "team_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "team"
  vpc_id      = module.vpc.id

  egress = {
    https     = { cidr_ipv4 = var.cidr_block, from_port = 443, to_port = 443, description = "Shop and Kubernetes" }
    warehouse = { cidr_ipv4 = var.cidr_block, from_port = 5439, to_port = 5439, description = "Data warehouse" }
    names     = { cidr_ipv4 = "${cidrhost(var.cidr_block, 2)}/32", protocol = "udp", from_port = 53, to_port = 53, description = "Private names" }
  }
}

module "proxy_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "database-proxy"
  vpc_id      = module.vpc.id

  ingress = {
    app       = { security_group_id = module.app_group.id, from_port = 5432, to_port = 5432 }
    functions = { security_group_id = module.functions_group.id, from_port = 5432, to_port = 5432 }
  }
  egress = { database = { security_group_id = module.database_group.id, from_port = 5432, to_port = 5432 } }
}

module "database_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "database"
  vpc_id      = module.vpc.id

  ingress = {
    app       = { security_group_id = module.app_group.id, from_port = 5432, to_port = 5432 }
    functions = { security_group_id = module.functions_group.id, from_port = 5432, to_port = 5432 }
    proxy     = { security_group_id = module.proxy_group.id, from_port = 5432, to_port = 5432 }
  }
}

module "cache_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "cache"
  vpc_id      = module.vpc.id
  ingress     = { app = { security_group_id = module.app_group.id, from_port = 6379, to_port = 6380 } }
}

module "files_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "files"
  vpc_id      = module.vpc.id

  ingress = {
    app     = { security_group_id = module.app_group.id, from_port = 2049, to_port = 2049 }
    servers = { security_group_id = module.servers_group.id, from_port = 2049, to_port = 2049 }
  }
}

module "reports_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "reports"
  vpc_id      = module.vpc.id
  ingress     = { team = { security_group_id = module.team_group.id, from_port = 5439, to_port = 5439 } }
}

module "alarm_topic" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "alarms"
  kms_key_arn = module.key.arn
  publishers  = { alarms = "arn:${local.partition}:cloudwatch:${local.region}:${local.account_id}:alarm:*" }

  policy_statements = {
    EventBridge = {
      actions            = ["SNS:Publish"]
      service_principals = ["events.amazonaws.com"]
      conditions         = [{ test = "StringEquals", variable = "aws:SourceAccount", values = [local.account_id] }]
    }
  }

  subscriptions = var.alarm_email == null ? {} : { mail = { protocol = "email", endpoint = var.alarm_email } }
}
