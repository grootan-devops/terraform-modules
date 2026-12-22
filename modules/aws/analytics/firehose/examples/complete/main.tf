terraform {
  required_version = ">= 1.17.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.75.0"
    }
  }
}

variable "kms_key_arn" {
  description = "ARN of the customer managed key from security/kms. Its key policy must hold the statements in the module README."
  type        = string
}

variable "bucket_arn" {
  description = "ARN of the data lake bucket that receives the Parquet files."
  type        = string
}

variable "backup_bucket_arn" {
  description = "ARN of the bucket that receives a copy of every raw record."
  type        = string
}

variable "transform_function_arn" {
  description = "Qualified ARN (version or alias) of the transform function, for example the qualified_arn output of compute/lambda."
  type        = string
}

variable "alarm_topic_arn" {
  description = "SNS topic that receives alarm notifications."
  type        = string
}

variable "permissions_boundary_arn" {
  description = "Permissions boundary required for roles in this account."
  type        = string
}

module "firehose" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/analytics/firehose?ref=<version>"

  application = "orders"
  environment = "prod"
  name        = "events"
  kms_key_arn = var.kms_key_arn

  permissions_boundary_arn = var.permissions_boundary_arn

  tags = {
    DataClassification = "internal"
  }

  destination = {
    extended_s3 = {
      s3 = {
        bucket_arn          = var.bucket_arn
        prefix              = "events/customer=!{partitionKeyFromQuery:customer}/!{timestamp:yyyy/MM/dd}/"
        error_output_prefix = "errors/!{firehose:error-output-type}/!{timestamp:yyyy/MM/dd}/"
        buffering_size      = 128
        buffering_interval  = 300
      }
      file_extension       = ".parquet"
      dynamic_partitioning = { retry_duration = 600 }
      s3_backup_mode       = "Enabled"
      s3_backup = {
        bucket_arn         = var.backup_bucket_arn
        prefix             = "raw/"
        compression_format = "GZIP"
      }
      format_conversion = {
        deserializer = { open_x_json = {} }
        serializer   = { parquet = { compression = "SNAPPY" } }
        schema       = { database_name = "orders", table_name = "events" }
      }
    }
  }

  processing = {
    lambda = {
      function_arn            = var.transform_function_arn
      buffer_interval_seconds = 120
    }
    processors = [
      {
        type = "MetadataExtraction"
        parameters = {
          MetadataExtractionQuery = "{customer:.customer_id}"
          JsonParsingEngine       = "JQ-1.6"
        }
      },
    ]
  }

  logging = {
    retention_in_days = 30
  }

  alarms = {
    create        = true
    sns_topic_arn = var.alarm_topic_arn
    thresholds    = { delivery_data_freshness = 600 }
  }
}

output "stream_arn" {
  value = module.firehose.arn
}

output "role_arn" {
  value = module.firehose.role_arn
}

output "producer_policy_json" {
  value = module.firehose.producer_policy_json
}

output "alarm_arns" {
  value = module.firehose.alarm_arns
}
