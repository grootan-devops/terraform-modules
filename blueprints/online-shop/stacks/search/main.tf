data "aws_caller_identity" "current" {}

data "aws_partition" "current" {}

data "aws_region" "current" {}

locals {
  account_id = data.aws_caller_identity.current.account_id
  partition  = data.aws_partition.current.partition
  region     = data.aws_region.current.region
}

module "key" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application             = var.application
  environment             = var.environment
  name                    = "search"
  deletion_window_in_days = var.protect ? 30 : 7

  key_policy_statements = {
    logs = {
      principals = { Service = ["logs.${local.region}.${data.aws_partition.current.dns_suffix}"] }
      actions    = ["kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey", "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey"]
      conditions = [{
        test     = "ArnLike"
        variable = "kms:EncryptionContext:aws:logs:arn"
        values   = ["arn:${local.partition}:logs:${local.region}:${local.account_id}:log-group:/aws/vendedlogs/OpenSearchIngestion/${var.application}-${var.environment}-*"]
      }]
    }

    vectors = {
      principals = { Service = ["indexing.s3vectors.amazonaws.com"] }
      actions    = ["kms:Decrypt"]
      conditions = [
        { test = "ArnLike", variable = "aws:SourceArn", values = ["arn:${local.partition}:s3vectors:${local.region}:${local.account_id}:bucket/*"] },
        { test = "StringEquals", variable = "aws:SourceAccount", values = [local.account_id] },
        { test = "ForAnyValue:StringEquals", variable = "kms:EncryptionContextKeys", values = ["aws:s3vectors:arn", "aws:s3vectors:resource-id"] },
      ]
    }
  }
}

module "door" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc-endpoint?ref=<version>"

  application    = var.application
  environment    = var.environment
  name           = "search"
  vpc_id         = var.vpc_id
  subnet_ids     = slice(var.subnet_ids["app"], 0, var.endpoint_zones)
  security_group = { allowed_security_group_ids = { app = var.security_group_ids["app"] } }
  endpoints      = { search = { service = "aoss-data" } }
}

module "products" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/analytics/opensearch/serverless?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "products"
  type        = "search"
  kms_key_arn = module.key.arn

  capacity = {
    min_search   = var.search.always_ready ? 2 : 0
    max_search   = var.search.max_units
    max_indexing = var.search.max_units
  }
  network     = { vpc_endpoint_ids = [module.door.ids["search"]] }
  reader_arns = { search = module.search_role.arn }
  writer_arns = { for pipeline in module.product_changes : "changes" => pipeline.role_arn }
  alarms      = { create = var.alarms, sns_topic_arn = var.alarm_topic_arn }
}

module "product_changes" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/analytics/opensearch/ingestion?ref=<version>"
  count  = var.search.follow_changes ? 1 : 0

  application = var.application
  environment = var.environment
  name        = "products"
  kms_key_arn = module.key.arn

  source_data = {
    dynamodb = {
      table_arn     = var.tables["products"].arn
      kms_key_arn   = var.data_key_arn
      export_bucket = { arn = var.files_bucket.arn, path = "search-export/", kms_key_arn = var.data_key_arn }
    }
  }
  sink = {
    collection = {
      arn         = module.products.arn
      endpoint    = module.products.endpoint
      name        = module.products.name
      index       = "products"
      document_id = "$${id}"
    }
  }
  failed_records = { bucket_arn = var.files_bucket.arn, path = "search-errors/", kms_key_arn = var.data_key_arn }

  units  = { min = 1, max = var.search.max_units }
  logs   = { create = true, retention_in_days = var.log_retention_in_days }
  alarms = { create = var.alarms, sns_topic_arn = var.alarm_topic_arn }
}

module "similar" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/vector?ref=<version>"

  application   = var.application
  environment   = var.environment
  name          = "similar-products"
  kms_key_arn   = module.key.arn
  force_destroy = !var.protect
  indexes       = { products = { dimension = 1024, distance_metric = "cosine" } }
}

module "search_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = var.application
  environment      = var.environment
  name             = "search-app-${local.region}"
  description      = "For the pods of the search. The search lets in only this role."
  trusted_services = ["pods.eks.amazonaws.com"]
  trust_conditions = { "pods.eks.amazonaws.com" = { source_accounts = [local.account_id] } }

  inline_policies = {
    search        = { json = module.products.user_policy_json }
    read-similar  = { json = module.similar.reader_policy_json }
    write-similar = { json = module.similar.writer_policy_json }
    products      = { json = var.tables["products"].reader_policy_json }
    text-to-numbers = {
      statements = {
        Embed = { actions = ["bedrock:InvokeModel"], resources = ["arn:${local.partition}:bedrock:${local.region}::foundation-model/${var.embedding_model}"] }
      }
    }
  }
}
