variable "application" {
  description = "Application label. First part of the rendered name <application>-<environment>-<name> and the Application tag. One or more of A-Z a-z 0-9 _ . - (the Firehose stream name character set)."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_.-]+$", var.application))
    error_message = "application is \"${var.application}\". Allowed: one or more of A-Z a-z 0-9 _ . - (the Firehose stream name character set)."
  }
}

variable "environment" {
  description = "Environment label: dev, staging or prod. A label only; no default or setting depends on it."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "environment is \"${var.environment}\". Allowed values: dev, staging, prod."
  }
}

variable "name" {
  description = "Component name. Last part of the rendered name <application>-<environment>-<name>, which is the stream name (with the aws-waf-logs- prefix when waf_logs_prefix is true). One or more of A-Z a-z 0-9 _ . -. The stream name is at most 64 characters and is checked at plan; changing it replaces the stream."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_.-]+$", var.name))
    error_message = "name is \"${var.name}\". Allowed: one or more of A-Z a-z 0-9 _ . - (the Firehose stream name character set)."
  }

  validation {
    condition     = length("${var.waf_logs_prefix ? "aws-waf-logs-" : ""}${var.application}-${var.environment}-${var.name}") <= 64
    error_message = "The stream name \"${var.waf_logs_prefix ? "aws-waf-logs-" : ""}${var.application}-${var.environment}-${var.name}\" is ${length("${var.waf_logs_prefix ? "aws-waf-logs-" : ""}${var.application}-${var.environment}-${var.name}")} characters. Allowed: at most 64 (the Firehose stream name limit; there is no truncation rule for Firehose names)."
  }
}

variable "waf_logs_prefix" {
  description = "Prefix the stream name with aws-waf-logs-, which AWS WAF requires of a logging destination. The rendered name and the Name tag keep <application>-<environment>-<name>. WAF needs a Direct PUT stream in the same account and Region, so this cannot be combined with stream_source.kinesis_stream. Changing it replaces the stream."
  type        = bool
  default     = false
  nullable    = false

  validation {
    condition     = !var.waf_logs_prefix || var.stream_source.kinesis_stream == null
    error_message = "waf_logs_prefix = true is set together with stream_source.kinesis_stream. Allowed: waf_logs_prefix only on a Direct PUT stream (AWS WAF writes with PutRecordBatch)."
  }
}

variable "tags" {
  description = "Additional tags for every taggable resource (stream, role, log group, alarms). At most 46 entries; keys 1 to 128 and values 0 to 256 characters of letters, digits, spaces and _ . : / = + @ -; keys must not start with aws:, must be unique ignoring case, and must not be a case variant of Application, Environment, Name or ManagedBy. Governance tags are merged last and win."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(var.tags) <= 46
    error_message = "tags has ${length(var.tags)} entries. Allowed: at most 46 (AWS allows 50 per resource and the module adds 4 governance tags)."
  }

  validation {
    condition = alltrue([
      for key, value in var.tags :
      can(regex("^[\\p{L}\\p{Z}\\p{N}_.:/=+@-]{1,128}$", key)) && can(regex("^[\\p{L}\\p{Z}\\p{N}_.:/=+@-]{0,256}$", value))
    ])
    error_message = "tags keys must be 1 to 128 and values 0 to 256 characters of letters, digits, spaces and _ . : / = + @ - (the set every child resource accepts). Invalid keys: ${join(", ", [for key, value in var.tags : key if !(can(regex("^[\\p{L}\\p{Z}\\p{N}_.:/=+@-]{1,128}$", key)) && can(regex("^[\\p{L}\\p{Z}\\p{N}_.:/=+@-]{0,256}$", value)))])}."
  }

  validation {
    condition     = alltrue([for key in keys(var.tags) : !startswith(lower(key), "aws:")])
    error_message = "tags keys ${jsonencode([for key in keys(var.tags) : key if startswith(lower(key), "aws:")])} use the reserved aws: prefix. Allowed: keys that do not start with aws: in any casing."
  }

  validation {
    condition = length(distinct([for key in keys(var.tags) : lower(key)])) == length(var.tags) && alltrue([
      for key in keys(var.tags) :
      !contains(["application", "environment", "name", "managedby"], lower(key)) || contains(["Application", "Environment", "Name", "ManagedBy"], key)
    ])
    error_message = "tags keys must be unique ignoring case and must not be a case variant of Application, Environment, Name or ManagedBy (IAM tag keys are not case-sensitive). Got: ${jsonencode(keys(var.tags))}."
  }
}

variable "kms_key_arn" {
  description = "ARN of the customer managed KMS key that encrypts the stream (server-side encryption for Direct PUT), every S3 object Firehose writes and the error log group. Required. Key ARN only (key/<uuid> or key/mrk-<32 hex>); key IDs and aliases are rejected. The key must be enabled, symmetric (SYMMETRIC_DEFAULT), ENCRYPT_DECRYPT and in the caller's account and Region. Create it with security/kms at the root of your stack and pass its arn; the README lists the key policy statements it needs."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/([0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}|mrk-[0-9a-f]{32})$", var.kms_key_arn))
    error_message = "kms_key_arn is \"${var.kms_key_arn}\". Allowed: a KMS key ARN arn:<partition>:kms:<region>:<account>:key/<uuid or mrk-32 hex>. Key IDs, aliases and AWS managed keys are not accepted."
  }
}

variable "permissions_boundary_arn" {
  description = "Optional IAM policy ARN set as the permissions boundary of the delivery role. null sets none."
  type        = string
  default     = null

  validation {
    condition     = var.permissions_boundary_arn == null ? true : can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", var.permissions_boundary_arn)) && length(var.permissions_boundary_arn) <= 2048
    error_message = "permissions_boundary_arn is \"${coalesce(var.permissions_boundary_arn, "null")}\". Allowed: null or an IAM policy ARN arn:<partition>:iam::<aws or account>:policy/<path><name>, at most 2048 characters."
  }
}

variable "stream_source" {
  description = "Record source. The default {} is Direct PUT: producers call PutRecord and PutRecordBatch, and the stream is encrypted with kms_key_arn. kinesis_stream reads from a Kinesis data stream instead: stream_arn is the stream and kms_key_arn is the key that encrypts it (the delivery role gets kms:Decrypt on it). Firehose server-side encryption is not available with a Kinesis source; data at rest is protected by the source stream's key and SSE-KMS on S3. Changing the source replaces the stream."
  type = object({
    kinesis_stream = optional(object({
      stream_arn  = string
      kms_key_arn = optional(string)
    }))
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.stream_source.kinesis_stream == null ? true : can(regex("^arn:aws[a-z-]*:kinesis:[a-z0-9-]+:[0-9]{12}:stream/[A-Za-z0-9_.-]{1,128}$", var.stream_source.kinesis_stream.stream_arn))
    error_message = "stream_source.kinesis_stream.stream_arn is \"${try(var.stream_source.kinesis_stream.stream_arn, "null")}\". Allowed: a Kinesis data stream ARN arn:<partition>:kinesis:<region>:<account>:stream/<name>."
  }

  validation {
    condition     = var.stream_source.kinesis_stream == null ? true : var.stream_source.kinesis_stream.kms_key_arn != null
    error_message = "stream_source.kinesis_stream.kms_key_arn is null. Allowed: the ARN of the customer managed key that encrypts the source stream; the delivery role needs kms:Decrypt on it."
  }

  validation {
    condition     = try(var.stream_source.kinesis_stream.kms_key_arn, null) == null ? true : can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/([0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}|mrk-[0-9a-f]{32})$", var.stream_source.kinesis_stream.kms_key_arn))
    error_message = "stream_source.kinesis_stream.kms_key_arn is \"${coalesce(try(var.stream_source.kinesis_stream.kms_key_arn, null), "null")}\". Allowed: a KMS key ARN arn:<partition>:kms:<region>:<account>:key/<uuid or mrk-32 hex>. Key IDs and aliases are not accepted."
  }
}

variable "destination" {
  description = "Exactly one destination object: extended_s3, redshift, opensearch, opensearchserverless, http_endpoint or splunk. Every destination has an s3 target (for extended_s3 the delivery bucket; for redshift the staging bucket; for the others the backup bucket for failed or all records). The module always sets kms_key_arn on every S3 block. Credentials are taken only as a Secrets Manager secret_arn; there is no password, token or access key field. Changing the destination type replaces the stream. See the README for every field and default."
  type = object({
    extended_s3 = optional(object({
      s3 = object({
        bucket_arn          = string
        prefix              = optional(string)
        error_output_prefix = optional(string)
        buffering_size      = optional(number, 5)
        buffering_interval  = optional(number, 300)
        compression_format  = optional(string, "UNCOMPRESSED")
        cross_account       = optional(bool, false)
      })
      custom_time_zone = optional(string, "UTC")
      file_extension   = optional(string)
      dynamic_partitioning = optional(object({
        retry_duration = optional(number, 300)
      }))
      s3_backup_mode = optional(string, "Disabled")
      s3_backup = optional(object({
        bucket_arn          = string
        prefix              = optional(string)
        error_output_prefix = optional(string)
        buffering_size      = optional(number, 5)
        buffering_interval  = optional(number, 300)
        compression_format  = optional(string, "UNCOMPRESSED")
        cross_account       = optional(bool, false)
      }))
      format_conversion = optional(object({
        enabled = optional(bool, true)
        deserializer = object({
          open_x_json = optional(object({
            case_insensitive                         = optional(bool, true)
            column_to_json_key_mappings              = optional(map(string), {})
            convert_dots_in_json_keys_to_underscores = optional(bool, false)
          }))
          hive_json = optional(object({
            timestamp_formats = optional(list(string), [])
          }))
        })
        serializer = object({
          parquet = optional(object({
            compression    = optional(string, "SNAPPY")
            writer_version = optional(string, "V1")
          }))
          orc = optional(object({
            compression    = optional(string, "SNAPPY")
            format_version = optional(string, "V0_12")
          }))
        })
        schema = object({
          database_name = string
          table_name    = string
          catalog_id    = optional(string)
          version_id    = optional(string, "LATEST")
        })
      }))
    }))

    redshift = optional(object({
      cluster_jdbcurl    = string
      data_table_name    = string
      data_table_columns = optional(string)
      copy_options       = optional(string)
      retry_duration     = optional(number, 3600)
      secret_arn         = optional(string)
      secret_kms_key_arn = optional(string)
      s3 = object({
        bucket_arn          = string
        prefix              = optional(string)
        error_output_prefix = optional(string)
        buffering_size      = optional(number, 5)
        buffering_interval  = optional(number, 300)
        compression_format  = optional(string, "UNCOMPRESSED")
        cross_account       = optional(bool, false)
      })
      s3_backup_mode = optional(string, "Disabled")
      s3_backup = optional(object({
        bucket_arn          = string
        prefix              = optional(string)
        error_output_prefix = optional(string)
        buffering_size      = optional(number, 5)
        buffering_interval  = optional(number, 300)
        compression_format  = optional(string, "UNCOMPRESSED")
        cross_account       = optional(bool, false)
      }))
    }))

    opensearch = optional(object({
      domain_arn            = optional(string)
      cluster_endpoint      = optional(string)
      index_name            = string
      index_rotation_period = optional(string, "OneDay")
      buffering_size        = optional(number, 5)
      buffering_interval    = optional(number, 300)
      retry_duration        = optional(number, 300)
      s3_backup_mode        = optional(string, "FailedDocumentsOnly")
      s3 = object({
        bucket_arn          = string
        prefix              = optional(string)
        error_output_prefix = optional(string)
        buffering_size      = optional(number, 5)
        buffering_interval  = optional(number, 300)
        compression_format  = optional(string, "UNCOMPRESSED")
        cross_account       = optional(bool, false)
      })
    }))

    opensearchserverless = optional(object({
      collection_arn      = string
      collection_endpoint = string
      index_name          = string
      buffering_size      = optional(number, 5)
      buffering_interval  = optional(number, 300)
      retry_duration      = optional(number, 300)
      s3_backup_mode      = optional(string, "FailedDocumentsOnly")
      s3 = object({
        bucket_arn          = string
        prefix              = optional(string)
        error_output_prefix = optional(string)
        buffering_size      = optional(number, 5)
        buffering_interval  = optional(number, 300)
        compression_format  = optional(string, "UNCOMPRESSED")
        cross_account       = optional(bool, false)
      })
    }))

    http_endpoint = optional(object({
      url                = string
      name               = optional(string)
      content_encoding   = optional(string, "NONE")
      common_attributes  = optional(map(string), {})
      buffering_size     = optional(number, 5)
      buffering_interval = optional(number, 300)
      retry_duration     = optional(number, 300)
      s3_backup_mode     = optional(string, "FailedDataOnly")
      secret_arn         = optional(string)
      secret_kms_key_arn = optional(string)
      s3 = object({
        bucket_arn          = string
        prefix              = optional(string)
        error_output_prefix = optional(string)
        buffering_size      = optional(number, 5)
        buffering_interval  = optional(number, 300)
        compression_format  = optional(string, "UNCOMPRESSED")
        cross_account       = optional(bool, false)
      })
    }))

    splunk = optional(object({
      hec_endpoint               = string
      hec_endpoint_type          = optional(string, "Raw")
      hec_acknowledgment_timeout = optional(number, 180)
      buffering_size             = optional(number, 5)
      buffering_interval         = optional(number, 60)
      retry_duration             = optional(number, 3600)
      s3_backup_mode             = optional(string, "FailedEventsOnly")
      secret_arn                 = optional(string)
      secret_kms_key_arn         = optional(string)
      s3 = object({
        bucket_arn          = string
        prefix              = optional(string)
        error_output_prefix = optional(string)
        buffering_size      = optional(number, 5)
        buffering_interval  = optional(number, 300)
        compression_format  = optional(string, "UNCOMPRESSED")
        cross_account       = optional(bool, false)
      })
    }))
  })
  nullable = false

  # X1
  validation {
    condition     = length([for type, config in var.destination : type if config != null]) == 1
    error_message = "destination sets ${length([for type, config in var.destination : type if config != null])} destination objects ${jsonencode([for type, config in var.destination : type if config != null])}. Allowed: exactly one of extended_s3, redshift, opensearch, opensearchserverless, http_endpoint, splunk."
  }

  validation {
    condition = alltrue([
      for key, target in merge(
        { for type, config in var.destination : "${type}.s3" => config.s3 if config != null },
        { for type, config in var.destination : "${type}.s3_backup" => config.s3_backup if try(config.s3_backup, null) != null },
      ) : can(regex("^arn:aws[a-z-]*:s3:::[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]$", target.bucket_arn))
    ])
    error_message = "Invalid S3 bucket ARNs: ${jsonencode({
      for key, target in merge(
        { for type, config in var.destination : "${type}.s3" => config.s3 if config != null },
        { for type, config in var.destination : "${type}.s3_backup" => config.s3_backup if try(config.s3_backup, null) != null },
      ) : key => target.bucket_arn if !can(regex("^arn:aws[a-z-]*:s3:::[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]$", target.bucket_arn))
    })}. Allowed: arn:<partition>:s3:::<bucket name>."
  }

  validation {
    condition = alltrue([
      for key, target in merge(
        { for type, config in var.destination : "${type}.s3" => config.s3 if config != null },
        { for type, config in var.destination : "${type}.s3_backup" => config.s3_backup if try(config.s3_backup, null) != null },
      ) : floor(target.buffering_size) == target.buffering_size && target.buffering_size >= 1 && target.buffering_size <= 128 && floor(target.buffering_interval) == target.buffering_interval && target.buffering_interval >= 60 && target.buffering_interval <= 900
    ])
    error_message = "Invalid S3 buffering: ${jsonencode({
      for key, target in merge(
        { for type, config in var.destination : "${type}.s3" => config.s3 if config != null },
        { for type, config in var.destination : "${type}.s3_backup" => config.s3_backup if try(config.s3_backup, null) != null },
      ) : key => { buffering_size = target.buffering_size, buffering_interval = target.buffering_interval }
      if !(floor(target.buffering_size) == target.buffering_size && target.buffering_size >= 1 && target.buffering_size <= 128 && floor(target.buffering_interval) == target.buffering_interval && target.buffering_interval >= 60 && target.buffering_interval <= 900)
    })}. Allowed: buffering_size a whole number of MB from 1 to 128, buffering_interval a whole number of seconds from 60 to 900."
  }

  validation {
    condition = alltrue([
      for key, target in merge(
        { for type, config in var.destination : "${type}.s3" => config.s3 if config != null },
        { for type, config in var.destination : "${type}.s3_backup" => config.s3_backup if try(config.s3_backup, null) != null },
      ) : contains(["UNCOMPRESSED", "GZIP", "ZIP", "Snappy", "HADOOP_SNAPPY"], target.compression_format)
    ])
    error_message = "Invalid S3 compression_format: ${jsonencode({
      for key, target in merge(
        { for type, config in var.destination : "${type}.s3" => config.s3 if config != null },
        { for type, config in var.destination : "${type}.s3_backup" => config.s3_backup if try(config.s3_backup, null) != null },
      ) : key => target.compression_format if !contains(["UNCOMPRESSED", "GZIP", "ZIP", "Snappy", "HADOOP_SNAPPY"], target.compression_format)
    })}. Allowed: UNCOMPRESSED, GZIP, ZIP, Snappy, HADOOP_SNAPPY."
  }

  validation {
    condition = alltrue([
      for key, target in merge(
        { for type, config in var.destination : "${type}.s3" => config.s3 if config != null },
        { for type, config in var.destination : "${type}.s3_backup" => config.s3_backup if try(config.s3_backup, null) != null },
      ) : (target.prefix == null ? 0 : length(target.prefix)) <= 1024 && (target.error_output_prefix == null ? 0 : length(target.error_output_prefix)) <= 1024
    ])
    error_message = "S3 prefix or error_output_prefix is longer than 1024 characters on: ${join(", ", [
      for key, target in merge(
        { for type, config in var.destination : "${type}.s3" => config.s3 if config != null },
        { for type, config in var.destination : "${type}.s3_backup" => config.s3_backup if try(config.s3_backup, null) != null },
      ) : key if !((target.prefix == null ? 0 : length(target.prefix)) <= 1024 && (target.error_output_prefix == null ? 0 : length(target.error_output_prefix)) <= 1024)
    ])}. Allowed: at most 1024 characters each (the evaluated length limit of 512 is checked by AWS at delivery)."
  }

  # X5
  validation {
    condition = alltrue([
      for key, target in merge(
        { for type, config in var.destination : "${type}.s3" => config.s3 if config != null },
        { for type, config in var.destination : "${type}.s3_backup" => config.s3_backup if try(config.s3_backup, null) != null },
      ) : target.error_output_prefix == null ? true : (!strcontains(target.error_output_prefix, "!{") || strcontains(target.error_output_prefix, "!{firehose:error-output-type}"))
    ])
    error_message = "S3 error_output_prefix uses expressions without !{firehose:error-output-type}: ${jsonencode({
      for key, target in merge(
        { for type, config in var.destination : "${type}.s3" => config.s3 if config != null },
        { for type, config in var.destination : "${type}.s3_backup" => config.s3_backup if try(config.s3_backup, null) != null },
      ) : key => target.error_output_prefix if target.error_output_prefix == null ? false : (strcontains(target.error_output_prefix, "!{") && !strcontains(target.error_output_prefix, "!{firehose:error-output-type}"))
    })}. Allowed: an error_output_prefix with no !{...} expression, or one that contains !{firehose:error-output-type}."
  }

  # X3
  validation {
    condition = var.destination.extended_s3 == null ? true : (var.destination.extended_s3.dynamic_partitioning == null ? true : (
      can(regex("!\\{partitionKeyFrom(Query|Lambda):", var.destination.extended_s3.s3.prefix)) && try(length(var.destination.extended_s3.s3.error_output_prefix) > 0, false)
    ))
    error_message = "destination.extended_s3.dynamic_partitioning is set with s3.prefix = ${jsonencode(try(var.destination.extended_s3.s3.prefix, null))} and s3.error_output_prefix = ${jsonencode(try(var.destination.extended_s3.s3.error_output_prefix, null))}. Allowed: a prefix that contains a partition key expression (!{partitionKeyFromQuery:<key>} or !{partitionKeyFromLambda:<key>}) and a non-empty error_output_prefix."
  }

  validation {
    condition = var.destination.extended_s3 == null ? true : (
      length(var.destination.extended_s3.custom_time_zone) <= 50 && (var.destination.extended_s3.file_extension == null ? true : length(var.destination.extended_s3.file_extension) <= 50 && can(regex("^$|^\\.[0-9a-z!_.*'()-]+$", var.destination.extended_s3.file_extension)))
    )
    error_message = "destination.extended_s3 has custom_time_zone = ${jsonencode(try(var.destination.extended_s3.custom_time_zone, null))} and file_extension = ${jsonencode(try(var.destination.extended_s3.file_extension, null))}. Allowed: custom_time_zone UTC or an IANA time zone of at most 50 characters; file_extension null, empty, or . followed by 0-9 a-z ! _ . * ' ( ) -, at most 50 characters."
  }

  # X10
  validation {
    condition = try(var.destination.extended_s3.format_conversion, null) == null ? true : (
      (var.destination.extended_s3.format_conversion.deserializer.open_x_json != null) != (var.destination.extended_s3.format_conversion.deserializer.hive_json != null) &&
      (var.destination.extended_s3.format_conversion.serializer.parquet != null) != (var.destination.extended_s3.format_conversion.serializer.orc != null)
    )
    error_message = "destination.extended_s3.format_conversion sets deserializers ${jsonencode(try([for kind, config in var.destination.extended_s3.format_conversion.deserializer : kind if config != null], []))} and serializers ${jsonencode(try([for kind, config in var.destination.extended_s3.format_conversion.serializer : kind if config != null], []))}. Allowed: exactly one deserializer (open_x_json or hive_json) and exactly one serializer (parquet or orc)."
  }

  validation {
    condition = try(var.destination.extended_s3.format_conversion, null) == null ? true : alltrue([
      var.destination.extended_s3.format_conversion.serializer.parquet == null ? true : contains(["UNCOMPRESSED", "GZIP", "SNAPPY"], var.destination.extended_s3.format_conversion.serializer.parquet.compression) && contains(["V1", "V2"], var.destination.extended_s3.format_conversion.serializer.parquet.writer_version),
      var.destination.extended_s3.format_conversion.serializer.orc == null ? true : contains(["NONE", "ZLIB", "SNAPPY"], var.destination.extended_s3.format_conversion.serializer.orc.compression) && contains(["V0_11", "V0_12"], var.destination.extended_s3.format_conversion.serializer.orc.format_version),
      length(var.destination.extended_s3.format_conversion.schema.database_name) > 0,
      length(var.destination.extended_s3.format_conversion.schema.table_name) > 0,
      var.destination.extended_s3.format_conversion.schema.catalog_id == null ? true : can(regex("^[0-9]{12}$", var.destination.extended_s3.format_conversion.schema.catalog_id)),
    ])
    error_message = "destination.extended_s3.format_conversion is invalid: serializer = ${jsonencode(try(var.destination.extended_s3.format_conversion.serializer, null))}, schema = ${jsonencode(try(var.destination.extended_s3.format_conversion.schema, null))}. Allowed: parquet compression UNCOMPRESSED, GZIP or SNAPPY with writer_version V1 or V2; orc compression NONE, ZLIB or SNAPPY with format_version V0_11 or V0_12; non-empty database_name and table_name; catalog_id null or a 12-digit account ID."
  }

  # X15. AWS: SizeInMBs cannot be less than 64 when record format conversion is enabled
  # (enable-record-format-conversion.html). AWS documents no such minimum for dynamic partitioning.
  validation {
    condition     = try(var.destination.extended_s3.format_conversion.enabled, false) ? var.destination.extended_s3.s3.buffering_size >= 64 : true
    error_message = "destination.extended_s3.format_conversion is enabled with s3.buffering_size = ${jsonencode(try(var.destination.extended_s3.s3.buffering_size, null))}. Allowed: s3.buffering_size from 64 to 128 MB while format conversion is enabled (AWS rejects a smaller buffer)."
  }

  # X16. AWS: with record format conversion, the S3 compression must be UNCOMPRESSED
  # (enable-record-format-conversion.html).
  validation {
    condition     = try(var.destination.extended_s3.format_conversion.enabled, false) ? var.destination.extended_s3.s3.compression_format == "UNCOMPRESSED" : true
    error_message = "destination.extended_s3.format_conversion is enabled with s3.compression_format = ${jsonencode(try(var.destination.extended_s3.s3.compression_format, null))}. Allowed: UNCOMPRESSED only while format conversion is enabled (AWS rejects any other compression)."
  }

  # X4
  validation {
    condition = var.destination.redshift == null ? true : (
      !strcontains(coalesce(var.destination.redshift.s3.prefix, "-"), "!{") && var.destination.redshift.s3.error_output_prefix == null && contains(["UNCOMPRESSED", "GZIP"], var.destination.redshift.s3.compression_format)
    )
    error_message = "destination.redshift.s3 has prefix = ${jsonencode(try(var.destination.redshift.s3.prefix, null))}, error_output_prefix = ${jsonencode(try(var.destination.redshift.s3.error_output_prefix, null))}, compression_format = ${jsonencode(try(var.destination.redshift.s3.compression_format, null))}. Allowed on the Redshift staging bucket: a prefix with no !{...} expression, error_output_prefix null, compression_format UNCOMPRESSED or GZIP."
  }

  validation {
    condition = var.destination.redshift == null ? true : (
      can(regex("^jdbc:redshift://.+", var.destination.redshift.cluster_jdbcurl)) && length(var.destination.redshift.data_table_name) > 0
    )
    error_message = "destination.redshift has cluster_jdbcurl = ${jsonencode(try(var.destination.redshift.cluster_jdbcurl, null))} and data_table_name = ${jsonencode(try(var.destination.redshift.data_table_name, null))}. Allowed: a jdbc:redshift://<host>:<port>/<database> URL and a non-empty table name."
  }

  # X6
  validation {
    condition     = var.destination.opensearch == null ? true : (var.destination.opensearch.domain_arn == null) != (var.destination.opensearch.cluster_endpoint == null)
    error_message = "destination.opensearch has domain_arn = ${jsonencode(try(var.destination.opensearch.domain_arn, null))} and cluster_endpoint = ${jsonencode(try(var.destination.opensearch.cluster_endpoint, null))}. Allowed: exactly one of domain_arn or cluster_endpoint."
  }

  validation {
    condition = var.destination.opensearch == null ? true : alltrue([
      var.destination.opensearch.domain_arn == null ? true : can(regex("^arn:aws[a-z-]*:es:[a-z0-9-]+:[0-9]{12}:domain/[a-z][a-z0-9-]{2,27}$", var.destination.opensearch.domain_arn)),
      var.destination.opensearch.cluster_endpoint == null ? true : can(regex("^https://.+", var.destination.opensearch.cluster_endpoint)),
      length(var.destination.opensearch.index_name) > 0,
      contains(["NoRotation", "OneHour", "OneDay", "OneWeek", "OneMonth"], var.destination.opensearch.index_rotation_period),
    ])
    error_message = "destination.opensearch has domain_arn = ${jsonencode(try(var.destination.opensearch.domain_arn, null))}, cluster_endpoint = ${jsonencode(try(var.destination.opensearch.cluster_endpoint, null))}, index_name = ${jsonencode(try(var.destination.opensearch.index_name, null))}, index_rotation_period = ${jsonencode(try(var.destination.opensearch.index_rotation_period, null))}. Allowed: an es domain ARN arn:<partition>:es:<region>:<account>:domain/<name>, an https:// cluster endpoint, a non-empty index_name, and index_rotation_period NoRotation, OneHour, OneDay, OneWeek or OneMonth."
  }

  validation {
    condition = var.destination.opensearchserverless == null ? true : alltrue([
      can(regex("^arn:aws[a-z-]*:aoss:[a-z0-9-]+:[0-9]{12}:collection/[a-z0-9]{3,40}$", var.destination.opensearchserverless.collection_arn)),
      can(regex("^https://.+", var.destination.opensearchserverless.collection_endpoint)),
      length(var.destination.opensearchserverless.index_name) > 0,
    ])
    error_message = "destination.opensearchserverless has collection_arn = ${jsonencode(try(var.destination.opensearchserverless.collection_arn, null))}, collection_endpoint = ${jsonencode(try(var.destination.opensearchserverless.collection_endpoint, null))}, index_name = ${jsonencode(try(var.destination.opensearchserverless.index_name, null))}. Allowed: arn:<partition>:aoss:<region>:<account>:collection/<id>, an https:// collection endpoint and a non-empty index_name."
  }

  # X13
  validation {
    condition = var.destination.http_endpoint == null ? true : alltrue([
      can(regex("^https://.+", var.destination.http_endpoint.url)) && length(var.destination.http_endpoint.url) <= 1000,
      contains(["NONE", "GZIP"], var.destination.http_endpoint.content_encoding),
      var.destination.http_endpoint.name == null ? true : length(var.destination.http_endpoint.name) >= 1 && length(var.destination.http_endpoint.name) <= 256,
    ])
    error_message = "destination.http_endpoint has url = ${jsonencode(try(var.destination.http_endpoint.url, null))}, content_encoding = ${jsonencode(try(var.destination.http_endpoint.content_encoding, null))}, name = ${jsonencode(try(var.destination.http_endpoint.name, null))}. Allowed: an https:// URL of at most 1000 characters, content_encoding NONE or GZIP, name null or 1 to 256 characters."
  }

  validation {
    condition = var.destination.splunk == null ? true : alltrue([
      length(var.destination.splunk.hec_endpoint) > 0,
      contains(["Raw", "Event"], var.destination.splunk.hec_endpoint_type),
      floor(var.destination.splunk.hec_acknowledgment_timeout) == var.destination.splunk.hec_acknowledgment_timeout && var.destination.splunk.hec_acknowledgment_timeout >= 180 && var.destination.splunk.hec_acknowledgment_timeout <= 600,
    ])
    error_message = "destination.splunk has hec_endpoint = ${jsonencode(try(var.destination.splunk.hec_endpoint, null))}, hec_endpoint_type = ${jsonencode(try(var.destination.splunk.hec_endpoint_type, null))}, hec_acknowledgment_timeout = ${jsonencode(try(var.destination.splunk.hec_acknowledgment_timeout, null))}. Allowed: a non-empty HEC endpoint, hec_endpoint_type Raw or Event, hec_acknowledgment_timeout a whole number from 180 to 600 seconds."
  }

  # X8
  validation {
    condition     = alltrue([for type in ["redshift", "splunk"] : var.destination[type] == null ? true : var.destination[type].secret_arn != null])
    error_message = "secret_arn is null on ${jsonencode([for type in ["redshift", "splunk"] : type if var.destination[type] == null ? false : var.destination[type].secret_arn == null])}. Allowed: Redshift and Splunk destinations take their credentials only from a Secrets Manager secret ARN."
  }

  validation {
    condition = alltrue([
      for type in ["redshift", "http_endpoint", "splunk"] : var.destination[type] == null ? true : (
        (var.destination[type].secret_arn == null ? true : can(regex("^arn:aws[a-z-]*:secretsmanager:[a-z0-9-]+:[0-9]{12}:secret:[A-Za-z0-9/_+=.@-]+$", var.destination[type].secret_arn))) &&
        (var.destination[type].secret_kms_key_arn == null ? true : can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/([0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}|mrk-[0-9a-f]{32})$", var.destination[type].secret_kms_key_arn)))
      )
    ])
    error_message = "Invalid secret settings: ${jsonencode({
      for type in ["redshift", "http_endpoint", "splunk"] : type => { secret_arn = var.destination[type].secret_arn, secret_kms_key_arn = var.destination[type].secret_kms_key_arn }
      if var.destination[type] == null ? false : !(
        (var.destination[type].secret_arn == null ? true : can(regex("^arn:aws[a-z-]*:secretsmanager:[a-z0-9-]+:[0-9]{12}:secret:[A-Za-z0-9/_+=.@-]+$", var.destination[type].secret_arn))) &&
        (var.destination[type].secret_kms_key_arn == null ? true : can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/([0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}|mrk-[0-9a-f]{32})$", var.destination[type].secret_kms_key_arn)))
      )
    })}. Allowed: secret_arn a Secrets Manager secret ARN arn:<partition>:secretsmanager:<region>:<account>:secret:<name>; secret_kms_key_arn null (falls back to kms_key_arn) or a KMS key ARN."
  }

  # X9
  validation {
    condition     = alltrue([for type in ["extended_s3", "redshift"] : var.destination[type] == null ? true : (var.destination[type].s3_backup_mode == "Enabled") == (var.destination[type].s3_backup != null)])
    error_message = "s3_backup_mode and s3_backup disagree on ${jsonencode([for type in ["extended_s3", "redshift"] : type if var.destination[type] == null ? false : (var.destination[type].s3_backup_mode == "Enabled") != (var.destination[type].s3_backup != null)])}. Allowed: s3_backup_mode = \"Enabled\" together with an s3_backup target, or s3_backup_mode = \"Disabled\" with s3_backup null."
  }

  validation {
    condition = alltrue([
      for type, config in var.destination : config == null ? true : contains(lookup({
        extended_s3          = ["Disabled", "Enabled"]
        redshift             = ["Disabled", "Enabled"]
        opensearch           = ["FailedDocumentsOnly", "AllDocuments"]
        opensearchserverless = ["FailedDocumentsOnly", "AllDocuments"]
        http_endpoint        = ["FailedDataOnly", "AllData"]
        splunk               = ["FailedEventsOnly", "AllEvents"]
      }, type, []), config.s3_backup_mode)
    ])
    error_message = "Invalid s3_backup_mode: ${jsonencode({ for type, config in var.destination : type => config.s3_backup_mode if config != null })}. Allowed: extended_s3 and redshift Disabled or Enabled; opensearch and opensearchserverless FailedDocumentsOnly or AllDocuments; http_endpoint FailedDataOnly or AllData; splunk FailedEventsOnly or AllEvents."
  }

  validation {
    condition = alltrue([
      for type in ["opensearch", "opensearchserverless", "http_endpoint", "splunk"] : var.destination[type] == null ? true : (
        floor(var.destination[type].buffering_size) == var.destination[type].buffering_size && var.destination[type].buffering_size >= 1 && var.destination[type].buffering_size <= (type == "splunk" ? 5 : type == "http_endpoint" ? 64 : 100) &&
        floor(var.destination[type].buffering_interval) == var.destination[type].buffering_interval && var.destination[type].buffering_interval >= 0 && var.destination[type].buffering_interval <= (type == "splunk" ? 60 : 900)
      )
    ])
    error_message = "Invalid destination buffering: ${jsonencode({ for type in ["opensearch", "opensearchserverless", "http_endpoint", "splunk"] : type => { buffering_size = var.destination[type].buffering_size, buffering_interval = var.destination[type].buffering_interval } if var.destination[type] != null })}. Allowed whole numbers: opensearch and opensearchserverless buffering_size 1 to 100 MB and buffering_interval 0 to 900 s; http_endpoint buffering_size 1 to 64 MB and buffering_interval 0 to 900 s; splunk buffering_size 1 to 5 MB and buffering_interval 0 to 60 s."
  }

  validation {
    condition = alltrue([
      for retry in concat(
        [for type, config in var.destination : try(config.retry_duration, null) if config != null],
        [try(var.destination.extended_s3.dynamic_partitioning.retry_duration, null)],
      ) : retry == null ? true : floor(retry) == retry && retry >= 0 && retry <= 7200
    ])
    error_message = "Invalid retry_duration: ${jsonencode(merge(
      { for type, config in var.destination : type => try(config.retry_duration, null) if config != null },
      { "extended_s3.dynamic_partitioning" = try(var.destination.extended_s3.dynamic_partitioning.retry_duration, null) },
    ))}. Allowed: a whole number of seconds from 0 to 7200."
  }
}

variable "processing" {
  description = "Record processing. lambda invokes a transform function (function_arn must be a qualified ARN: version or alias). buffer_size_mb (0.2 to 3), buffer_interval_seconds (0 to 900) and number_of_retries are sent only when set and different from the AWS default (1 MB, 256 KB for Splunk; 60 s; 3), because the provider does not store default-valued parameters. processors adds built-in processors in order before the Lambda processor: RecordDeAggregation, Decompression, CloudWatchLogProcessing, MetadataExtraction, AppendDelimiterToRecord."
  type = object({
    lambda = optional(object({
      function_arn            = string
      buffer_size_mb          = optional(number)
      buffer_interval_seconds = optional(number)
      number_of_retries       = optional(number)
    }))
    processors = optional(list(object({
      type       = string
      parameters = optional(map(string), {})
    })), [])
  })
  default  = {}
  nullable = false

  # X12
  validation {
    condition     = var.processing.lambda == null ? true : can(regex("^arn:aws[a-z-]*:lambda:[a-z0-9-]+:[0-9]{12}:function:[A-Za-z0-9_-]{1,64}:([0-9]+|[A-Za-z0-9_-]{1,128}|\\$LATEST)$", var.processing.lambda.function_arn))
    error_message = "processing.lambda.function_arn is \"${try(var.processing.lambda.function_arn, "null")}\". Allowed: a qualified Lambda function ARN arn:<partition>:lambda:<region>:<account>:function:<name>:<version or alias> (for example compute/lambda qualified_arn)."
  }

  validation {
    condition = var.processing.lambda == null ? true : alltrue([
      var.processing.lambda.buffer_size_mb == null ? true : var.processing.lambda.buffer_size_mb >= 0.2 && var.processing.lambda.buffer_size_mb <= 3,
      var.processing.lambda.buffer_interval_seconds == null ? true : floor(var.processing.lambda.buffer_interval_seconds) == var.processing.lambda.buffer_interval_seconds && var.processing.lambda.buffer_interval_seconds >= 0 && var.processing.lambda.buffer_interval_seconds <= 900,
      var.processing.lambda.number_of_retries == null ? true : floor(var.processing.lambda.number_of_retries) == var.processing.lambda.number_of_retries && var.processing.lambda.number_of_retries >= 0,
    ])
    error_message = "processing.lambda has buffer_size_mb = ${jsonencode(try(var.processing.lambda.buffer_size_mb, null))}, buffer_interval_seconds = ${jsonencode(try(var.processing.lambda.buffer_interval_seconds, null))}, number_of_retries = ${jsonencode(try(var.processing.lambda.number_of_retries, null))}. Allowed: buffer_size_mb 0.2 to 3, buffer_interval_seconds a whole number from 0 to 900, number_of_retries a whole number >= 0."
  }

  validation {
    condition     = alltrue([for processor in var.processing.processors : contains(["RecordDeAggregation", "Decompression", "CloudWatchLogProcessing", "MetadataExtraction", "AppendDelimiterToRecord"], processor.type)])
    error_message = "processing.processors types ${jsonencode([for processor in var.processing.processors : processor.type])} are not all allowed. Allowed: RecordDeAggregation, Decompression, CloudWatchLogProcessing, MetadataExtraction, AppendDelimiterToRecord. Lambda is configured through processing.lambda."
  }

  validation {
    condition = alltrue(flatten([
      for processor in var.processing.processors : [
        for parameter, value in processor.parameters :
        contains(["SubRecordType", "Delimiter", "CompressionFormat", "DataMessageExtraction", "MetadataExtractionQuery", "JsonParsingEngine"], parameter) && length(value) >= 1 && length(value) <= 5120
      ]
    ]))
    error_message = "processing.processors parameters ${jsonencode([for processor in var.processing.processors : processor.parameters])} are not all allowed. Allowed names: SubRecordType, Delimiter, CompressionFormat, DataMessageExtraction, MetadataExtractionQuery, JsonParsingEngine; values 1 to 5120 characters."
  }
}

variable "network" {
  description = "VPC delivery to an OpenSearch domain or OpenSearch Serverless collection: subnet IDs and security group IDs for the network interfaces Firehose creates. null (default) delivers over the public endpoint. Only valid with opensearch or opensearchserverless; HTTP endpoints in a VPC are not supported. Changing it replaces the stream."
  type = object({
    subnet_ids         = list(string)
    security_group_ids = list(string)
  })
  default = null

  # X7
  validation {
    condition     = var.network == null ? true : (var.destination.opensearch != null || var.destination.opensearchserverless != null)
    error_message = "network is set with destination ${jsonencode([for type, config in var.destination : type if config != null])}. Allowed: network only with opensearch or opensearchserverless."
  }

  validation {
    condition     = var.network == null ? true : length(var.network.subnet_ids) > 0 && alltrue([for id in var.network.subnet_ids : can(regex("^subnet-([0-9a-f]{8}|[0-9a-f]{17})$", id))])
    error_message = "network.subnet_ids ${jsonencode(try(var.network.subnet_ids, null))} are invalid. Allowed: at least one subnet ID subnet-<8 or 17 hex>."
  }

  validation {
    condition     = var.network == null ? true : length(var.network.security_group_ids) > 0 && alltrue([for id in var.network.security_group_ids : can(regex("^sg-([0-9a-f]{8}|[0-9a-f]{17})$", id))])
    error_message = "network.security_group_ids ${jsonencode(try(var.network.security_group_ids, null))} are invalid. Allowed: at least one security group ID sg-<8 or 17 hex>."
  }
}

variable "logging" {
  description = "Error log group /aws/kinesisfirehose/<stream name>, always created and encrypted with kms_key_arn. retention_in_days is one of the CloudWatch Logs values; 0 means never expire."
  type = object({
    retention_in_days = optional(number, 7)
  })
  default  = {}
  nullable = false

  validation {
    condition     = contains([0, 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, 3653], var.logging.retention_in_days)
    error_message = "logging.retention_in_days is ${var.logging.retention_in_days}. Allowed: 0 (never expire), 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, 3653."
  }
}

variable "alarms" {
  description = "CloudWatch alarms, off by default. Set create = true to create them. disabled skips single alarm keys. thresholds overrides a default threshold by key. Keys and the conditions under which each alarm exists are in the README."
  type = object({
    create        = optional(bool, false)
    sns_topic_arn = optional(string, null)
    disabled      = optional(set(string), [])
    thresholds    = optional(map(number), {})
  })
  default  = {}
  nullable = false

  validation {
    condition = alltrue([
      for key in concat(tolist(var.alarms.disabled), keys(var.alarms.thresholds)) : contains([
        "delivery_data_freshness", "delivery_success", "destination_auth_failure", "destination_delivery_rejected",
        "throttled_records", "kms_key_access_denied", "kms_key_disabled", "kms_key_invalid_state", "kms_key_not_found",
        "kms_dry_run_key_access_denied", "source_millis_behind_latest", "processing_lambda_failures",
        "format_conversion_failed_records", "partition_count_exceeded", "backup_success",
      ], key)
    ])
    error_message = "alarms.disabled or alarms.thresholds use unknown keys ${jsonencode([
      for key in concat(tolist(var.alarms.disabled), keys(var.alarms.thresholds)) : key if !contains([
        "delivery_data_freshness", "delivery_success", "destination_auth_failure", "destination_delivery_rejected",
        "throttled_records", "kms_key_access_denied", "kms_key_disabled", "kms_key_invalid_state", "kms_key_not_found",
        "kms_dry_run_key_access_denied", "source_millis_behind_latest", "processing_lambda_failures",
        "format_conversion_failed_records", "partition_count_exceeded", "backup_success",
      ], key)
    ])}. Allowed: delivery_data_freshness, delivery_success, destination_auth_failure, destination_delivery_rejected, throttled_records, kms_key_access_denied, kms_key_disabled, kms_key_invalid_state, kms_key_not_found, kms_dry_run_key_access_denied, source_millis_behind_latest, processing_lambda_failures, format_conversion_failed_records, partition_count_exceeded, backup_success."
  }

  validation {
    condition     = var.alarms.sns_topic_arn == null ? true : can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}(\\.fifo)?$", var.alarms.sns_topic_arn))
    error_message = "alarms.sns_topic_arn is \"${coalesce(var.alarms.sns_topic_arn, "null")}\". Allowed: null or an SNS topic ARN arn:<partition>:sns:<region>:<account>:<topic>."
  }
}
