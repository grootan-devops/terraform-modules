data "aws_caller_identity" "current" {}

data "aws_partition" "current" {}

data "aws_region" "current" {}

locals {
  account_id = data.aws_caller_identity.current.account_id
  partition  = data.aws_partition.current.partition
  region     = data.aws_region.current.region
  base_name  = "${var.application}-${var.environment}"
  log_groups = "arn:${local.partition}:logs:${local.region}:${local.account_id}:log-group:/aws"

  alarms = { create = var.alarms, sns_topic_arn = var.alarm_topic_arn }
  alerts = { problems = { sns_topic_arn = var.alarm_topic_arn } }
}

module "key" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application             = var.application
  environment             = var.environment
  name                    = "servers"
  deletion_window_in_days = var.protect_data ? 30 : 7

  key_policy_statements = {
    logs = {
      principals = { Service = ["logs.${local.region}.${data.aws_partition.current.dns_suffix}"] }
      actions    = ["kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey", "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey"]
      conditions = [{
        test     = "ArnLike"
        variable = "kms:EncryptionContext:aws:logs:arn"
        values = [
          "${local.log_groups}/rds/instance/${local.base_name}-*",
          "${local.log_groups}/rds/proxy/${local.base_name}-*",
          "${local.log_groups}/docdb/${local.base_name}-*",
          "${local.log_groups}/neptune/${local.base_name}-*",
        ]
      }]
    }
  }
}

module "postgres" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/rds/instance?ref=<version>"
  count  = contains(var.uses, "postgres") ? 1 : 0

  application = var.application
  environment = var.environment
  name        = "postgres"
  kms_key_arn = module.key.arn

  engine             = "postgres"
  engine_version     = var.engine_versions.postgres
  instance_class     = var.postgres.instance_class
  multi_az           = var.postgres.standby
  storage            = { size_gb = var.postgres.storage_gb }
  insights           = var.postgres.insights
  database_name      = "app"
  subnet_ids         = var.subnet_ids
  security_group_ids = [var.security_group_ids["postgres"]]
  master_user        = { name = "dbadmin", secret_arn = var.main_user_secret_arns["postgres"] }
  iam_users          = ["app"]

  backup_retention_days = var.backup_days
  deletion_protection   = var.protect_data
  final_snapshot        = var.protect_data

  logs   = { create = true, types = ["postgresql", "iam-db-auth-error"], retention_days = var.log_retention_in_days }
  alarms = local.alarms
  alerts = local.alerts
}

module "postgres_proxy" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/rds/proxy?ref=<version>"
  count  = contains(var.uses, "postgres-proxy") ? 1 : 0

  application = var.application
  environment = var.environment
  name        = "postgres"
  kms_key_arn = module.key.arn

  engine             = "postgres"
  target             = { type = "instance", id = module.postgres[0].id, resource_id = module.postgres[0].resource_id }
  iam_users          = ["app"]
  subnet_ids         = var.subnet_ids
  security_group_ids = [var.security_group_ids["postgres-proxy"]]

  logs   = { retention_days = var.log_retention_in_days }
  alarms = local.alarms
  alerts = local.alerts
}

module "documents" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/documentdb?ref=<version>"
  count  = contains(var.uses, "documents") ? 1 : 0

  application = var.application
  environment = var.environment
  name        = "documents"
  kms_key_arn = module.key.arn

  engine_version     = var.engine_versions.documents
  instance_class     = "db.serverless"
  instances          = { for number in range(var.documents.copies) : "db${number + 1}" => {} }
  subnet_ids         = var.subnet_ids
  security_group_ids = [var.security_group_ids["documents"]]
  master_user        = { name = "dbadmin", secret_arn = var.main_user_secret_arns["documents"] }

  # Never take this out: AWS would replace the cluster with an empty one.
  serverless           = { min_capacity = var.documents.min_capacity, max_capacity = var.documents.max_capacity }
  performance_insights = var.documents.insights

  backup_retention_days = var.backup_days
  deletion_protection   = var.protect_data
  final_snapshot        = var.protect_data

  logs   = { create = true, retention_days = var.log_retention_in_days }
  alarms = local.alarms
  alerts = local.alerts
}

module "graph" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/neptune?ref=<version>"
  count  = contains(var.uses, "graph") ? 1 : 0

  application = var.application
  environment = var.environment
  name        = "graph"
  kms_key_arn = module.key.arn

  engine_version     = var.engine_versions.graph
  instance_class     = "db.serverless"
  instances          = { for number in range(var.graph.copies) : "db${number + 1}" => {} }
  serverless         = { min_capacity = var.graph.min_capacity, max_capacity = var.graph.max_capacity }
  subnet_ids         = var.subnet_ids
  security_group_ids = [var.security_group_ids["graph"]]

  backup_retention_days = var.backup_days
  deletion_protection   = var.protect_data
  final_snapshot        = var.protect_data

  logs   = { create = true, retention_days = var.log_retention_in_days }
  alarms = local.alarms
  alerts = local.alerts
}

module "memory" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/memorydb?ref=<version>"
  count  = contains(var.uses, "memory") ? 1 : 0

  application = var.application
  environment = var.environment
  name        = "memory"
  kms_key_arn = module.key.arn

  engine_version     = var.engine_versions.memory
  node_type          = var.memory.node_type
  shards             = var.memory.shards
  replicas           = var.memory.replicas
  subnet_ids         = var.subnet_ids
  security_group_ids = [var.security_group_ids["memory"]]

  # Another app gets a user of its own here, with its own keys.
  users = { app = { access_string = "on ~app:* resetchannels -@all +@read +@write +@connection -@dangerous +cluster|slots +cluster|shards +info" } }

  backup_retention_days = var.backup_days
  final_snapshot        = var.protect_data

  alarms = local.alarms
  alerts = local.alerts
}
