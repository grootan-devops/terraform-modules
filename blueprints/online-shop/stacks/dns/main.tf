data "aws_caller_identity" "current" {}

data "aws_partition" "current" {}

data "aws_region" "current" {}

locals {
  account_id = data.aws_caller_identity.current.account_id
  partition  = data.aws_partition.current.partition
  region     = data.aws_region.current.region
  warehouse  = var.connect_warehouse ? var.warehouse : null

  # AWS decides by the behavior of the question, so there is no list to maintain.
  threats = { tunnels = "DNS_TUNNELING", random-names = "DGA", random-words = "DICTIONARY_DGA" }
}

module "key" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application             = var.application
  environment             = var.environment
  name                    = "dns"
  deletion_window_in_days = var.protect ? 30 : 7

  key_policy_statements = {
    logs = {
      principals = { Service = ["logs.${local.region}.${data.aws_partition.current.dns_suffix}"] }
      actions    = ["kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey", "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey"]
      conditions = [{
        test     = "ArnLike"
        variable = "kms:EncryptionContext:aws:logs:arn"
        values   = ["arn:${local.partition}:logs:${local.region}:${local.account_id}:log-group:/aws/vendedlogs/route53resolver/${var.application}-${var.environment}-*"]
      }]
    }
  }
}

module "internal_zone" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/route53/zone?ref=<version>"
  providers = { aws = aws, aws.us_east_1 = aws.us_east_1 }

  application = var.application
  environment = var.environment
  name        = "internal"
  type        = "private"
  domain_name = "internal.${var.domain_name}"
  main_vpc    = { id = var.vpc_id }
}

module "names_in_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"
  count  = local.warehouse == null ? 0 : 1

  application = var.application
  environment = var.environment
  name        = "names-in"
  vpc_id      = var.vpc_id

  ingress = {
    for protocol in ["udp", "tcp"] : protocol => {
      cidr_ipv4 = local.warehouse.cidr_block, protocol = protocol, from_port = 53, to_port = 53, description = "The warehouse asks for our names"
    }
  }
}

module "names_out_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"
  count  = local.warehouse == null ? 0 : 1

  application = var.application
  environment = var.environment
  name        = "names-out"
  vpc_id      = var.vpc_id

  egress = {
    for protocol in ["udp", "tcp"] : protocol => {
      cidr_ipv4 = local.warehouse.cidr_block, protocol = protocol, from_port = 53, to_port = 53, description = "We ask for names of the warehouse"
    }
  }
}

module "resolver" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/route53/resolver?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "names"
  kms_key_arn = module.key.arn

  endpoints = local.warehouse == null ? {} : {
    inbound = {
      direction          = "INBOUND"
      subnet_ids         = slice(var.subnet_ids["app"], 0, max(2, var.endpoint_zones))
      security_group_ids = [module.names_in_group[0].id]
    }
    outbound = {
      direction          = "OUTBOUND"
      subnet_ids         = slice(var.subnet_ids["app"], 0, max(2, var.endpoint_zones))
      security_group_ids = [module.names_out_group[0].id]
    }
  }

  rules = local.warehouse == null ? {} : {
    warehouse = {
      domain_name = local.warehouse.domain_name
      endpoint    = "outbound"
      targets     = [for address in local.warehouse.dns_servers : { ip = address }]
      vpc_ids     = { main = var.vpc_id }
    }
  }

  vpc_settings = { main = { vpc_id = var.vpc_id, dnssec_validation = true } }
  query_logs   = { create = true, vpc_ids = { main = var.vpc_id }, retention_in_days = var.log_retention_in_days }
  alarms       = { create = var.alarms && local.warehouse != null, sns_topic_arn = var.alarm_topic_arn }
}

module "names_filter" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/route53/dns-firewall?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "names"

  rule_groups = {
    baseline = {
      rules = merge(
        {
          own = {
            priority = 100
            action   = "ALLOW"
            domains  = concat([var.domain_name, "*.${var.domain_name}"], var.warehouse == null ? [] : [var.warehouse.domain_name, "*.${var.warehouse.domain_name}"])
          }
        },
        length(var.blocked_domains) == 0 ? {} : {
          blocked = { priority = 200, action = "BLOCK", domains = var.blocked_domains }
        },
        {
          for index, label in keys(local.threats) : label => {
            priority = 300 + index, action = "BLOCK", threat = local.threats[label], confidence = "HIGH"
          }
        },
      )
    }
  }

  associations = { main = { vpc_id = var.vpc_id, rule_group = "baseline", priority = 101 } }
  alerts       = { blocked = { sns_topic_arn = var.alarm_topic_arn, actions = ["BLOCK"] } }
}
