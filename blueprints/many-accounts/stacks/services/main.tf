data "aws_caller_identity" "current" {}

data "aws_partition" "current" {}

data "aws_region" "current" {}

locals {
  account_id = data.aws_caller_identity.current.account_id
  partition  = data.aws_partition.current.partition
  region     = data.aws_region.current.region
  dns_suffix = data.aws_partition.current.dns_suffix
  base_name  = "${var.application}-${var.environment}"

  tiers = { app = [4, 0], hub = [12, 4080] }
  cidr_blocks = {
    for tier, place in local.tiers : tier => { for index, zone in var.network.zones : zone => cidrsubnet(var.network.cidr_block, place[0], place[1] + index) }
  }

  # AWS decides by the behavior of the question, so there is no list to maintain.
  threats = { tunnels = "DNS_TUNNELING", random-names = "DGA", random-words = "DICTIONARY_DGA" }
  name_rules = {
    baseline = {
      rules = { for index, label in keys(local.threats) : label => { priority = 100 + index, action = "BLOCK", threat = local.threats[label], confidence = "HIGH" } }
    }
  }

  image_defaults = { keep_last = 50, pull_from = [for name in ["dev", "prod"] : var.account_ids[name]] }
  image_readers = {
    images = {
      principals = { AWS = [for name in ["dev", "prod"] : "arn:${local.partition}:iam::${var.account_ids[name]}:root"] }
      actions    = ["kms:Decrypt", "kms:DescribeKey"]
      conditions = [{ test = "StringLike", variable = "kms:ViaService", values = ["ecr.*.${local.dns_suffix}"] }]
    }
  }
}

module "key" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application             = var.application
  environment             = var.environment
  name                    = "services"
  deletion_window_in_days = 30

  key_policy_statements = merge(local.image_readers, {
    logs = {
      principals = { Service = ["logs.${local.region}.${local.dns_suffix}"] }
      actions    = ["kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey", "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey"]
      conditions = [{
        test     = "ArnLike"
        variable = "kms:EncryptionContext:aws:logs:arn"
        values   = ["arn:${local.partition}:logs:${local.region}:${local.account_id}:*"]
      }]
    }
    code = {
      principals = { Service = ["lambda.amazonaws.com"] }
      actions    = ["kms:GenerateDataKey", "kms:Decrypt"]
      conditions = [{
        test     = "ArnLike"
        variable = "kms:EncryptionContext:aws:lambda:FunctionArn"
        values   = ["arn:${local.partition}:lambda:${local.region}:${local.account_id}:function:${local.base_name}-*"]
      }]
    }
  })
}

module "key_second" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"
  providers = { aws = aws.second }

  application             = var.application
  environment             = var.environment
  name                    = "services"
  deletion_window_in_days = 30
  key_policy_statements   = local.image_readers
}

module "vpc" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "shared"
  cidr_block  = var.network.cidr_block
  ipam        = { pool_id = var.pool_ids["home-shared"] }
  kms_key_arn = module.key.arn

  subnets = {
    app = { type = "isolated", cidr_blocks = local.cidr_blocks["app"] }
    hub = { type = "isolated", cidr_blocks = local.cidr_blocks["hub"] }
  }

  gateway_endpoints = { s3 = { enabled = true } }
  flow_logs         = { cloudwatch = { retention_in_days = var.log_retention_in_days } }
}

module "to_hub" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/transit-gateway/vpc-attachment?ref=<version>"

  application        = var.application
  environment        = var.environment
  name               = "shared"
  transit_gateway_id = var.hub_ids.home
  vpc_id             = module.vpc.id
  subnet_ids         = module.vpc.subnet_ids_by_zone["hub"]
  routes = {
    route_table_ids         = { for tier in var.members_ready ? ["app"] : [] : tier => module.vpc.route_table_ids[tier] }
    destination_cidr_blocks = var.members_ready ? [var.address_plan["company"]] : []
  }
}

# One way to each AWS service for all accounts, in place of the same endpoints in every network.
module "endpoints" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc-endpoint?ref=<version>"

  application      = var.application
  environment      = var.environment
  name             = "aws"
  vpc_id           = module.vpc.id
  subnet_ids       = slice(module.vpc.subnet_ids["app"], 0, var.network.endpoint_zones)
  organization_ids = [var.organization.id]
  security_group   = { allowed_cidr_blocks = { company = var.address_plan["home"] } }
  endpoints        = { for service in var.shared_endpoints : replace(service, ".", "-") => { service = service } }
}

module "names" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/route53/zone?ref=<version>"
  providers = { aws = aws, aws.us_east_1 = aws.us_east_1 }

  application = var.application
  environment = var.environment
  name        = "internal"
  type        = "private"
  domain_name = "internal.${var.parent_zone.name}"
  main_vpc    = { id = module.vpc.id }
}

module "name_filter" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/route53/dns-firewall?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "names"
  rule_groups = local.name_rules
}

module "name_filter_second" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/route53/dns-firewall?ref=<version>"
  providers = { aws = aws.second }

  application = var.application
  environment = var.environment
  name        = "names"
  rule_groups = local.name_rules
}

module "dns" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/route53/profile?ref=<version>"

  application          = var.application
  environment          = var.environment
  name                 = "company"
  private_zones        = { internal = module.names.arn }
  firewall_rule_groups = { baseline = { arn = module.name_filter.rule_group_arns["baseline"], priority = 200 } }
  vpc_endpoints        = module.endpoints.arns
}

module "dns_second" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/route53/profile?ref=<version>"
  providers = { aws = aws.second }

  application          = var.application
  environment          = var.environment
  name                 = "company"
  private_zones        = { internal = module.names.arn }
  firewall_rule_groups = { baseline = { arn = module.name_filter_second.rule_group_arns["baseline"], priority = 200 } }
}

module "check_address" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/compute/lambda?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "check-address"
  description = "Says if a postal address can be right. Every account may ask."
  kms_key_arn = module.key.arn
  runtime     = "python3.14"
  memory_size = 256
  timeout     = 10
  logs        = { retention_in_days = var.log_retention_in_days }
  alarms      = { create = true, sns_topic_arn = var.alarm_topic_arn }
}

module "shared_apps" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc-lattice?ref=<version>"

  application     = var.application
  environment     = var.environment
  name            = "apps"
  service_network = { access = { organization_ids = [var.organization.id] } }

  services = {
    check-address = {
      access        = { organization_ids = [var.organization.id] }
      target_groups = { function = { type = "LAMBDA", targets = { live = { id = module.check_address.alias_arn } } } }
      listeners     = { https = { forward = { function = 100 } } }
    }
  }

  access_logs = { cloudwatch = { enabled = true, retention_in_days = var.log_retention_in_days } }
  kms_key_arn = module.key.arn
}

module "images" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/compute/ecr?ref=<version>"

  application  = var.application
  environment  = var.environment
  name         = "images"
  kms_key_arn  = module.key.arn
  defaults     = local.image_defaults
  repositories = { for name in var.images : replace(name, "/", "-") => { repository_name = name } }
}

module "images_second" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/compute/ecr?ref=<version>"
  providers = { aws = aws.second }

  application  = var.application
  environment  = var.environment
  name         = "images"
  kms_key_arn  = module.key_second.arn
  defaults     = local.image_defaults
  repositories = { for name in var.images : replace(name, "/", "-") => { repository_name = name } }
}

module "image_copies" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/account-settings/ecr?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "account"
  replication = { second = { regions = [var.second_region] } }

  depends_on = [module.images_second]
}

module "shares" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/ram?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "services"

  shares = {
    dns        = { resource_arns = [module.dns.arn], share_with = [var.organization.arn] }
    dns-second = { resource_arns = [module.dns_second.arn], share_with = [var.organization.arn], region = var.second_region }
    apps       = { resource_arns = [module.shared_apps.service_network_arn], share_with = [var.organization.arn] }
  }
}
