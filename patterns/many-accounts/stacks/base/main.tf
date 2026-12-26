data "aws_caller_identity" "current" {}

data "aws_partition" "current" {}

data "aws_region" "current" {}

locals {
  account_id = data.aws_caller_identity.current.account_id
  partition  = data.aws_partition.current.partition
  region     = data.aws_region.current.region
  topic_arn  = "arn:${local.partition}:sns:${local.region}:${local.account_id}:${var.application}-${var.environment}-alarms"

  # Bits and first number of each range: big ones for things, and a very small one for the way to the hub.
  tiers = { public = [4, 0], app = [4, 4], database = [4, 8], hub = [12, 4080] }
  cidr_blocks = {
    for tier, place in local.tiers : tier => { for index, zone in var.network.zones : zone => cidrsubnet(var.network.cidr_block, place[0], place[1] + index) }
  }
}

module "key" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application             = var.application
  environment             = var.environment
  name                    = "base"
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

module "vpc" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "main"
  cidr_block  = var.network.cidr_block
  ipam        = { pool_id = var.pool_id }
  kms_key_arn = module.key.arn

  subnets = {
    public   = { type = "public", cidr_blocks = local.cidr_blocks["public"] }
    app      = { type = "private", cidr_blocks = local.cidr_blocks["app"] }
    database = { type = "isolated", cidr_blocks = local.cidr_blocks["database"] }
    hub      = { type = "isolated", cidr_blocks = local.cidr_blocks["hub"] }
  }

  nat = {
    mode = var.network.nat_mode
    zone = var.network.nat_mode == "single_zone" ? var.network.zones[0] : null
  }

  gateway_endpoints = { s3 = { enabled = true }, dynamodb = { enabled = true } }
  flow_logs         = { cloudwatch = { retention_in_days = var.log_retention_in_days } }
  alarms            = { create = var.alarms, sns_topic_arn = module.alarm_topic.arn }
}

# Several accounts, one Region: the hub is in the network account, and that account decides who meets whom.
module "to_hub" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/transit-gateway/vpc-attachment?ref=<version>"

  application        = var.application
  environment        = var.environment
  name               = "main"
  transit_gateway_id = var.hub_id
  vpc_id             = module.vpc.id
  subnet_ids         = module.vpc.subnet_ids_by_zone["hub"]
  routes = {
    route_table_ids         = { for tier in var.members_ready ? ["app", "database"] : [] : tier => module.vpc.route_table_ids[tier] }
    destination_cidr_blocks = var.members_ready ? [var.company_cidr_block] : []
  }
}

module "names" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/route53/profile?ref=<version>"

  application      = var.application
  environment      = var.environment
  name             = "company"
  existing_profile = { id = var.dns_profile_id }
  vpcs             = { main = module.vpc.id }
}

module "shared_apps" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc-endpoint?ref=<version>"
  count  = var.shared_apps_arn == null ? 0 : 1

  application = var.application
  environment = var.environment
  name        = "shared-apps"
  vpc_id      = module.vpc.id
  subnet_ids  = module.vpc.subnet_ids["app"]

  endpoints = {
    apps = {
      type               = "ServiceNetwork"
      service_network    = { arn = var.shared_apps_arn }
      security_group_ids = { apps = module.shared_apps_group[0].id }
      private_dns        = { enabled = true }
    }
  }
}

module "public_zone" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/route53/zone?ref=<version>"
  providers = { aws = aws, aws.us_east_1 = aws.us_east_1 }
  count     = var.domain_name == null ? 0 : 1

  application = var.application
  environment = var.environment
  name        = "shop"
  type        = "public"
  domain_name = var.domain_name
}

# The security account may look at metrics, logs and traces here. It can change nothing.
module "look" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/observability/cloudwatch/cross-account-observability?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "company"
  links       = { security = { sink_arn = var.sink_arn, share = ["metrics", "logs", "traces"] } }
}

#trivy:ignore:AWS-0104 #trivy:ignore:AWS-0107
module "load_balancer_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "load-balancer"
  vpc_id      = module.vpc.id

  ingress = {
    https   = { cidr_ipv4 = "0.0.0.0/0", from_port = 443, to_port = 443, description = "Customers" }
    http    = { cidr_ipv4 = "0.0.0.0/0", from_port = 80, to_port = 80, description = "Customers, only for the redirect to HTTPS" }
    partner = { security_group_id = module.partner_group.id, from_port = 443, to_port = 443 }
  }
  egress = { app = { security_group_id = module.app_group.id, from_port = var.app_port, to_port = var.app_port } }
}

module "partner_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "partner"
  vpc_id      = module.vpc.id
  egress      = { shop = { security_group_id = module.load_balancer_group.id, from_port = 443, to_port = 443 } }
}

#trivy:ignore:AWS-0104
module "app_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "app"
  vpc_id      = module.vpc.id

  ingress = { load_balancer = { security_group_id = module.load_balancer_group.id, from_port = var.app_port, to_port = var.app_port } }
  egress = merge(
    {
      https    = { cidr_ipv4 = "0.0.0.0/0", from_port = 443, to_port = 443, description = "AWS, shared apps and partners" }
      database = { security_group_id = module.database_group.id, from_port = 5432, to_port = 5432 }
    },
    # Writes go to the database of the first Region, over both hubs.
    var.first_database_cidr_block == null ? {} : {
      first_database = { cidr_ipv4 = var.first_database_cidr_block, from_port = 5432, to_port = 5432, description = "Main database, in the first Region" }
    },
    var.office_cidr_block == null ? {} : {
      office = { cidr_ipv4 = var.office_cidr_block, from_port = var.office_port, to_port = var.office_port, description = "Back office" }
    },
  )
}

module "database_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "database"
  vpc_id      = module.vpc.id

  ingress = merge(
    { app = { security_group_id = module.app_group.id, from_port = 5432, to_port = 5432 } },
    { for name, range in var.database_guests : name => { cidr_ipv4 = range, from_port = 5432, to_port = 5432, description = "From the network ${name}" } },
  )
}

module "shared_apps_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"
  count  = var.shared_apps_arn == null ? 0 : 1

  application = var.application
  environment = var.environment
  name        = "shared-apps"
  vpc_id      = module.vpc.id
  ingress     = { app = { security_group_id = module.app_group.id, from_port = 443, to_port = 443 } }
}
