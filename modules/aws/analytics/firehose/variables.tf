variable "application" {
  description = "First part of every name <application>-<environment>-<name>. Letters, digits, _ and -. A change makes a new stream, and records that wait in the old one can be lost."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_-]+$", var.application))
    error_message = "application must be non-empty and have only letters, digits, _ and -. Got \"${var.application}\"."
  }
}

variable "environment" {
  description = "Environment label: sandbox, dev, test, qa, uat, staging, preprod or prod. No default depends on it."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["sandbox", "dev", "test", "qa", "uat", "staging", "preprod", "prod"], var.environment)
    error_message = "environment must be sandbox, dev, test, qa, uat, staging, preprod or prod. Got \"${var.environment}\"."
  }
}

variable "name" {
  description = "Last part of every name <application>-<environment>-<name>. Letters, digits, _ and -. A change makes a new stream."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_-]+$", var.name))
    error_message = "name must be non-empty and have only letters, digits, _ and -. Got \"${var.name}\"."
  }

  validation {
    condition     = length("${var.application}-${var.environment}-${var.name}") <= 64 || var.stream_name != null
    error_message = "<application>-<environment>-<name> must be at most 64 characters, or set stream_name. Got ${length("${var.application}-${var.environment}-${var.name}")}."
  }
}

variable "tags" {
  description = "Additional tags. For logs that AWS services deliver themselves add LogDeliveryEnabled = \"true\". At most 46. The governance tags Application, Environment, Name and ManagedBy always win."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(var.tags) <= 46
    error_message = "tags allows at most 46 entries (AWS takes 50 and the module adds 4). Got ${length(var.tags)}."
  }

  validation {
    condition     = length([for key, value in var.tags : key if startswith(lower(key), "aws:") || length(key) > 128 || try(length(value) > 256, true)]) == 0
    error_message = "tags keys must be 1 to 128 characters and must not start with aws:, and values at most 256 characters. Invalid keys: ${join(", ", [for key, value in var.tags : key if startswith(lower(key), "aws:") || length(key) > 128 || try(length(value) > 256, true)])}."
  }
}

variable "stream_name" {
  description = "Own full name of the stream, for services that accept only a fixed start: aws-waf-logs-... for WAF, amazon-apigateway-... for API Gateway. Null (default) is <application>-<environment>-<name>. A change makes a new stream."
  type        = string
  default     = null

  validation {
    condition     = var.stream_name == null ? true : can(regex("^[A-Za-z0-9_.-]{1,64}$", var.stream_name))
    error_message = "stream_name must have 1 to 64 letters, digits, _ . and -. Got \"${coalesce(var.stream_name, "null")}\"."
  }
}

variable "encryption" {
  description = "Encryption of records that wait in the stream, of the files it writes and of its log: customer_key uses kms_key_arn, aws_key uses the key of AWS and the default of each bucket. A stream that reads from Kinesis or Kafka stores no records itself."
  type        = string
  default     = "customer_key"
  nullable    = false

  validation {
    condition     = contains(["customer_key", "aws_key"], var.encryption)
    error_message = "encryption must be customer_key or aws_key. Got \"${var.encryption}\"."
  }
}

variable "kms_key_arn" {
  description = "ARN of your KMS key, in the same Region. Needed with encryption customer_key. Create it with security/kms."
  type        = string
  default     = null

  validation {
    condition     = var.kms_key_arn == null ? true : can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-[0-9a-f]{32}|[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12})$", var.kms_key_arn))
    error_message = "kms_key_arn must be the ARN of a KMS key, not an alias. Got \"${coalesce(var.kms_key_arn, "null")}\"."
  }

  validation {
    condition     = (var.encryption == "customer_key") == (var.kms_key_arn != null)
    error_message = "kms_key_arn is needed with encryption customer_key, and must be left out with aws_key."
  }
}

variable "stream_source" {
  description = "Where records come from. Empty (default): apps and AWS services send them. kinesis reads a Kinesis stream: stream_arn, and kms_key_arn when it has your key. msk reads a Kafka topic, only for s3 and iceberg: cluster_arn, topic, public = true for public brokers, and start_at, a time such as 1970-01-01T00:00:00Z for everything (now by default). A change makes a new stream."
  type = object({
    kinesis = optional(object({
      stream_arn  = string
      kms_key_arn = optional(string, null)
    }), null)
    msk = optional(object({
      cluster_arn = string
      topic       = string
      public      = optional(bool, false)
      start_at    = optional(string, null)
    }), null)
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.stream_source.kinesis == null || var.stream_source.msk == null
    error_message = "stream_source takes kinesis or msk, not both."
  }

  validation {
    condition     = var.stream_source.kinesis == null ? true : can(regex("^arn:aws[a-z-]*:kinesis:[a-z0-9-]+:[0-9]{12}:stream/[A-Za-z0-9_.-]{1,128}$", var.stream_source.kinesis.stream_arn)) && (var.stream_source.kinesis.kms_key_arn == null ? true : can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-[0-9a-f]{32}|[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12})$", var.stream_source.kinesis.kms_key_arn)))
    error_message = "stream_source.kinesis.stream_arn must be the ARN of a Kinesis stream, and kms_key_arn the ARN of a key. Got ${jsonencode(var.stream_source.kinesis)}."
  }

  validation {
    condition     = var.stream_source.msk == null ? true : can(regex("^arn:aws[a-z-]*:kafka:[a-z0-9-]+:[0-9]{12}:cluster/[^/]+/[^/]+$", var.stream_source.msk.cluster_arn)) && can(regex("^[A-Za-z0-9._-]{1,249}$", var.stream_source.msk.topic)) && (var.stream_source.msk.start_at == null ? true : can(formatdate("YYYY", var.stream_source.msk.start_at)))
    error_message = "stream_source.msk needs cluster_arn, the ARN of an MSK cluster, topic, a name of a topic, and start_at must be a time such as 2026-01-01T00:00:00Z. Got ${jsonencode(var.stream_source.msk)}."
  }

  validation {
    condition     = var.stream_source.msk == null || contains(["s3", "iceberg"], local.kind)
    error_message = "stream_source.msk works only with the destinations s3 and iceberg. Got ${local.kind}."
  }
}

variable "bucket" {
  description = "S3 bucket that every stream needs: the files for the destination s3, the files in between for redshift, and failed records for all others. arn, kms_key_arn (kms_key_arn of the module, or the default of the bucket with aws_key), error_path for failed records, and other_account = true for a bucket of another account."
  type = object({
    arn           = string
    kms_key_arn   = optional(string, null)
    error_path    = optional(string, "errors/!{firehose:error-output-type}/!{timestamp:yyyy/MM/dd}/")
    other_account = optional(bool, false)
  })
  nullable = false

  validation {
    condition     = can(regex("^arn:aws[a-z-]*:s3:::[a-z0-9.-]{3,63}$", var.bucket.arn)) && (var.bucket.kms_key_arn == null ? true : can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-[0-9a-f]{32}|[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12})$", var.bucket.kms_key_arn)))
    error_message = "bucket.arn must be the ARN of a bucket, and bucket.kms_key_arn the ARN of a key. Got ${jsonencode(var.bucket)}."
  }

  validation {
    condition     = strcontains(var.bucket.error_path, "!{firehose:error-output-type}") && !strcontains(var.bucket.error_path, "partitionKeyFrom") && length(var.bucket.error_path) <= 1024
    error_message = "bucket.error_path must have !{firehose:error-output-type} and no partitionKeyFrom..., at most 1024 characters. Got \"${var.bucket.error_path}\"."
  }
}

variable "destination" {
  description = "Where records go, exactly one. Empty (default) is s3 with its defaults. s3: files, also as Parquet or ORC and in folders by a field. iceberg: tables in S3 Tables or Glue. redshift, opensearch, opensearch_serverless, splunk and https. Logins are only the ARN of a secret. The README lists the fields of each. Another kind of destination makes a new stream."
  type = object({
    s3 = optional(object({
      path                    = optional(string, "")
      time_zone               = optional(string, "UTC")
      compression             = optional(string, "GZIP")
      file_extension          = optional(string, null)
      partition_by            = optional(map(string), {})
      partition_retry_seconds = optional(number, 300)
      lambda_partitions       = optional(bool, false)
      format = optional(object({
        type                = optional(string, "parquet")
        database            = string
        table               = string
        catalog_id          = optional(string, null)
        table_version       = optional(string, "LATEST")
        timestamp_formats   = optional(list(string), [])
        key_mappings        = optional(map(string), {})
        case_sensitive      = optional(bool, false)
        dots_to_underscores = optional(bool, false)
      }), null)
    }), null)
    iceberg = optional(object({
      table_bucket_arn = optional(string, null)
      data_bucket = optional(object({
        arn    = string
        prefix = optional(string, "")
      }), null)
      kms_key_arn    = optional(string, null)
      lake_formation = optional(bool, false)
      append_only    = optional(bool, true)
      tables = map(object({
        database    = string
        table       = string
        unique_keys = optional(list(string), [])
        error_path  = optional(string, null)
      }))
      route = optional(object({
        database  = string
        table     = string
        operation = optional(string, "\"insert\"")
      }), null)
    }), null)
    redshift = optional(object({
      jdbc_url     = string
      secret       = object({ arn = string, kms_key_arn = optional(string, null) })
      table        = string
      columns      = optional(list(string), [])
      copy_options = optional(string, "JSON 'auto'")
    }), null)
    opensearch = optional(object({
      domain_arn   = string
      index        = string
      rotate_index = optional(string, "day")
      document_ids = optional(string, "firehose")
      vpc          = optional(object({ subnet_ids = list(string), security_group_ids = list(string) }), null)
    }), null)
    opensearch_serverless = optional(object({
      endpoint       = string
      collection_arn = string
      index          = string
      vpc            = optional(object({ subnet_ids = list(string), security_group_ids = list(string) }), null)
    }), null)
    splunk = optional(object({
      url          = string
      secret       = object({ arn = string, kms_key_arn = optional(string, null) })
      type         = optional(string, "raw")
      wait_seconds = optional(number, 180)
    }), null)
    https = optional(object({
      url        = string
      name       = optional(string, null)
      secret     = optional(object({ arn = string, kms_key_arn = optional(string, null) }), null)
      gzip       = optional(bool, true)
      attributes = optional(map(string), {})
    }), null)
  })
  default  = {}
  nullable = false

  validation {
    condition     = length([for config in values(var.destination) : true if config != null]) <= 1
    error_message = "destination takes exactly one of s3, iceberg, redshift, opensearch, opensearch_serverless, splunk and https. Got ${join(", ", [for kind, config in var.destination : kind if config != null])}."
  }

  validation {
    condition     = var.destination.s3 == null ? true : contains(["GZIP", "ZIP", "Snappy", "HADOOP_SNAPPY", "UNCOMPRESSED"], var.destination.s3.compression) && can(regex("^[A-Za-z/_]{1,50}$", var.destination.s3.time_zone)) && (var.destination.s3.file_extension == null ? true : can(regex("^\\.[0-9a-z!_.*'()-]{1,127}$", var.destination.s3.file_extension)))
    error_message = "destination.s3: compression must be GZIP, ZIP, Snappy, HADOOP_SNAPPY or UNCOMPRESSED, time_zone a name such as Asia/Kolkata, and file_extension starts with a dot. Got ${jsonencode(var.destination.s3)}."
  }

  validation {
    condition     = var.destination.s3 == null ? true : !strcontains(var.destination.s3.path, "!{firehose:error-output-type}") && length(var.destination.s3.path) <= 1024 && !startswith(var.destination.s3.path, "/")
    error_message = "destination.s3.path must not start with / and not have !{firehose:error-output-type}, which belongs to bucket.error_path."
  }

  validation {
    condition     = var.destination.s3 == null ? true : length(var.destination.s3.partition_by) <= 50 && alltrue([for key, query in var.destination.s3.partition_by : can(regex("^[A-Za-z0-9_]+$", key)) && length(query) > 0 && strcontains(var.destination.s3.path, "!{partitionKeyFromQuery:${key}}")]) && (length(regexall("partitionKeyFromQuery:", var.destination.s3.path)) == 0 || length(var.destination.s3.partition_by) > 0)
    error_message = "destination.s3.partition_by takes at most 50 names, and path must use each one as !{partitionKeyFromQuery:<name>}, and no others. Got ${jsonencode(try(var.destination.s3.partition_by, {}))} and path \"${try(var.destination.s3.path, "")}\"."
  }

  validation {
    condition     = var.destination.s3 == null ? true : var.destination.s3.lambda_partitions == strcontains(var.destination.s3.path, "!{partitionKeyFromLambda:")
    error_message = "destination.s3.lambda_partitions = true and !{partitionKeyFromLambda:<name>} in path belong together: set both, or neither."
  }

  validation {
    condition     = var.destination.s3 == null ? true : var.destination.s3.partition_retry_seconds >= 0 && var.destination.s3.partition_retry_seconds <= 7200
    error_message = "destination.s3.partition_retry_seconds must be 0 to 7200."
  }

  validation {
    condition     = try(var.destination.s3.format, null) == null ? true : contains(["parquet", "orc"], var.destination.s3.format.type) && length(var.destination.s3.format.database) > 0 && length(var.destination.s3.format.table) > 0 && (length(var.destination.s3.format.timestamp_formats) == 0 || length(var.destination.s3.format.key_mappings) == 0)
    error_message = "destination.s3.format: type must be parquet or orc, with database and table of the Glue schema, and timestamp_formats or key_mappings, not both. Got ${jsonencode(try(var.destination.s3.format, null))}."
  }

  validation {
    condition     = try(var.destination.s3.format, null) == null ? true : can(regex("^(LATEST|[0-9]{1,10})$", var.destination.s3.format.table_version)) && (length(var.destination.s3.format.timestamp_formats) == 0 || (!var.destination.s3.format.case_sensitive && !var.destination.s3.format.dots_to_underscores))
    error_message = "destination.s3.format: table_version must be LATEST or a number, and case_sensitive and dots_to_underscores do not work with timestamp_formats. Got ${jsonencode(try(var.destination.s3.format, null))}."
  }

  validation {
    condition     = var.destination.iceberg == null ? true : alltrue([for table in values(var.destination.iceberg.tables) : table.error_path == null ? true : length(table.error_path) >= 1 && length(table.error_path) <= 1024 && !startswith(table.error_path, "/")])
    error_message = "destination.iceberg.tables error_path must have 1 to 1024 characters and not start with /."
  }

  validation {
    condition     = var.destination.iceberg == null ? true : length(var.destination.iceberg.tables) > 0 && alltrue([for table in values(var.destination.iceberg.tables) : can(regex("^[A-Za-z0-9._]{1,255}$", table.database)) && can(regex("^[A-Za-z0-9._]{1,255}$", table.table))])
    error_message = "destination.iceberg.tables needs at least one table, with letters, digits, _ and . in database and table. Firehose does not know names with -. Got ${jsonencode(try(var.destination.iceberg.tables, {}))}."
  }

  validation {
    condition     = var.destination.iceberg == null ? true : !var.destination.iceberg.append_only || (alltrue([for table in values(var.destination.iceberg.tables) : length(table.unique_keys) == 0]) && (var.destination.iceberg.route == null ? true : var.destination.iceberg.route.operation == "\"insert\""))
    error_message = "destination.iceberg.unique_keys and a route.operation other than insert change rows: set append_only = false."
  }

  validation {
    condition     = var.destination.iceberg == null ? true : (var.destination.iceberg.table_bucket_arn == null ? !var.destination.iceberg.lake_formation : can(regex("^arn:aws[a-z-]*:s3tables:[a-z0-9-]+:[0-9]{12}:bucket/[a-z0-9-]{3,63}$", var.destination.iceberg.table_bucket_arn)) && var.destination.iceberg.data_bucket == null)
    error_message = "destination.iceberg.table_bucket_arn must be the ARN of a table bucket. data_bucket is for tables in a normal bucket, and lake_formation for a table bucket."
  }

  validation {
    condition     = try(var.destination.iceberg.data_bucket, null) == null ? true : can(regex("^arn:aws[a-z-]*:s3:::[a-z0-9.-]{3,63}$", var.destination.iceberg.data_bucket.arn)) && !startswith(var.destination.iceberg.data_bucket.prefix, "/")
    error_message = "destination.iceberg.data_bucket.arn must be the ARN of a bucket, and prefix must not start with /."
  }

  validation {
    condition     = try(var.destination.iceberg.kms_key_arn, null) == null ? true : can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-[0-9a-f]{32}|[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12})$", var.destination.iceberg.kms_key_arn))
    error_message = "destination.iceberg.kms_key_arn must be the ARN of a key."
  }

  validation {
    condition     = var.destination.redshift == null ? true : can(regex("^jdbc:(redshift|postgresql)://[^/]+:[0-9]+/.+$", var.destination.redshift.jdbc_url)) && length(var.destination.redshift.table) > 0 && !strcontains(lower(var.destination.redshift.copy_options), "gzip")
    error_message = "destination.redshift.jdbc_url must be jdbc:redshift://<host>:<port>/<database>, table must not be empty, and copy_options is without GZIP, which the module adds."
  }

  validation {
    condition     = alltrue([for config in [var.destination.redshift, var.destination.splunk, var.destination.https] : try(config.secret, null) == null ? true : can(regex("^arn:aws[a-z-]*:secretsmanager:[a-z0-9-]+:[0-9]{12}:secret:.+$", config.secret.arn)) && (config.secret.kms_key_arn == null ? true : can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-[0-9a-f]{32}|[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12})$", config.secret.kms_key_arn)))])
    error_message = "secret.arn must be the ARN of a secret in Secrets Manager, and secret.kms_key_arn the ARN of its key."
  }

  validation {
    condition     = var.destination.opensearch == null ? true : can(regex("^arn:aws[a-z-]*:es:[a-z0-9-]+:[0-9]{12}:domain/[a-z0-9-]{3,28}$", var.destination.opensearch.domain_arn)) && can(regex("^[a-z0-9][^A-Z /*?\"<>|#,]{0,79}$", var.destination.opensearch.index)) && contains(["none", "hour", "day", "week", "month"], var.destination.opensearch.rotate_index) && contains(["firehose", "opensearch"], var.destination.opensearch.document_ids)
    error_message = "destination.opensearch: domain_arn must be the ARN of a domain, index lowercase with at most 80 characters, rotate_index none, hour, day, week or month, and document_ids firehose or opensearch. Got ${jsonencode(var.destination.opensearch)}."
  }

  validation {
    condition     = var.destination.opensearch_serverless == null ? true : can(regex("^arn:aws[a-z-]*:aoss:[a-z0-9-]+:[0-9]{12}:collection/[a-z0-9]{3,40}$", var.destination.opensearch_serverless.collection_arn)) && startswith(var.destination.opensearch_serverless.endpoint, "https://") && can(regex("^[a-z0-9][^A-Z /*?\"<>|#,]{0,79}$", var.destination.opensearch_serverless.index))
    error_message = "destination.opensearch_serverless: collection_arn must be the ARN of a collection, endpoint starts with https://, and index is lowercase. Got ${jsonencode(var.destination.opensearch_serverless)}."
  }

  validation {
    condition     = alltrue([for config in [var.destination.opensearch, var.destination.opensearch_serverless] : try(config.vpc, null) == null ? true : length(config.vpc.subnet_ids) > 0 && alltrue([for id in config.vpc.subnet_ids : can(regex("^subnet-[0-9a-f]{8,17}$", id))]) && length(config.vpc.security_group_ids) >= 1 && length(config.vpc.security_group_ids) <= 5 && alltrue([for id in config.vpc.security_group_ids : can(regex("^sg-[0-9a-f]{8,17}$", id))])])
    error_message = "vpc needs subnet_ids and 1 to 5 security_group_ids."
  }

  validation {
    condition     = var.destination.splunk == null ? true : startswith(var.destination.splunk.url, "https://") && contains(["raw", "event"], var.destination.splunk.type) && var.destination.splunk.wait_seconds >= 180 && var.destination.splunk.wait_seconds <= 600
    error_message = "destination.splunk: url starts with https://, type is raw or event, and wait_seconds is 180 to 600. Got ${jsonencode(var.destination.splunk)}."
  }

  validation {
    condition     = var.destination.https == null ? true : can(regex("^https://.{1,990}$", var.destination.https.url)) && length(var.destination.https.attributes) <= 50
    error_message = "destination.https.url must start with https://, and attributes takes at most 50 entries. Got \"${try(var.destination.https.url, "")}\"."
  }
}

variable "buffer" {
  description = "How long records are collected before delivery: after seconds or at megabytes, whichever comes first. More makes fewer and bigger files, less is faster. Null takes the default of the destination: 300 s and 64 MB for s3, iceberg and redshift, 60 s and 5 MB for the others."
  type = object({
    seconds   = optional(number, null)
    megabytes = optional(number, null)
  })
  default  = {}
  nullable = false

  validation {
    condition     = coalesce(var.buffer.seconds, local.buffer_defaults.seconds) >= 0 && coalesce(var.buffer.seconds, local.buffer_defaults.seconds) <= local.buffer_limits.seconds && floor(coalesce(var.buffer.seconds, local.buffer_defaults.seconds)) == coalesce(var.buffer.seconds, local.buffer_defaults.seconds) && coalesce(var.buffer.megabytes, local.buffer_defaults.megabytes) >= 1 && coalesce(var.buffer.megabytes, local.buffer_defaults.megabytes) <= local.buffer_limits.megabytes && floor(coalesce(var.buffer.megabytes, local.buffer_defaults.megabytes)) == coalesce(var.buffer.megabytes, local.buffer_defaults.megabytes)
    error_message = "buffer for ${local.kind} takes 0 to ${local.buffer_limits.seconds} seconds and 1 to ${local.buffer_limits.megabytes} megabytes. Got ${coalesce(var.buffer.seconds, local.buffer_defaults.seconds)} and ${coalesce(var.buffer.megabytes, local.buffer_defaults.megabytes)}."
  }

  validation {
    condition     = (!local.partitions && !local.converts) || coalesce(var.buffer.megabytes, local.buffer_defaults.megabytes) >= 64
    error_message = "buffer.megabytes must be 64 or more with partition_by, lambda_partitions or format. Got ${coalesce(var.buffer.megabytes, local.buffer_defaults.megabytes)}."
  }

  validation {
    condition     = !local.partitions || coalesce(var.buffer.seconds, local.buffer_defaults.seconds) >= 60
    error_message = "buffer.seconds must be 60 or more with partition_by or lambda_partitions. Got ${coalesce(var.buffer.seconds, local.buffer_defaults.seconds)}."
  }
}

variable "retry_seconds" {
  description = "How long AWS tries again when the destination refuses records, 0 to 7200, before they go to error_path. Null takes 300, and 3600 for redshift. Not for s3, which AWS tries for 24 hours."
  type        = number
  default     = null

  validation {
    condition     = var.retry_seconds == null ? true : var.retry_seconds >= 0 && var.retry_seconds <= 7200 && floor(var.retry_seconds) == var.retry_seconds && local.kind != "s3"
    error_message = "retry_seconds must be 0 to 7200, and is not for the destination s3."
  }
}

variable "processing" {
  description = "Changes on the way, in this order. unzip_logs = true opens records of a CloudWatch Logs subscription, and only_message keeps only the text of each log line. split_json splits several JSON objects in one record, with partition_by. lambda is your function: arn with a version or alias, megabytes (1, and 0.25 for splunk), seconds (60) and retries (3). add_newline puts each record on its own line, which Athena needs for JSON."
  type = object({
    unzip_logs   = optional(bool, false)
    only_message = optional(bool, false)
    split_json   = optional(bool, false)
    add_newline  = optional(bool, false)
    lambda = optional(object({
      arn       = string
      megabytes = optional(number, null)
      seconds   = optional(number, 60)
      retries   = optional(number, 3)
    }), null)
  })
  default  = {}
  nullable = false

  validation {
    condition     = !var.processing.only_message || var.processing.unzip_logs
    error_message = "processing.only_message needs unzip_logs = true."
  }

  validation {
    condition     = var.processing.lambda != null || (!try(var.destination.s3.lambda_partitions, false) && (length(try(var.destination.iceberg.tables, {})) <= 1 || try(var.destination.iceberg.route, null) != null))
    error_message = "processing.lambda is needed for lambda_partitions of destination.s3, and for several tables of destination.iceberg without route, because the function then names the folder or table of each record."
  }

  validation {
    condition     = !var.processing.split_json || local.partitions
    error_message = "processing.split_json needs partition_by or lambda_partitions of destination.s3."
  }

  validation {
    condition     = !var.processing.add_newline || (local.kind == "s3" && !local.converts)
    error_message = "processing.add_newline is only for the destination s3 without format."
  }

  validation {
    condition     = var.processing.lambda == null ? true : can(regex("^arn:aws[a-z-]*:lambda:[a-z0-9-]+:[0-9]{12}:function:[A-Za-z0-9_-]{1,64}:[A-Za-z0-9$_-]{1,128}$", var.processing.lambda.arn)) && (var.processing.lambda.megabytes == null ? true : var.processing.lambda.megabytes >= 0.2 && var.processing.lambda.megabytes <= 3) && var.processing.lambda.seconds >= 0 && var.processing.lambda.seconds <= 900 && var.processing.lambda.retries >= 0 && var.processing.lambda.retries <= 300
    error_message = "processing.lambda: arn must end in a version or alias, such as :live, megabytes is 0.2 to 3, seconds 0 to 900, and retries 0 to 300. Got ${jsonencode(var.processing.lambda)}."
  }
}

variable "keep_original" {
  description = "Also keep every record as it came in, at path (original/) of bucket. Null (default) is off; failed records are always kept. another_bucket = { arn, kms_key_arn } takes another bucket, only for s3 and redshift. Not for iceberg, which AWS does not support."
  type = object({
    path = optional(string, "original/")
    another_bucket = optional(object({
      arn         = string
      kms_key_arn = optional(string, null)
    }), null)
  })
  default = null

  validation {
    condition     = var.keep_original == null || local.kind != "iceberg"
    error_message = "keep_original does not work with iceberg: AWS keeps only failed records there."
  }

  validation {
    condition     = try(var.keep_original.another_bucket, null) == null ? true : contains(["s3", "redshift"], local.kind) && can(regex("^arn:aws[a-z-]*:s3:::[a-z0-9.-]{3,63}$", var.keep_original.another_bucket.arn)) && (var.keep_original.another_bucket.kms_key_arn == null ? true : can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-[0-9a-f]{32}|[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12})$", var.keep_original.another_bucket.kms_key_arn)))
    error_message = "keep_original.another_bucket is only for s3 and redshift, and needs the ARN of a bucket and of a key."
  }

  validation {
    condition     = var.keep_original == null ? true : !startswith(var.keep_original.path, "/") && !strcontains(var.keep_original.path, "!{")
    error_message = "keep_original.path must be a plain folder such as original/, without / at the start and without !{...}."
  }
}

variable "error_logs" {
  description = "Log of failed deliveries, off by default: set create = true. It keeps retention_in_days (3) and uses the encryption of the module."
  type = object({
    create            = optional(bool, false)
    retention_in_days = optional(number, 3)
  })
  default  = {}
  nullable = false

  validation {
    condition     = contains([0, 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, 3653], var.error_logs.retention_in_days)
    error_message = "error_logs.retention_in_days must be a number of days that CloudWatch Logs accepts, such as 3, 7, 30 or 365, or 0 for ever. Got ${var.error_logs.retention_in_days}."
  }
}

variable "delivery_role" {
  description = "Role with which Firehose reads and writes. The module creates one with only the rights that the inputs need. role = { arn } uses your own. managed_policy_arns and permissions_boundary_arn are for the created role."
  type = object({
    role                     = optional(object({ arn = string }), null)
    managed_policy_arns      = optional(list(string), [])
    permissions_boundary_arn = optional(string, null)
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.delivery_role.role == null || can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/.+$", var.delivery_role.role.arn)) && length(var.delivery_role.managed_policy_arns) == 0 && var.delivery_role.permissions_boundary_arn == null
    error_message = "delivery_role.role.arn must be the ARN of an IAM role, without managed_policy_arns and permissions_boundary_arn, which are for the role of the module."
  }

  validation {
    condition     = alltrue([for arn in concat(var.delivery_role.managed_policy_arns, compact([var.delivery_role.permissions_boundary_arn])) : can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", arn))])
    error_message = "delivery_role.managed_policy_arns and permissions_boundary_arn must be ARNs of IAM policies."
  }
}

variable "alarms" {
  description = "CloudWatch alarms, off by default: set create = true. Keys: delivery_late (900 seconds, or 600 more than the buffer), delivery_failed, throttled, key_problem, source_late, lambda_failed, conversion_failed, too_many_partitions, opensearch_refused. Only those that fit your source and destination exist."
  type = object({
    create        = optional(bool, false)
    sns_topic_arn = optional(string, null)
    disabled      = optional(set(string), [])
    thresholds    = optional(map(number), {})
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.alarms.sns_topic_arn == null ? true : can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}(\\.fifo)?$", var.alarms.sns_topic_arn))
    error_message = "alarms.sns_topic_arn must be null or the ARN of an SNS topic. Got \"${coalesce(var.alarms.sns_topic_arn, "null")}\"."
  }

  validation {
    condition     = length(setsubtract(setunion(var.alarms.disabled, keys(var.alarms.thresholds)), local.alarm_keys)) == 0
    error_message = "alarms.disabled and alarms.thresholds have unknown keys: ${join(", ", setsubtract(setunion(var.alarms.disabled, keys(var.alarms.thresholds)), local.alarm_keys))}. Allowed: ${join(", ", local.alarm_keys)}."
  }

  validation {
    condition     = length([for key, value in var.alarms.thresholds : key if try(value <= 0, true)]) == 0
    error_message = "alarms.thresholds must be above 0. Invalid keys: ${join(", ", [for key, value in var.alarms.thresholds : key if try(value <= 0, true)])}."
  }
}
