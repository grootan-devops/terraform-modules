data "aws_caller_identity" "current" {}

data "aws_partition" "current" {}

data "aws_region" "current" {}

locals {
  account_id = data.aws_caller_identity.current.account_id
  partition  = data.aws_partition.current.partition
  region     = data.aws_region.current.region
  zones      = slice(sort(keys(var.subnet_ids_by_zone)), 0, var.search.zones)
}

module "key" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application             = var.application
  environment             = var.environment
  name                    = "search"
  deletion_window_in_days = var.protect_data ? 30 : 7

  key_policy_statements = {
    logs = {
      principals = { Service = ["logs.${local.region}.${data.aws_partition.current.dns_suffix}"] }
      actions    = ["kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey", "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey"]
      conditions = [{
        test     = "ArnLike"
        variable = "kms:EncryptionContext:aws:logs:arn"
        values   = ["arn:${local.partition}:logs:${local.region}:${local.account_id}:log-group:/aws/opensearch/${var.application}-${var.environment}-*"]
      }]
    }
  }
}

module "admin_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"
  count  = contains(var.uses, "search") ? 1 : 0

  application        = var.application
  environment        = var.environment
  name               = "search-admin-${local.region}"
  description        = "May do everything in the search, and gives rights to the apps there."
  trusted_principals = { platform = { arns = var.admin_arns } }
}

module "search" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/analytics/opensearch/domain?ref=<version>"
  count  = contains(var.uses, "search") ? 1 : 0

  application = var.application
  environment = var.environment
  name        = "search"
  kms_key_arn = module.key.arn

  engine_version     = var.engine_version
  data_nodes         = { type = var.search.node_type, count = var.search.zones, disk_gib = var.search.disk_gib }
  master_nodes       = var.search.own_leader ? {} : null
  standby            = var.search.standby
  subnets            = { for zone in local.zones : zone => var.subnet_ids_by_zone[zone] }
  security_group_ids = [var.security_group_ids["search"]]
  admin_role_arn     = module.admin_role[0].arn

  logs   = { create = true, types = ["errors", "slow_searches", "slow_writes", "audit"], retention_in_days = var.log_retention_in_days }
  alarms = { create = var.alarms, sns_topic_arn = var.alarm_topic_arn }
  alerts = { problems = { sns_topic_arn = var.alarm_topic_arn } }
}
