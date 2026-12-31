data "aws_caller_identity" "current" {}

data "aws_partition" "current" {}

data "aws_region" "current" {}

data "aws_ec2_managed_prefix_list" "gateway" {
  for_each = toset(local.gateway_services)
  name     = "com.amazonaws.${local.region}.${each.key}"
}

locals {
  account_id = data.aws_caller_identity.current.account_id
  partition  = data.aws_partition.current.partition
  region     = data.aws_region.current.region
  topic_arn  = "arn:${local.partition}:sns:${local.region}:${local.account_id}:${var.application}-${var.environment}-alarms"

  tiers = { app = 0, database = 8 }
  cidr_blocks = {
    for tier, first in local.tiers : tier => { for index, zone in var.zones : zone => cidrsubnet(var.cidr_block, 4, first + index) }
  }

  gateway_services = concat(["s3"], contains(var.uses, "items") ? ["dynamodb"] : [])

  # The proxy has a group of its own, because it also talks to the database.
  ports          = { postgres = 5432, documents = 27017, graph = 8182, memory = 6379, items = 9111, wide-tables = 9142, search = 443 }
  database_ports = { for word, port in local.ports : word => port if contains(var.uses, word) }
  proxy_on       = contains(var.uses, "postgres-proxy")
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
    # DocumentDB and Neptune send their events with the service of RDS.
    database_events = {
      service            = "events.rds.amazonaws.com"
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

  # No tier has a way to the internet, and nothing from there comes in.
  subnets = {
    app      = { type = "isolated", cidr_blocks = local.cidr_blocks["app"] }
    database = { type = "isolated", cidr_blocks = local.cidr_blocks["database"] }
  }

  gateway_endpoints = { s3 = { enabled = true }, dynamodb = { enabled = contains(var.uses, "items") } }
  flow_logs         = { cloudwatch = { retention_in_days = var.log_retention_in_days } }
  alarms            = { create = var.alarms, sns_topic_arn = module.alarm_topic.arn }
}

module "private_endpoints" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc-endpoint?ref=<version>"
  count  = length(var.private_endpoints) > 0 || contains(var.uses, "wide-tables") ? 1 : 0

  application    = var.application
  environment    = var.environment
  name           = "aws"
  vpc_id         = module.vpc.id
  subnet_ids     = slice(module.vpc.subnet_ids["app"], 0, var.endpoint_zones)
  security_group = { ids = { endpoints = module.endpoints_group.id } }
  alarms         = { create = var.alarms, sns_topic_arn = module.alarm_topic.arn }

  endpoints = merge(
    { for service in var.private_endpoints : replace(service, ".", "-") => { service = service } },
    { for word in var.uses : word => { service = "cassandra", security_group_ids = { cassandra = module.database_group[word].id } } if word == "wide-tables" },
  )
}

module "apps_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "apps"
  description = "Apps that use the databases"
  vpc_id      = module.vpc.id

  egress = merge(
    { for word, port in local.database_ports : word => { security_group_id = module.database_group[word].id, from_port = port, to_port = port } },
    { for service in local.gateway_services : service => { prefix_list_id = data.aws_ec2_managed_prefix_list.gateway[service].id, from_port = 443, to_port = 443 } },
    { for group in module.proxy_group : "postgres-proxy" => { security_group_id = group.id, from_port = 5432, to_port = 5432 } },
    { endpoints = { security_group_id = module.endpoints_group.id, from_port = 443, to_port = 443 } },
  )
}

module "endpoints_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "endpoints"
  description = "Private endpoints of AWS services"
  vpc_id      = module.vpc.id
  ingress     = { apps = { security_group_id = module.apps_group.id, from_port = 443, to_port = 443 } }
}

module "database_group" {
  source   = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"
  for_each = local.database_ports

  application = var.application
  environment = var.environment
  name        = each.key
  vpc_id      = module.vpc.id

  ingress = merge(
    { apps = { security_group_id = module.apps_group.id, from_port = each.value, to_port = each.value } },
    each.key == "postgres" && local.proxy_on ? { proxy = { security_group_id = module.proxy_group[0].id, from_port = 5432, to_port = 5432 } } : {},
  )
}

module "proxy_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"
  count  = local.proxy_on ? 1 : 0

  application = var.application
  environment = var.environment
  name        = "postgres-proxy"
  vpc_id      = module.vpc.id
  ingress     = { apps = { security_group_id = module.apps_group.id, from_port = 5432, to_port = 5432 } }
  egress      = { database = { security_group_id = module.database_group["postgres"].id, from_port = 5432, to_port = 5432 } }
}

module "alarm_topic" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "alarms"
  kms_key_arn = module.key.arn
  publishers  = { alarms = "arn:${local.partition}:cloudwatch:${local.region}:${local.account_id}:alarm:*" }

  policy_statements = {
    Events = {
      actions            = ["SNS:Publish"]
      service_principals = ["events.amazonaws.com", "events.rds.amazonaws.com"]
      conditions         = [{ test = "StringEquals", variable = "aws:SourceAccount", values = [local.account_id] }]
    }
  }

  subscriptions = var.alarm_email == null ? {} : { mail = { protocol = "email", endpoint = var.alarm_email } }
}
