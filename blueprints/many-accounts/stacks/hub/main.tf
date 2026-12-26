data "aws_caller_identity" "current" {}

data "aws_partition" "current" {}

data "aws_region" "current" {}

# The other accounts connect their networks first, and the hub finds them here. So no ID goes from hand to hand.
data "aws_ec2_transit_gateway_attachment" "home" {
  for_each = var.members_ready ? local.members_home : {}

  filter {
    name   = "transit-gateway-id"
    values = [module.hub.id]
  }
  filter {
    name   = "resource-owner-id"
    values = [each.value.account_id]
  }
  filter {
    name   = "resource-type"
    values = ["vpc"]
  }
  filter {
    name   = "state"
    values = ["available", "pendingAcceptance"]
  }
}

data "aws_ec2_transit_gateway_attachment" "second" {
  provider = aws.second
  for_each = var.members_ready ? local.members_second : {}

  filter {
    name   = "transit-gateway-id"
    values = [module.hub_second.id]
  }
  filter {
    name   = "resource-owner-id"
    values = [each.value.account_id]
  }
  filter {
    name   = "resource-type"
    values = ["vpc"]
  }
  filter {
    name   = "state"
    values = ["available", "pendingAcceptance"]
  }
}

locals {
  account_id = data.aws_caller_identity.current.account_id
  partition  = data.aws_partition.current.partition
  region     = data.aws_region.current.region
  topic_name = "${var.application}-${var.environment}-network-alarms"

  # dev and prod both find the shared services, and never each other.
  members_home = {
    shared = { account_id = local.account_id, accept = false, propagate_to = ["dev", "prod", "second"] }
    dev    = { account_id = var.account_ids["dev"], accept = true, propagate_to = ["shared"] }
    prod   = { account_id = var.account_ids["prod"], accept = true, propagate_to = ["shared", "second"] }
  }
  members_second = {
    prod = { account_id = var.account_ids["prod"], accept = true, propagate_to = ["home"] }
  }
}

module "key" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application             = var.application
  environment             = var.environment
  name                    = "network"
  deletion_window_in_days = 30

  service_principals = {
    alarms = {
      service         = "cloudwatch.amazonaws.com"
      actions         = ["kms:GenerateDataKey", "kms:Decrypt"]
      source_accounts = [local.account_id]
    }
    alerts = {
      service            = "events.amazonaws.com"
      actions            = ["kms:GenerateDataKey", "kms:Decrypt"]
      encryption_context = { "aws:sns:topicArn" = "arn:${local.partition}:sns:${local.region}:${local.account_id}:${local.topic_name}" }
    }
  }

  key_policy_statements = {
    logs = {
      principals = { Service = ["logs.${local.region}.${data.aws_partition.current.dns_suffix}"] }
      actions    = ["kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey", "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey"]
      conditions = [{
        test     = "ArnLike"
        variable = "kms:EncryptionContext:aws:logs:arn"
        values   = ["arn:${local.partition}:logs:${local.region}:${local.account_id}:*"]
      }]
    }
  }
}

module "alarm_topic" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "network-alarms"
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

module "addresses" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/ipam?ref=<version>"

  application       = var.application
  environment       = var.environment
  name              = "addresses"
  tier              = "advanced"
  description       = "Address plan of the company"
  operating_regions = [local.region, var.second_region]

  pools = {
    company     = { cidrs = [var.address_plan["company"]], description = "All private addresses" }
    home        = { parent = "company", cidrs = [var.address_plan["home"]], locale = local.region }
    second      = { parent = "company", cidrs = [var.address_plan["second"]], locale = var.second_region }
    home-shared = { parent = "home", cidrs = [var.address_plan["home_shared"]] }
    home-dev    = { parent = "home", cidrs = [var.address_plan["home_dev"]] }
    home-prod   = { parent = "home", cidrs = [var.address_plan["home_prod"]] }
    second-prod = { parent = "second", cidrs = [var.address_plan["second_prod"]] }
  }

  alarms = { create = true, sns_topic_arn = module.alarm_topic.arn }
}

module "hub" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/transit-gateway/hub?ref=<version>"

  application     = var.application
  environment     = var.environment
  name            = "hub"
  description     = "Connects the networks of all accounts in ${local.region}"
  amazon_side_asn = 64520

  # shared, dev and prod are for networks here, and second for what comes from the hub of the second Region.
  route_tables = ["shared", "dev", "prod", "second"]
  attachments = merge(
    {
      for name, member in local.members_home : name => {
        id           = data.aws_ec2_transit_gateway_attachment.home[name].transit_gateway_attachment_id
        accept       = member.accept
        route_table  = name
        propagate_to = member.propagate_to
      } if var.members_ready
    },
    { second = { id = module.hub_second.accepted_attachment_ids["home"], type = "peering", route_table = "second" } },
  )
  peerings = { second = { transit_gateway_id = module.hub_second.id, region = var.second_region } }

  # A way to the second Region is fixed: between two hubs nothing is learned.
  routes = {
    prod-to-second   = { route_table = "prod", cidr_block = var.address_plan["second_prod"], attachment = "second" }
    shared-to-second = { route_table = "shared", cidr_block = var.address_plan["second_prod"], attachment = "second" }
    dev-never-prod   = { route_table = "dev", cidr_block = var.address_plan["home_prod"], blackhole = true }
    prod-never-dev   = { route_table = "prod", cidr_block = var.address_plan["home_dev"], blackhole = true }
  }

  flow_logs   = { create = true, retention_in_days = var.log_retention_in_days }
  kms_key_arn = module.key.arn
  alarms      = { create = true, sns_topic_arn = module.alarm_topic.arn, thresholds = { packets_dropped_no_route = 1000 } }
}

module "hub_second" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/transit-gateway/hub?ref=<version>"
  providers = { aws = aws.second }

  application     = var.application
  environment     = var.environment
  name            = "hub"
  description     = "Connects the networks of all accounts in ${var.second_region}"
  amazon_side_asn = 64521

  route_tables = ["prod", "home"]
  attachments = merge(
    {
      for name, member in local.members_second : name => {
        id           = data.aws_ec2_transit_gateway_attachment.second[name].transit_gateway_attachment_id
        accept       = member.accept
        route_table  = name
        propagate_to = member.propagate_to
      } if var.members_ready
    },
    { home = { id = module.hub.peering_attachment_ids["second"], type = "peering", accept = true, route_table = "home" } },
  )

  routes = {
    prod-to-home-prod   = { route_table = "prod", cidr_block = var.address_plan["home_prod"], attachment = "home" }
    prod-to-home-shared = { route_table = "prod", cidr_block = var.address_plan["home_shared"], attachment = "home" }
  }
}

module "shares" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/ram?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "network"

  shares = {
    hub        = { resource_arns = [module.hub.arn], share_with = [var.organization.arn] }
    hub-second = { resource_arns = [module.hub_second.arn], share_with = [var.organization.arn], region = var.second_region }
    addresses = {
      resource_arns = [for name in ["home-dev", "home-prod", "second-prod"] : module.addresses.pool_arns[name]]
      share_with    = [var.organization.arn]
    }
  }

  alerts = { failed = { sns_topic_arn = module.alarm_topic.arn } }
}
