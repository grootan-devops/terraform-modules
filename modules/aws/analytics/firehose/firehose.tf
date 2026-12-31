resource "aws_kinesis_firehose_delivery_stream" "this" {
  name        = local.stream_name
  destination = { s3 = "extended_s3", iceberg = "iceberg", redshift = "redshift", opensearch = "opensearch", opensearch_serverless = "opensearchserverless", splunk = "splunk", https = "http_endpoint" }[local.kind]
  tags        = local.tags

  dynamic "server_side_encryption" {
    for_each = local.direct_put ? [var.encryption] : []

    content {
      enabled  = true
      key_type = server_side_encryption.value == "customer_key" ? "CUSTOMER_MANAGED_CMK" : "AWS_OWNED_CMK"
      key_arn  = server_side_encryption.value == "customer_key" ? data.aws_kms_key.this[0].arn : null
    }
  }

  dynamic "kinesis_source_configuration" {
    for_each = var.stream_source.kinesis == null ? [] : [var.stream_source.kinesis]

    content {
      kinesis_stream_arn = kinesis_source_configuration.value.stream_arn
      role_arn           = local.delivery_role_arn
    }
  }

  dynamic "msk_source_configuration" {
    for_each = var.stream_source.msk == null ? [] : [var.stream_source.msk]

    content {
      msk_cluster_arn     = msk_source_configuration.value.cluster_arn
      topic_name          = msk_source_configuration.value.topic
      read_from_timestamp = msk_source_configuration.value.start_at

      authentication_configuration {
        connectivity = msk_source_configuration.value.public ? "PUBLIC" : "PRIVATE"
        role_arn     = local.delivery_role_arn
      }
    }
  }

  dynamic "extended_s3_configuration" {
    for_each = local.kind == "s3" ? [local.s3] : []

    content {
      role_arn            = local.delivery_role_arn
      bucket_arn          = var.bucket.arn
      prefix              = extended_s3_configuration.value.path == "" ? null : extended_s3_configuration.value.path
      error_output_prefix = var.bucket.error_path
      kms_key_arn         = local.bucket_key
      compression_format  = extended_s3_configuration.value.compression
      custom_time_zone    = extended_s3_configuration.value.time_zone
      file_extension      = extended_s3_configuration.value.file_extension
      buffering_interval  = local.buffer.seconds
      buffering_size      = local.buffer.megabytes
      s3_backup_mode      = var.keep_original == null ? "Disabled" : "Enabled"

      dynamic "dynamic_partitioning_configuration" {
        for_each = local.partitions ? [extended_s3_configuration.value] : []

        content {
          enabled        = true
          retry_duration = dynamic_partitioning_configuration.value.partition_retry_seconds
        }
      }

      dynamic "data_format_conversion_configuration" {
        for_each = local.converts ? [var.destination.s3.format] : []

        content {
          enabled = true

          input_format_configuration {
            deserializer {
              dynamic "open_x_json_ser_de" {
                for_each = length(data_format_conversion_configuration.value.timestamp_formats) == 0 ? [data_format_conversion_configuration.value] : []

                content {
                  case_insensitive                         = !open_x_json_ser_de.value.case_sensitive
                  column_to_json_key_mappings              = length(open_x_json_ser_de.value.key_mappings) == 0 ? null : open_x_json_ser_de.value.key_mappings
                  convert_dots_in_json_keys_to_underscores = open_x_json_ser_de.value.dots_to_underscores
                }
              }

              dynamic "hive_json_ser_de" {
                for_each = length(data_format_conversion_configuration.value.timestamp_formats) == 0 ? [] : [data_format_conversion_configuration.value.timestamp_formats]

                content {
                  timestamp_formats = hive_json_ser_de.value
                }
              }
            }
          }

          output_format_configuration {
            serializer {
              dynamic "parquet_ser_de" {
                for_each = data_format_conversion_configuration.value.type == "parquet" ? ["SNAPPY"] : []

                content {
                  compression = parquet_ser_de.value
                }
              }

              dynamic "orc_ser_de" {
                for_each = data_format_conversion_configuration.value.type == "orc" ? ["SNAPPY"] : []

                content {
                  compression = orc_ser_de.value
                }
              }
            }
          }

          schema_configuration {
            role_arn      = local.delivery_role_arn
            catalog_id    = data_format_conversion_configuration.value.catalog_id
            database_name = data_format_conversion_configuration.value.database
            table_name    = data_format_conversion_configuration.value.table
            version_id    = data_format_conversion_configuration.value.table_version
          }
        }
      }

      dynamic "processing_configuration" {
        for_each = local.processing

        content {
          enabled = true

          dynamic "processors" {
            for_each = processing_configuration.value

            content {
              type = processors.value.type

              dynamic "parameters" {
                for_each = processors.value.parameters

                content {
                  parameter_name  = parameters.key
                  parameter_value = parameters.value
                }
              }
            }
          }
        }
      }

      dynamic "s3_backup_configuration" {
        for_each = var.keep_original == null ? [] : [var.keep_original]

        content {
          role_arn            = local.delivery_role_arn
          bucket_arn          = local.original_bucket.arn
          prefix              = s3_backup_configuration.value.path
          error_output_prefix = null
          kms_key_arn         = local.original_bucket.kms_key_arn
          compression_format  = "GZIP"
          buffering_interval  = 300
          buffering_size      = 64

          dynamic "cloudwatch_logging_options" {
            for_each = local.backup_logging

            content {
              enabled         = true
              log_group_name  = cloudwatch_logging_options.value.group
              log_stream_name = cloudwatch_logging_options.value.stream
            }
          }
        }
      }

      dynamic "cloudwatch_logging_options" {
        for_each = local.logging

        content {
          enabled         = true
          log_group_name  = cloudwatch_logging_options.value.group
          log_stream_name = cloudwatch_logging_options.value.stream
        }
      }
    }
  }

  dynamic "iceberg_configuration" {
    for_each = local.kind == "iceberg" ? [var.destination.iceberg] : []

    content {
      role_arn           = local.delivery_role_arn
      catalog_arn        = local.iceberg_catalog
      append_only        = iceberg_configuration.value.append_only
      buffering_interval = local.buffer.seconds
      buffering_size     = local.buffer.megabytes
      retry_duration     = local.retry_seconds
      s3_backup_mode     = "FailedDataOnly"

      dynamic "destination_table_configuration" {
        for_each = iceberg_configuration.value.tables

        content {
          database_name          = destination_table_configuration.value.database
          table_name             = destination_table_configuration.value.table
          unique_keys            = length(destination_table_configuration.value.unique_keys) == 0 ? null : destination_table_configuration.value.unique_keys
          s3_error_output_prefix = destination_table_configuration.value.error_path
        }
      }

      dynamic "processing_configuration" {
        for_each = local.processing

        content {
          enabled = true

          dynamic "processors" {
            for_each = processing_configuration.value

            content {
              type = processors.value.type

              dynamic "parameters" {
                for_each = processors.value.parameters

                content {
                  parameter_name  = parameters.key
                  parameter_value = parameters.value
                }
              }
            }
          }
        }
      }

      s3_configuration {
        role_arn            = local.delivery_role_arn
        bucket_arn          = var.bucket.arn
        prefix              = var.keep_original == null ? null : var.keep_original.path
        error_output_prefix = var.bucket.error_path
        kms_key_arn         = local.bucket_key
        compression_format  = "GZIP"
        buffering_interval  = 300
        buffering_size      = 64

        dynamic "cloudwatch_logging_options" {
          for_each = local.backup_logging

          content {
            enabled         = true
            log_group_name  = cloudwatch_logging_options.value.group
            log_stream_name = cloudwatch_logging_options.value.stream
          }
        }
      }

      dynamic "cloudwatch_logging_options" {
        for_each = local.logging

        content {
          enabled         = true
          log_group_name  = cloudwatch_logging_options.value.group
          log_stream_name = cloudwatch_logging_options.value.stream
        }
      }
    }
  }

  dynamic "redshift_configuration" {
    for_each = local.kind == "redshift" ? [var.destination.redshift] : []

    content {
      role_arn           = local.delivery_role_arn
      cluster_jdbcurl    = redshift_configuration.value.jdbc_url
      data_table_name    = redshift_configuration.value.table
      data_table_columns = length(redshift_configuration.value.columns) == 0 ? null : join(",", redshift_configuration.value.columns)
      copy_options       = trimspace("${redshift_configuration.value.copy_options} GZIP")
      retry_duration     = local.retry_seconds
      s3_backup_mode     = var.keep_original == null ? "Disabled" : "Enabled"

      secrets_manager_configuration {
        enabled    = true
        role_arn   = local.delivery_role_arn
        secret_arn = redshift_configuration.value.secret.arn
      }

      dynamic "processing_configuration" {
        for_each = local.processing

        content {
          enabled = true

          dynamic "processors" {
            for_each = processing_configuration.value

            content {
              type = processors.value.type

              dynamic "parameters" {
                for_each = processors.value.parameters

                content {
                  parameter_name  = parameters.key
                  parameter_value = parameters.value
                }
              }
            }
          }
        }
      }

      s3_configuration {
        role_arn            = local.delivery_role_arn
        bucket_arn          = var.bucket.arn
        prefix              = "staging/"
        error_output_prefix = null
        kms_key_arn         = local.bucket_key
        compression_format  = "GZIP"
        buffering_interval  = local.buffer.seconds
        buffering_size      = local.buffer.megabytes

        dynamic "cloudwatch_logging_options" {
          for_each = local.backup_logging

          content {
            enabled         = true
            log_group_name  = cloudwatch_logging_options.value.group
            log_stream_name = cloudwatch_logging_options.value.stream
          }
        }
      }

      dynamic "s3_backup_configuration" {
        for_each = var.keep_original == null ? [] : [var.keep_original]

        content {
          role_arn            = local.delivery_role_arn
          bucket_arn          = local.original_bucket.arn
          prefix              = s3_backup_configuration.value.path
          error_output_prefix = null
          kms_key_arn         = local.original_bucket.kms_key_arn
          compression_format  = "GZIP"
          buffering_interval  = 300
          buffering_size      = 64

          dynamic "cloudwatch_logging_options" {
            for_each = local.backup_logging

            content {
              enabled         = true
              log_group_name  = cloudwatch_logging_options.value.group
              log_stream_name = cloudwatch_logging_options.value.stream
            }
          }
        }
      }

      dynamic "cloudwatch_logging_options" {
        for_each = local.logging

        content {
          enabled         = true
          log_group_name  = cloudwatch_logging_options.value.group
          log_stream_name = cloudwatch_logging_options.value.stream
        }
      }
    }
  }

  dynamic "opensearch_configuration" {
    for_each = local.kind == "opensearch" ? [var.destination.opensearch] : []

    content {
      role_arn              = local.delivery_role_arn
      domain_arn            = opensearch_configuration.value.domain_arn
      index_name            = opensearch_configuration.value.index
      index_rotation_period = { none = "NoRotation", hour = "OneHour", day = "OneDay", week = "OneWeek", month = "OneMonth" }[opensearch_configuration.value.rotate_index]
      buffering_interval    = local.buffer.seconds
      buffering_size        = local.buffer.megabytes
      retry_duration        = local.retry_seconds
      s3_backup_mode        = var.keep_original == null ? "FailedDocumentsOnly" : "AllDocuments"

      document_id_options {
        default_document_id_format = opensearch_configuration.value.document_ids == "firehose" ? "FIREHOSE_DEFAULT" : "NO_DOCUMENT_ID"
      }

      dynamic "vpc_config" {
        for_each = opensearch_configuration.value.vpc == null ? [] : [opensearch_configuration.value.vpc]

        content {
          role_arn           = local.delivery_role_arn
          subnet_ids         = vpc_config.value.subnet_ids
          security_group_ids = vpc_config.value.security_group_ids
        }
      }

      dynamic "processing_configuration" {
        for_each = local.processing

        content {
          enabled = true

          dynamic "processors" {
            for_each = processing_configuration.value

            content {
              type = processors.value.type

              dynamic "parameters" {
                for_each = processors.value.parameters

                content {
                  parameter_name  = parameters.key
                  parameter_value = parameters.value
                }
              }
            }
          }
        }
      }

      s3_configuration {
        role_arn            = local.delivery_role_arn
        bucket_arn          = var.bucket.arn
        prefix              = var.keep_original == null ? null : var.keep_original.path
        error_output_prefix = var.bucket.error_path
        kms_key_arn         = local.bucket_key
        compression_format  = "GZIP"
        buffering_interval  = 300
        buffering_size      = 64

        dynamic "cloudwatch_logging_options" {
          for_each = local.backup_logging

          content {
            enabled         = true
            log_group_name  = cloudwatch_logging_options.value.group
            log_stream_name = cloudwatch_logging_options.value.stream
          }
        }
      }

      dynamic "cloudwatch_logging_options" {
        for_each = local.logging

        content {
          enabled         = true
          log_group_name  = cloudwatch_logging_options.value.group
          log_stream_name = cloudwatch_logging_options.value.stream
        }
      }
    }
  }

  dynamic "opensearchserverless_configuration" {
    for_each = local.kind == "opensearch_serverless" ? [var.destination.opensearch_serverless] : []

    content {
      role_arn            = local.delivery_role_arn
      collection_endpoint = opensearchserverless_configuration.value.endpoint
      index_name          = opensearchserverless_configuration.value.index
      buffering_interval  = local.buffer.seconds
      buffering_size      = local.buffer.megabytes
      retry_duration      = local.retry_seconds
      s3_backup_mode      = var.keep_original == null ? "FailedDocumentsOnly" : "AllDocuments"

      dynamic "vpc_config" {
        for_each = opensearchserverless_configuration.value.vpc == null ? [] : [opensearchserverless_configuration.value.vpc]

        content {
          role_arn           = local.delivery_role_arn
          subnet_ids         = vpc_config.value.subnet_ids
          security_group_ids = vpc_config.value.security_group_ids
        }
      }

      dynamic "processing_configuration" {
        for_each = local.processing

        content {
          enabled = true

          dynamic "processors" {
            for_each = processing_configuration.value

            content {
              type = processors.value.type

              dynamic "parameters" {
                for_each = processors.value.parameters

                content {
                  parameter_name  = parameters.key
                  parameter_value = parameters.value
                }
              }
            }
          }
        }
      }

      s3_configuration {
        role_arn            = local.delivery_role_arn
        bucket_arn          = var.bucket.arn
        prefix              = var.keep_original == null ? null : var.keep_original.path
        error_output_prefix = var.bucket.error_path
        kms_key_arn         = local.bucket_key
        compression_format  = "GZIP"
        buffering_interval  = 300
        buffering_size      = 64

        dynamic "cloudwatch_logging_options" {
          for_each = local.backup_logging

          content {
            enabled         = true
            log_group_name  = cloudwatch_logging_options.value.group
            log_stream_name = cloudwatch_logging_options.value.stream
          }
        }
      }

      dynamic "cloudwatch_logging_options" {
        for_each = local.logging

        content {
          enabled         = true
          log_group_name  = cloudwatch_logging_options.value.group
          log_stream_name = cloudwatch_logging_options.value.stream
        }
      }
    }
  }

  dynamic "splunk_configuration" {
    for_each = local.kind == "splunk" ? [var.destination.splunk] : []

    content {
      hec_endpoint               = splunk_configuration.value.url
      hec_endpoint_type          = title(splunk_configuration.value.type)
      hec_acknowledgment_timeout = splunk_configuration.value.wait_seconds
      buffering_interval         = local.buffer.seconds
      buffering_size             = local.buffer.megabytes
      retry_duration             = local.retry_seconds
      s3_backup_mode             = var.keep_original == null ? "FailedEventsOnly" : "AllEvents"

      secrets_manager_configuration {
        enabled    = true
        role_arn   = local.delivery_role_arn
        secret_arn = splunk_configuration.value.secret.arn
      }

      dynamic "processing_configuration" {
        for_each = local.processing

        content {
          enabled = true

          dynamic "processors" {
            for_each = processing_configuration.value

            content {
              type = processors.value.type

              dynamic "parameters" {
                for_each = processors.value.parameters

                content {
                  parameter_name  = parameters.key
                  parameter_value = parameters.value
                }
              }
            }
          }
        }
      }

      s3_configuration {
        role_arn            = local.delivery_role_arn
        bucket_arn          = var.bucket.arn
        prefix              = var.keep_original == null ? null : var.keep_original.path
        error_output_prefix = var.bucket.error_path
        kms_key_arn         = local.bucket_key
        compression_format  = "GZIP"
        buffering_interval  = 300
        buffering_size      = 64

        dynamic "cloudwatch_logging_options" {
          for_each = local.backup_logging

          content {
            enabled         = true
            log_group_name  = cloudwatch_logging_options.value.group
            log_stream_name = cloudwatch_logging_options.value.stream
          }
        }
      }

      dynamic "cloudwatch_logging_options" {
        for_each = local.logging

        content {
          enabled         = true
          log_group_name  = cloudwatch_logging_options.value.group
          log_stream_name = cloudwatch_logging_options.value.stream
        }
      }
    }
  }

  dynamic "http_endpoint_configuration" {
    for_each = local.kind == "https" ? [var.destination.https] : []

    content {
      role_arn           = local.delivery_role_arn
      url                = http_endpoint_configuration.value.url
      name               = coalesce(http_endpoint_configuration.value.name, local.stream_name)
      buffering_interval = local.buffer.seconds
      buffering_size     = local.buffer.megabytes
      retry_duration     = local.retry_seconds
      s3_backup_mode     = var.keep_original == null ? "FailedDataOnly" : "AllData"

      request_configuration {
        content_encoding = http_endpoint_configuration.value.gzip ? "GZIP" : "NONE"

        dynamic "common_attributes" {
          for_each = http_endpoint_configuration.value.attributes

          content {
            name  = common_attributes.key
            value = common_attributes.value
          }
        }
      }

      dynamic "secrets_manager_configuration" {
        for_each = http_endpoint_configuration.value.secret == null ? [] : [http_endpoint_configuration.value.secret]

        content {
          enabled    = true
          role_arn   = local.delivery_role_arn
          secret_arn = secrets_manager_configuration.value.arn
        }
      }

      dynamic "processing_configuration" {
        for_each = local.processing

        content {
          enabled = true

          dynamic "processors" {
            for_each = processing_configuration.value

            content {
              type = processors.value.type

              dynamic "parameters" {
                for_each = processors.value.parameters

                content {
                  parameter_name  = parameters.key
                  parameter_value = parameters.value
                }
              }
            }
          }
        }
      }

      s3_configuration {
        role_arn            = local.delivery_role_arn
        bucket_arn          = var.bucket.arn
        prefix              = var.keep_original == null ? null : var.keep_original.path
        error_output_prefix = var.bucket.error_path
        kms_key_arn         = local.bucket_key
        compression_format  = "GZIP"
        buffering_interval  = 300
        buffering_size      = 64

        dynamic "cloudwatch_logging_options" {
          for_each = local.backup_logging

          content {
            enabled         = true
            log_group_name  = cloudwatch_logging_options.value.group
            log_stream_name = cloudwatch_logging_options.value.stream
          }
        }
      }

      dynamic "cloudwatch_logging_options" {
        for_each = local.logging

        content {
          enabled         = true
          log_group_name  = cloudwatch_logging_options.value.group
          log_stream_name = cloudwatch_logging_options.value.stream
        }
      }
    }
  }

  lifecycle {
    # AWS sets this tag when a service starts to deliver its logs here. Without it the logs stop.
    ignore_changes = [tags["LogDeliveryEnabled"]]

    precondition {
      condition     = local.kind != "iceberg" || local.partition == "aws"
      error_message = "Firehose writes Iceberg tables only in the partition aws, not in ${local.partition}."
    }
  }

  depends_on = [module.delivery_role, module.error_logs]
}
