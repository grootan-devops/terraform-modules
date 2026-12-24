module "metastore_role" {
  source = "../iam/role"
  count  = var.roles.metastore.role == null ? 1 : 0

  application              = var.application
  environment              = var.environment
  name                     = "${var.name}-security-lake-metastore"
  role_name                = "AmazonSecurityLakeMetaStoreManagerV2"
  path                     = "/service-role/"
  description              = "Lets Security Lake add new log files to the Glue tables."
  tags                     = var.tags
  trusted_services         = ["lambda.amazonaws.com"]
  managed_policy_arns      = concat(["${local.aws_policy_prefix}/AmazonSecurityLakeMetastoreManager"], var.roles.metastore.managed_policy_arns)
  permissions_boundary_arn = var.roles.metastore.permissions_boundary_arn

  inline_policies = var.encryption == "customer_key" ? {
    use-keys = {
      statements = {
        UseKeys = {
          actions    = ["kms:Decrypt", "kms:GenerateDataKey"]
          resources  = values(local.customer_keys)
          conditions = [{ test = "StringLike", variable = "kms:ViaService", values = ["s3.*.${data.aws_partition.current.dns_suffix}"] }]
        }
      }
    }
  } : {}
}

module "replication_role" {
  source = "../iam/role"
  count  = local.copies && var.roles.replication.role == null ? 1 : 0

  application              = var.application
  environment              = var.environment
  name                     = "${var.name}-security-lake-replication"
  role_name                = "AmazonSecurityLakeS3ReplicationRole"
  path                     = "/service-role/"
  description              = "Lets S3 copy the data lake of other Regions to ${local.main_region}."
  tags                     = var.tags
  trusted_services         = ["s3.amazonaws.com"]
  managed_policy_arns      = var.roles.replication.managed_policy_arns
  permissions_boundary_arn = var.roles.replication.permissions_boundary_arn

  inline_policies = {
    copy-files = { statements = local.replication_statements }
  }
}

module "crawler_role" {
  source   = "../iam/role"
  for_each = var.roles.crawler.role == null ? var.custom_sources : {}

  application              = var.application
  environment              = var.environment
  name                     = "${var.name}-security-lake-crawler-${each.key}"
  role_name                = "AmazonSecurityLakeCustomDataGlueCrawler-${each.key}"
  path                     = "/service-role/"
  description              = "Lets Glue find new files of the custom source ${each.key}."
  tags                     = var.tags
  trusted_services         = ["glue.amazonaws.com"]
  managed_policy_arns      = concat(["${local.aws_policy_prefix}/AWSGlueServiceRole"], var.roles.crawler.managed_policy_arns)
  permissions_boundary_arn = var.roles.crawler.permissions_boundary_arn

  inline_policies = {
    read-files = { statements = local.crawler_statements[each.key] }
  }
}

module "notification_role" {
  source = "../iam/role"
  count  = local.https_notifications && var.roles.notification.role == null ? 1 : 0

  application              = var.application
  environment              = var.environment
  name                     = "${var.name}-security-lake-notification"
  role_name                = "AmazonSecurityLakeSubscriberEventBridge"
  path                     = "/service-role/"
  description              = "Lets EventBridge tell subscribers about new files over HTTPS."
  tags                     = var.tags
  trusted_services         = ["events.amazonaws.com"]
  managed_policy_arns      = var.roles.notification.managed_policy_arns
  permissions_boundary_arn = var.roles.notification.permissions_boundary_arn

  inline_policies = {
    call-endpoints = {
      statements = {
        CallEndpoints = {
          actions   = ["events:InvokeApiDestination"]
          resources = ["arn:${data.aws_partition.current.partition}:events:*:${data.aws_caller_identity.current.account_id}:api-destination/AmazonSecurityLake*/*"]
        }
      }
    }
  }
}
