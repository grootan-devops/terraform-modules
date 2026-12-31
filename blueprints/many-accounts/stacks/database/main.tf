data "aws_caller_identity" "current" {}

data "aws_partition" "current" {}

data "aws_region" "current" {}

locals {
  account_id = data.aws_caller_identity.current.account_id
  partition  = data.aws_partition.current.partition
  region     = data.aws_region.current.region

  # none: one database. first: the main one of two Regions. second: joins the first one and gets all of its data.
  is_second = var.global_database == "second"

  # AWS gives a global database one more address, which follows the writer when it moves to the other Region. It is there at the second apply.
  writer_host = try(coalesce(module.database.global_endpoint), module.database.endpoint)
}

module "key" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application             = var.application
  environment             = var.environment
  name                    = "database"
  deletion_window_in_days = var.protect ? 30 : 7

  key_policy_statements = {
    logs = {
      principals = { Service = ["logs.${local.region}.${data.aws_partition.current.dns_suffix}"] }
      actions    = ["kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey", "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey"]
      conditions = [{
        test     = "ArnLike"
        variable = "kms:EncryptionContext:aws:logs:arn"
        values   = ["arn:${local.partition}:logs:${local.region}:${local.account_id}:log-group:/aws/rds/cluster/${var.application}-${var.environment}-*"]
      }]
    }
  }
}

module "database" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/rds/aurora?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "shop"
  # The databases of one global database need different names.
  cluster_name = local.is_second ? "${var.application}-${var.environment}-shop-${local.region}" : null
  kms_key_arn  = module.key.arn

  engine             = "aurora-postgresql"
  engine_version     = var.engine_version
  database_name      = local.is_second ? null : "shop"
  subnet_ids         = var.subnet_ids["database"]
  security_group_ids = [var.security_group_ids["database"]]
  master_user        = local.is_second ? null : { name = "dbadmin", secret_arn = var.password_secret_arn }
  iam_users          = ["shop"]
  data_api           = !local.is_second
  global = (
    var.global_database == "none" ? null
    : local.is_second ? { id = var.first_database.global_id, primary_region = var.first_database.region }
    : { create = true }
  )

  instances  = { for number in range(var.database.copies) : "db${number + 1}" => {} }
  serverless = { min_capacity = var.database.min_capacity, max_capacity = var.database.max_capacity }
  logs       = { create = true, retention_days = var.log_retention_in_days }

  backup_retention_days = var.backup_days
  deletion_protection   = var.protect
  final_snapshot        = var.protect

  alarms = { create = var.alarms, sns_topic_arn = var.alarm_topic_arn }
  alerts = { problems = { sns_topic_arn = var.alarm_topic_arn } }
}
