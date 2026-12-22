terraform {
  required_version = ">= 1.17.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.75.0"
    }
  }
}

provider "aws" {
  region = "us-east-1"
}

# In a real stack the bucket, namespace and key come from storage/s3tables, the table key
# from security/kms, the roles from their role modules and the topic from integration/sns.
# Placeholders are shown.
locals {
  table_bucket_arn = "arn:aws:s3tables:us-east-1:111122223333:bucket/shop-prod-lake"
  bucket_key_arn   = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
  orders_key_arn   = "arn:aws:kms:us-east-1:111122223333:key/9999abcd-12ab-34cd-86ef-1234567890ab"
  alerts_topic_arn = "arn:aws:sns:us-east-1:111122223333:shop-prod-alerts"
}

module "orders" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3tables-table?ref=<version>"

  application      = "shop"
  environment      = "prod"
  name             = "orders"
  namespace        = "sales"
  table_bucket_arn = local.table_bucket_arn
  kms_key_arn      = local.bucket_key_arn

  # A per-table key. Changing it later replaces the table and deletes its data.
  encryption = {
    kms_key_arn = local.orders_key_arn
  }

  maintenance = {
    compaction = {
      status              = "enabled"
      target_file_size_mb = 256
    }
    snapshot_management = {
      status                 = "enabled"
      min_snapshots_to_keep  = 3
      max_snapshot_age_hours = 168
    }
  }

  iceberg = {
    fields = [
      {
        name     = "order_id"
        type     = "string"
        required = true
      },
      {
        name     = "order_date"
        type     = "timestamp"
        required = true
      },
      {
        name = "total_amount"
        type = "decimal(10,2)"
      },
    ]
  }

  table_policy = {
    create = true
    readers = {
      analyst = "arn:aws:iam::111122223333:role/shop-prod-analyst"
    }
    writers = {
      etl = "arn:aws:iam::111122223333:role/shop-prod-etl"
    }
  }

  alarms = {
    create        = true
    sns_topic_arn = local.alerts_topic_arn
  }

  tags = {
    Team = "orders"
  }
}

output "table_arn" {
  value = module.orders.arn
}

output "warehouse_location" {
  value = module.orders.warehouse_location
}
