resource "aws_kinesis_firehose_delivery_stream" "this" {
  name        = local.stream_name
  destination = local.destination_type
  tags        = local.tags

  dynamic "kinesis_source_configuration" {
    for_each = local.kinesis_source == null ? [] : [local.kinesis_source]

    content {
      kinesis_stream_arn = kinesis_source_configuration.value.stream_arn
      role_arn           = module.role.arn
    }
  }

  # The provider rejects server-side encryption together with a Kinesis source.
  dynamic "server_side_encryption" {
    for_each = local.direct_put ? [var.kms_key_arn] : []

    content {
      enabled  = true
      key_type = "CUSTOMER_MANAGED_CMK"
      key_arn  = server_side_encryption.value
    }
  }

  dynamic "extended_s3_configuration" {
    for_each = var.destination.extended_s3 == null ? [] : [var.destination.extended_s3]
    iterator = config

    content {
      role_arn            = module.role.arn
      bucket_arn          = config.value.s3.bucket_arn
      prefix              = config.value.s3.prefix
      error_output_prefix = config.value.s3.error_output_prefix
      buffering_size      = config.value.s3.buffering_size
      buffering_interval  = config.value.s3.buffering_interval
      compression_format  = config.value.s3.compression_format
      kms_key_arn         = var.kms_key_arn
      custom_time_zone    = config.value.custom_time_zone
      file_extension      = config.value.file_extension
      s3_backup_mode      = config.value.s3_backup_mode

      cloudwatch_logging_options {
        enabled         = true
        log_group_name  = module.log_group.name
        log_stream_name = local.log_stream_destination
      }

      dynamic "processing_configuration" {
        for_each = length(local.processors) > 0 ? [local.processors] : []

        content {
          enabled = true

          dynamic "processors" {
            for_each = processing_configuration.value

            content {
              type = processors.value.type

              dynamic "parameters" {
                for_each = processors.value.parameters

                content {
                  parameter_name  = parameters.value.parameter_name
                  parameter_value = parameters.value.parameter_value
                }
              }
            }
          }
        }
      }

      dynamic "dynamic_partitioning_configuration" {
        for_each = config.value.dynamic_partitioning == null ? [] : [config.value.dynamic_partitioning]

        content {
          enabled        = true
          retry_duration = dynamic_partitioning_configuration.value.retry_duration
        }
      }

      dynamic "s3_backup_configuration" {
        for_each = config.value.s3_backup == null ? [] : [config.value.s3_backup]
        iterator = backup

        content {
          role_arn            = module.role.arn
          bucket_arn          = backup.value.bucket_arn
          prefix              = backup.value.prefix
          error_output_prefix = backup.value.error_output_prefix
          buffering_size      = backup.value.buffering_size
          buffering_interval  = backup.value.buffering_interval
          compression_format  = backup.value.compression_format
          kms_key_arn         = var.kms_key_arn

          cloudwatch_logging_options {
            enabled         = true
            log_group_name  = module.log_group.name
            log_stream_name = local.log_stream_backup
          }
        }
      }

      dynamic "data_format_conversion_configuration" {
        for_each = config.value.format_conversion == null ? [] : [config.value.format_conversion]
        iterator = conversion

        content {
          enabled = conversion.value.enabled

          input_format_configuration {
            deserializer {
              dynamic "open_x_json_ser_de" {
                for_each = conversion.value.deserializer.open_x_json == null ? [] : [conversion.value.deserializer.open_x_json]

                content {
                  case_insensitive                         = open_x_json_ser_de.value.case_insensitive
                  column_to_json_key_mappings              = length(open_x_json_ser_de.value.column_to_json_key_mappings) > 0 ? open_x_json_ser_de.value.column_to_json_key_mappings : null
                  convert_dots_in_json_keys_to_underscores = open_x_json_ser_de.value.convert_dots_in_json_keys_to_underscores
                }
              }

              dynamic "hive_json_ser_de" {
                for_each = conversion.value.deserializer.hive_json == null ? [] : [conversion.value.deserializer.hive_json]

                content {
                  timestamp_formats = length(hive_json_ser_de.value.timestamp_formats) > 0 ? hive_json_ser_de.value.timestamp_formats : null
                }
              }
            }
          }

          output_format_configuration {
            serializer {
              dynamic "parquet_ser_de" {
                for_each = conversion.value.serializer.parquet == null ? [] : [conversion.value.serializer.parquet]

                content {
                  compression    = parquet_ser_de.value.compression
                  writer_version = parquet_ser_de.value.writer_version
                }
              }

              dynamic "orc_ser_de" {
                for_each = conversion.value.serializer.orc == null ? [] : [conversion.value.serializer.orc]

                content {
                  compression    = orc_ser_de.value.compression
                  format_version = orc_ser_de.value.format_version
                }
              }
            }
          }

          schema_configuration {
            role_arn      = module.role.arn
            catalog_id    = local.glue_catalog_id
            database_name = conversion.value.schema.database_name
            table_name    = conversion.value.schema.table_name
            version_id    = conversion.value.schema.version_id
          }
        }
      }
    }
  }

  dynamic "redshift_configuration" {
    for_each = var.destination.redshift == null ? [] : [var.destination.redshift]
    iterator = config

    content {
      role_arn           = module.role.arn
      cluster_jdbcurl    = config.value.cluster_jdbcurl
      data_table_name    = config.value.data_table_name
      data_table_columns = config.value.data_table_columns
      copy_options       = config.value.copy_options
      retry_duration     = config.value.retry_duration
      s3_backup_mode     = config.value.s3_backup_mode

      cloudwatch_logging_options {
        enabled         = true
        log_group_name  = module.log_group.name
        log_stream_name = local.log_stream_destination
      }

      secrets_manager_configuration {
        enabled    = true
        secret_arn = config.value.secret_arn
        role_arn   = module.role.arn
      }

      s3_configuration {
        role_arn           = module.role.arn
        bucket_arn         = config.value.s3.bucket_arn
        prefix             = config.value.s3.prefix
        buffering_size     = config.value.s3.buffering_size
        buffering_interval = config.value.s3.buffering_interval
        compression_format = config.value.s3.compression_format
        kms_key_arn        = var.kms_key_arn

        cloudwatch_logging_options {
          enabled         = true
          log_group_name  = module.log_group.name
          log_stream_name = local.log_stream_backup
        }
      }

      dynamic "s3_backup_configuration" {
        for_each = config.value.s3_backup == null ? [] : [config.value.s3_backup]
        iterator = backup

        content {
          role_arn            = module.role.arn
          bucket_arn          = backup.value.bucket_arn
          prefix              = backup.value.prefix
          error_output_prefix = backup.value.error_output_prefix
          buffering_size      = backup.value.buffering_size
          buffering_interval  = backup.value.buffering_interval
          compression_format  = backup.value.compression_format
          kms_key_arn         = var.kms_key_arn

          cloudwatch_logging_options {
            enabled         = true
            log_group_name  = module.log_group.name
            log_stream_name = local.log_stream_backup
          }
        }
      }

      dynamic "processing_configuration" {
        for_each = length(local.processors) > 0 ? [local.processors] : []

        content {
          enabled = true

          dynamic "processors" {
            for_each = processing_configuration.value

            content {
              type = processors.value.type

              dynamic "parameters" {
                for_each = processors.value.parameters

                content {
                  parameter_name  = parameters.value.parameter_name
                  parameter_value = parameters.value.parameter_value
                }
              }
            }
          }
        }
      }
    }
  }

  dynamic "opensearch_configuration" {
    for_each = var.destination.opensearch == null ? [] : [var.destination.opensearch]
    iterator = config

    content {
      role_arn              = module.role.arn
      domain_arn            = config.value.domain_arn
      cluster_endpoint      = config.value.cluster_endpoint
      index_name            = config.value.index_name
      index_rotation_period = config.value.index_rotation_period
      buffering_size        = config.value.buffering_size
      buffering_interval    = config.value.buffering_interval
      retry_duration        = config.value.retry_duration
      s3_backup_mode        = config.value.s3_backup_mode

      cloudwatch_logging_options {
        enabled         = true
        log_group_name  = module.log_group.name
        log_stream_name = local.log_stream_destination
      }

      s3_configuration {
        role_arn            = module.role.arn
        bucket_arn          = config.value.s3.bucket_arn
        prefix              = config.value.s3.prefix
        error_output_prefix = config.value.s3.error_output_prefix
        buffering_size      = config.value.s3.buffering_size
        buffering_interval  = config.value.s3.buffering_interval
        compression_format  = config.value.s3.compression_format
        kms_key_arn         = var.kms_key_arn

        cloudwatch_logging_options {
          enabled         = true
          log_group_name  = module.log_group.name
          log_stream_name = local.log_stream_backup
        }
      }

      dynamic "vpc_config" {
        for_each = var.network == null ? [] : [var.network]

        content {
          role_arn           = module.role.arn
          subnet_ids         = vpc_config.value.subnet_ids
          security_group_ids = vpc_config.value.security_group_ids
        }
      }

      dynamic "processing_configuration" {
        for_each = length(local.processors) > 0 ? [local.processors] : []

        content {
          enabled = true

          dynamic "processors" {
            for_each = processing_configuration.value

            content {
              type = processors.value.type

              dynamic "parameters" {
                for_each = processors.value.parameters

                content {
                  parameter_name  = parameters.value.parameter_name
                  parameter_value = parameters.value.parameter_value
                }
              }
            }
          }
        }
      }
    }
  }

  dynamic "opensearchserverless_configuration" {
    for_each = var.destination.opensearchserverless == null ? [] : [var.destination.opensearchserverless]
    iterator = config

    content {
      role_arn            = module.role.arn
      collection_endpoint = config.value.collection_endpoint
      index_name          = config.value.index_name
      buffering_size      = config.value.buffering_size
      buffering_interval  = config.value.buffering_interval
      retry_duration      = config.value.retry_duration
      s3_backup_mode      = config.value.s3_backup_mode

      cloudwatch_logging_options {
        enabled         = true
        log_group_name  = module.log_group.name
        log_stream_name = local.log_stream_destination
      }

      s3_configuration {
        role_arn            = module.role.arn
        bucket_arn          = config.value.s3.bucket_arn
        prefix              = config.value.s3.prefix
        error_output_prefix = config.value.s3.error_output_prefix
        buffering_size      = config.value.s3.buffering_size
        buffering_interval  = config.value.s3.buffering_interval
        compression_format  = config.value.s3.compression_format
        kms_key_arn         = var.kms_key_arn

        cloudwatch_logging_options {
          enabled         = true
          log_group_name  = module.log_group.name
          log_stream_name = local.log_stream_backup
        }
      }

      dynamic "vpc_config" {
        for_each = var.network == null ? [] : [var.network]

        content {
          role_arn           = module.role.arn
          subnet_ids         = vpc_config.value.subnet_ids
          security_group_ids = vpc_config.value.security_group_ids
        }
      }

      dynamic "processing_configuration" {
        for_each = length(local.processors) > 0 ? [local.processors] : []

        content {
          enabled = true

          dynamic "processors" {
            for_each = processing_configuration.value

            content {
              type = processors.value.type

              dynamic "parameters" {
                for_each = processors.value.parameters

                content {
                  parameter_name  = parameters.value.parameter_name
                  parameter_value = parameters.value.parameter_value
                }
              }
            }
          }
        }
      }
    }
  }

  dynamic "http_endpoint_configuration" {
    for_each = var.destination.http_endpoint == null ? [] : [var.destination.http_endpoint]
    iterator = config

    content {
      role_arn           = module.role.arn
      url                = config.value.url
      name               = config.value.name
      buffering_size     = config.value.buffering_size
      buffering_interval = config.value.buffering_interval
      retry_duration     = config.value.retry_duration
      s3_backup_mode     = config.value.s3_backup_mode

      cloudwatch_logging_options {
        enabled         = true
        log_group_name  = module.log_group.name
        log_stream_name = local.log_stream_destination
      }

      request_configuration {
        content_encoding = config.value.content_encoding

        dynamic "common_attributes" {
          for_each = config.value.common_attributes

          content {
            name  = common_attributes.key
            value = common_attributes.value
          }
        }
      }

      dynamic "secrets_manager_configuration" {
        for_each = config.value.secret_arn == null ? [] : [config.value.secret_arn]

        content {
          enabled    = true
          secret_arn = secrets_manager_configuration.value
          role_arn   = module.role.arn
        }
      }

      s3_configuration {
        role_arn            = module.role.arn
        bucket_arn          = config.value.s3.bucket_arn
        prefix              = config.value.s3.prefix
        error_output_prefix = config.value.s3.error_output_prefix
        buffering_size      = config.value.s3.buffering_size
        buffering_interval  = config.value.s3.buffering_interval
        compression_format  = config.value.s3.compression_format
        kms_key_arn         = var.kms_key_arn

        cloudwatch_logging_options {
          enabled         = true
          log_group_name  = module.log_group.name
          log_stream_name = local.log_stream_backup
        }
      }

      dynamic "processing_configuration" {
        for_each = length(local.processors) > 0 ? [local.processors] : []

        content {
          enabled = true

          dynamic "processors" {
            for_each = processing_configuration.value

            content {
              type = processors.value.type

              dynamic "parameters" {
                for_each = processors.value.parameters

                content {
                  parameter_name  = parameters.value.parameter_name
                  parameter_value = parameters.value.parameter_value
                }
              }
            }
          }
        }
      }
    }
  }

  dynamic "splunk_configuration" {
    for_each = var.destination.splunk == null ? [] : [var.destination.splunk]
    iterator = config

    content {
      hec_endpoint               = config.value.hec_endpoint
      hec_endpoint_type          = config.value.hec_endpoint_type
      hec_acknowledgment_timeout = config.value.hec_acknowledgment_timeout
      buffering_size             = config.value.buffering_size
      buffering_interval         = config.value.buffering_interval
      retry_duration             = config.value.retry_duration
      s3_backup_mode             = config.value.s3_backup_mode

      cloudwatch_logging_options {
        enabled         = true
        log_group_name  = module.log_group.name
        log_stream_name = local.log_stream_destination
      }

      secrets_manager_configuration {
        enabled    = true
        secret_arn = config.value.secret_arn
        role_arn   = module.role.arn
      }

      s3_configuration {
        role_arn            = module.role.arn
        bucket_arn          = config.value.s3.bucket_arn
        prefix              = config.value.s3.prefix
        error_output_prefix = config.value.s3.error_output_prefix
        buffering_size      = config.value.s3.buffering_size
        buffering_interval  = config.value.s3.buffering_interval
        compression_format  = config.value.s3.compression_format
        kms_key_arn         = var.kms_key_arn

        cloudwatch_logging_options {
          enabled         = true
          log_group_name  = module.log_group.name
          log_stream_name = local.log_stream_backup
        }
      }

      dynamic "processing_configuration" {
        for_each = length(local.processors) > 0 ? [local.processors] : []

        content {
          enabled = true

          dynamic "processors" {
            for_each = processing_configuration.value

            content {
              type = processors.value.type

              dynamic "parameters" {
                for_each = processors.value.parameters

                content {
                  parameter_name  = parameters.value.parameter_name
                  parameter_value = parameters.value.parameter_value
                }
              }
            }
          }
        }
      }
    }
  }

  # Firehose checks the role's access when the stream is created, so the inline policy must exist
  # first. The log group reference above orders the group only; depends_on also waits for the
  # DestinationDelivery and BackupDelivery streams the child creates.
  depends_on = [module.role, module.log_group]
}
