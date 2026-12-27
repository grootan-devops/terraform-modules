locals {
  alarms = { create = var.alarms, sns_topic_arn = var.alarm_topic_arn }
  alerts = { problems = { sns_topic_arn = var.alarm_topic_arn } }
}

module "key" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application             = var.application
  environment             = var.environment
  name                    = "tables"
  deletion_window_in_days = var.protect_data ? 30 : 7
}

module "items" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/dynamodb?ref=<version>"
  count  = contains(var.uses, "items") ? 1 : 0

  application = var.application
  environment = var.environment
  name        = "items"
  kms_key_arn = module.key.arn

  partition_key = { name = var.items_keys.partition }
  sort_key      = { name = var.items_keys.sort }

  deletion_protection    = var.protect_data
  point_in_time_recovery = { days = var.backup_days }

  alarms = local.alarms
  alerts = local.alerts
}

module "items_cache" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/dax?ref=<version>"
  count  = contains(var.uses, "items") ? 1 : 0

  application = var.application
  environment = var.environment
  # AWS allows 20 characters for <application>-<environment>-<name>.
  name = "dax"

  node_type          = var.items_cache.node_type
  node_count         = var.items_cache.nodes
  subnet_ids         = var.subnet_ids
  security_group_ids = [var.security_group_ids["items"]]
  tables             = { items = { arn = module.items[0].arn, access = "read_write", kms_key_arn = module.key.arn } }
  alarms             = local.alarms
}

module "wide_tables" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/keyspaces?ref=<version>"
  count  = contains(var.uses, "wide-tables") ? 1 : 0

  application = var.application
  environment = var.environment
  name        = "wide"
  kms_key_arn = module.key.arn

  tables = {
    for name, table in var.wide_tables : name => {
      columns                = table.columns
      partition_key          = table.partition_key
      clustering_key         = table.clustering_key
      ttl                    = table.ttl_seconds == null ? null : { default_seconds = table.ttl_seconds }
      point_in_time_recovery = var.protect_data
    }
  }

  alarms = local.alarms
  alerts = local.alerts
}
