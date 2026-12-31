variable "application" {
  description = "First part of every name <application>-<environment>-<name>. Lowercase letters, digits and -. A change makes a new pipeline."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]*$", var.application))
    error_message = "application must be non-empty and start with a lowercase letter and have only lowercase letters, digits and -. Got \"${var.application}\"."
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
  description = "Last part of every name <application>-<environment>-<name>. Lowercase letters, digits and -. A change makes a new pipeline."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9-]+$", var.name))
    error_message = "name must be non-empty and have only lowercase letters, digits and -. Got \"${var.name}\"."
  }

  validation {
    condition     = var.pipeline_name != null || length("${var.application}-${var.environment}-${var.name}") <= 28
    error_message = "<application>-<environment>-<name> must be at most 28 characters. Got ${length("${var.application}-${var.environment}-${var.name}")}. Use a shorter name, or set pipeline_name."
  }
}

variable "tags" {
  description = "Additional tags. At most 46. The governance tags Application, Environment, Name and ManagedBy always win."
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

variable "pipeline_name" {
  description = "Own name of the pipeline, 3 to 28 lowercase letters, digits and -. Null (default) is <application>-<environment>-<name>. It is part of the address. A change makes a new pipeline."
  type        = string
  default     = null

  validation {
    condition     = var.pipeline_name == null ? true : can(regex("^[a-z][a-z0-9-]{2,27}$", var.pipeline_name))
    error_message = "pipeline_name must have 3 to 28 lowercase letters, digits and -, and start with a letter. Got \"${coalesce(var.pipeline_name, "null")}\"."
  }
}

variable "encryption" {
  description = "Encryption of the persistent buffer and the logs: customer_key (default) uses kms_key_arn, aws_key uses a key of AWS."
  type        = string
  default     = "customer_key"
  nullable    = false

  validation {
    condition     = contains(["customer_key", "aws_key"], var.encryption)
    error_message = "encryption must be customer_key or aws_key. Got \"${var.encryption}\"."
  }
}

variable "kms_key_arn" {
  description = "ARN of your KMS key for the persistent buffer and the logs, in the same account and Region. Needed with encryption customer_key. Create it with security/kms."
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

variable "source_data" {
  description = "Where records come from, exactly one. http (path) and otel (signal logs, metrics or traces, path) receive what your apps send. s3 reads new files that a queue names. kinesis reads a stream. dynamodb reads the changes of a table, and with export_bucket first the whole table. msk reads a topic of Kafka. The README lists the fields. For other sources use definition."
  type = object({
    http = optional(object({
      path = optional(string, "/ingest")
    }), null)
    otel = optional(object({
      signal = string
      path   = optional(string, null)
    }), null)
    s3 = optional(object({
      queue        = object({ arn = string, url = string })
      bucket_arns  = list(string)
      format       = optional(string, "json")
      compression  = optional(string, "automatic")
      kms_key_arns = optional(list(string), [])
    }), null)
    kinesis = optional(object({
      stream_arn  = string
      format      = optional(string, "json")
      from_start  = optional(bool, false)
      fan_out     = optional(bool, false)
      kms_key_arn = optional(string, null)
    }), null)
    dynamodb = optional(object({
      table_arn     = string
      kms_key_arn   = optional(string, null)
      export_bucket = optional(object({ arn = string, path = optional(string, "export/"), kms_key_arn = optional(string, null) }), null)
    }), null)
    msk = optional(object({
      cluster_arn = string
      topic       = string
      group       = optional(string, null)
      format      = optional(string, "json")
    }), null)
  })
  default = null

  validation {
    condition     = (var.source_data == null) != (var.definition == null)
    error_message = "Set either source_data with sink, or definition."
  }

  validation {
    condition     = var.source_data == null ? true : length([for kind, config in var.source_data : kind if config != null]) == 1
    error_message = "source_data takes exactly one of http, otel, s3, kinesis, dynamodb and msk. Got ${jsonencode(try([for kind, config in var.source_data : kind if config != null], []))}."
  }

  validation {
    condition     = alltrue([for path in [try(var.source_data.http.path, null), try(var.source_data.otel.path, null)] : path == null ? true : can(regex("^/[A-Za-z0-9_./-]*$", path))])
    error_message = "source_data path must start with / and have only letters, digits, -, _, . and /."
  }

  validation {
    condition     = try(var.source_data.otel, null) == null ? true : contains(["logs", "metrics", "traces"], var.source_data.otel.signal)
    error_message = "source_data.otel.signal must be logs, metrics or traces."
  }

  validation {
    condition     = try(var.source_data.s3, null) == null ? true : can(regex("^arn:aws[a-z-]*:sqs:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,80}(\\.fifo)?$", var.source_data.s3.queue.arn)) && startswith(var.source_data.s3.queue.url, "https://") && length(var.source_data.s3.bucket_arns) > 0 && alltrue([for arn in var.source_data.s3.bucket_arns : can(regex("^arn:aws[a-z-]*:s3:::[a-z0-9.-]{3,63}$", arn))]) && alltrue([for arn in var.source_data.s3.kms_key_arns : can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-[0-9a-f]{32}|[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12})$", arn))])
    error_message = "source_data.s3 needs queue with the arn and the url of an SQS queue, bucket_arns with ARNs of buckets, and kms_key_arns with ARNs of keys."
  }

  validation {
    condition     = try(var.source_data.s3, null) == null ? true : contains(["json", "lines", "csv"], var.source_data.s3.format) && contains(["none", "gzip", "snappy", "automatic"], var.source_data.s3.compression)
    error_message = "source_data.s3.format must be json, lines or csv, and compression none, gzip, snappy or automatic."
  }

  validation {
    condition     = try(var.source_data.kinesis, null) == null ? true : can(regex("^arn:aws[a-z-]*:kinesis:[a-z0-9-]+:[0-9]{12}:stream/[A-Za-z0-9_.-]{1,128}$", var.source_data.kinesis.stream_arn)) && contains(["json", "lines"], var.source_data.kinesis.format) && (var.source_data.kinesis.kms_key_arn == null ? true : can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-[0-9a-f]{32}|[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12})$", var.source_data.kinesis.kms_key_arn)))
    error_message = "source_data.kinesis needs the ARN of a stream, format json or lines, and kms_key_arn the ARN of a key."
  }

  validation {
    condition     = try(var.source_data.dynamodb, null) == null ? true : can(regex("^arn:aws[a-z-]*:dynamodb:[a-z0-9-]+:[0-9]{12}:table/[A-Za-z0-9_.-]{3,255}$", var.source_data.dynamodb.table_arn)) && (var.source_data.dynamodb.export_bucket == null ? true : can(regex("^arn:aws[a-z-]*:s3:::[a-z0-9.-]{3,63}$", var.source_data.dynamodb.export_bucket.arn)) && can(regex("^[^/].*/$", var.source_data.dynamodb.export_bucket.path)))
    error_message = "source_data.dynamodb needs the ARN of a table, and export_bucket the arn of a bucket and a path such as export/."
  }

  validation {
    condition     = try(var.source_data.dynamodb, null) == null ? true : alltrue([for arn in [var.source_data.dynamodb.kms_key_arn, try(var.source_data.dynamodb.export_bucket.kms_key_arn, null)] : arn == null ? true : can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-[0-9a-f]{32}|[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12})$", arn))])
    error_message = "source_data.dynamodb: each kms_key_arn must be the ARN of a KMS key."
  }

  validation {
    condition     = try(var.source_data.msk, null) == null ? true : can(regex("^arn:aws[a-z-]*:kafka:[a-z0-9-]+:[0-9]{12}:cluster/[^/]+/[^/]+$", var.source_data.msk.cluster_arn)) && can(regex("^[A-Za-z0-9._-]{1,249}$", var.source_data.msk.topic)) && contains(["json", "plaintext"], var.source_data.msk.format)
    error_message = "source_data.msk needs the ARN of a cluster, a topic, and format json or plaintext."
  }
}

variable "processors" {
  description = "Steps that change the records, as a JSON list from jsonencode([...]), such as [{ grok = { match = { message = [\"%%{COMMONAPACHELOG}\"] } } }]. The names are those of Data Prepper. Empty (default) changes nothing. Not with definition."
  type        = string
  default     = "[]"
  nullable    = false

  validation {
    condition     = can([for step in jsondecode(var.processors) : keys(step)]) && startswith(trimspace(var.processors), "[")
    error_message = "processors must be a JSON list of objects from jsonencode([...])."
  }

  validation {
    condition     = var.definition == null || trimspace(var.processors) == "[]"
    error_message = "With definition write the processors there."
  }
}

variable "sink" {
  description = "Where records go: collection (OpenSearch Serverless: arn, endpoint and name from analytics/opensearch/serverless, index, public = true for a public collection) or domain (arn and endpoint, index), and s3 (bucket_arn, path, format ndjson or json, compression, seconds, kms_key_arn), alone or as a second copy. index may use fields and dates, such as logs-%%{yyyy.MM.dd}. document_id takes the ID from a field."
  type = object({
    collection = optional(object({
      arn         = string
      endpoint    = string
      name        = string
      index       = string
      document_id = optional(string, null)
      public      = optional(bool, false)
    }), null)
    domain = optional(object({
      arn         = string
      endpoint    = string
      index       = string
      document_id = optional(string, null)
    }), null)
    s3 = optional(object({
      bucket_arn  = string
      path        = optional(string, "")
      format      = optional(string, "ndjson")
      compression = optional(string, "gzip")
      seconds     = optional(number, 300)
      kms_key_arn = optional(string, null)
    }), null)
  })
  default = null

  validation {
    condition     = (var.sink == null) == (var.source_data == null)
    error_message = "sink and source_data belong together. With definition leave both out."
  }

  validation {
    condition     = var.sink == null ? true : (var.sink.collection != null || var.sink.domain != null || var.sink.s3 != null) && (var.sink.collection == null || var.sink.domain == null)
    error_message = "sink needs collection, domain or s3. AWS allows only one OpenSearch for a pipeline, so not collection and domain together."
  }

  validation {
    condition     = try(var.sink.collection, null) == null ? true : can(regex("^arn:aws[a-z-]*:aoss:[a-z0-9-]+:[0-9]{12}:collection/[a-z0-9]{3,40}$", var.sink.collection.arn)) && startswith(var.sink.collection.endpoint, "https://") && can(regex("^[a-z][a-z0-9_-]{2,63}$", var.sink.collection.name))
    error_message = "sink.collection needs the arn, the endpoint (https://...) and the name of a collection."
  }

  validation {
    condition     = try(var.sink.domain, null) == null ? true : can(regex("^arn:aws[a-z-]*:es:[a-z0-9-]+:[0-9]{12}:domain/[a-z][a-z0-9-]{2,27}$", var.sink.domain.arn)) && can(regex("^(https://)?[a-z0-9][a-z0-9.-]*[.][a-z0-9.-]+$", var.sink.domain.endpoint))
    error_message = "sink.domain needs the arn of a domain and its endpoint, with or without https:// before it. AWS does not take a custom address."
  }

  validation {
    condition     = alltrue([for index in [try(var.sink.collection.index, null), try(var.sink.domain.index, null)] : index == null ? true : length(index) > 0 && !startswith(index, "_") && !startswith(index, "-")])
    error_message = "sink index must not be empty and not start with _ or -."
  }

  validation {
    condition     = try(var.sink.s3, null) == null ? true : can(regex("^arn:aws[a-z-]*:s3:::[a-z0-9.-]{3,63}$", var.sink.s3.bucket_arn)) && contains(["ndjson", "json"], var.sink.s3.format) && contains(["none", "gzip", "snappy"], var.sink.s3.compression) && var.sink.s3.seconds >= 60 && var.sink.s3.seconds <= 3600 && !startswith(var.sink.s3.path, "/") && (var.sink.s3.kms_key_arn == null ? true : can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-[0-9a-f]{32}|[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12})$", var.sink.s3.kms_key_arn)))
    error_message = "sink.s3 needs the ARN of a bucket, path without / at the start, format ndjson or json, compression none, gzip or snappy, seconds from 60 to 3600, and kms_key_arn the ARN of a key."
  }
}

variable "failed_records" {
  description = "Bucket for records that OpenSearch refuses, such as wrong fields: arn, path (failed/) and kms_key_arn of the bucket. Needed with sink.collection and sink.domain, or these records are lost. Not with definition: write dlq there."
  type = object({
    bucket_arn  = string
    path        = optional(string, "failed/")
    kms_key_arn = optional(string, null)
  })
  default = null

  validation {
    condition     = (var.failed_records != null) == (try(var.sink.collection, null) != null || try(var.sink.domain, null) != null)
    error_message = "failed_records is needed with sink.collection and sink.domain, and only with them."
  }

  validation {
    condition     = var.failed_records == null ? true : can(regex("^arn:aws[a-z-]*:s3:::[a-z0-9.-]{3,63}$", var.failed_records.bucket_arn)) && !startswith(var.failed_records.path, "/") && (var.failed_records.kms_key_arn == null ? true : can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-[0-9a-f]{32}|[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12})$", var.failed_records.kms_key_arn)))
    error_message = "failed_records needs the ARN of a bucket, path without / at the start, and kms_key_arn the ARN of a key."
  }
}

variable "definition" {
  description = "Own pipeline in YAML of Data Prepper, in place of source_data, processors, sink and failed_records, for more sources, several steps or routes. Give its rights in access. Do not write a password in it: use an entry aws_secrets."
  type        = string
  default     = null

  validation {
    condition     = var.definition == null ? true : can(yamldecode(var.definition)) && length(var.definition) <= 24000
    error_message = "definition must be valid YAML with at most 24,000 characters."
  }
}

variable "access" {
  description = "More rights for the role of the module, by a label (letters and digits): actions, resources and conditions. Needed for what definition or a processor uses."
  type = map(object({
    actions   = list(string)
    resources = list(string)
    conditions = optional(list(object({
      test     = string
      variable = string
      values   = list(string)
    })), [])
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for label, statement in var.access : can(regex("^[A-Za-z][A-Za-z0-9]*$", label)) && length(statement.actions) > 0 && length(statement.resources) > 0])
    error_message = "access needs labels of letters and digits, and at least one action and resource each."
  }

  validation {
    condition     = length(var.access) == 0 || var.pipeline_role.role == null
    error_message = "access is for the role of the module. Give your own role its rights yourself."
  }
}

variable "units" {
  description = "Compute units (OCU): min (1) always runs and is **paid by the hour, also without a record**; max (4) is the limit under load. Two or more min work in two zones, which AWS recommends for http and otel. persistent_buffer needs min 2."
  type = object({
    min = optional(number, 1)
    max = optional(number, 4)
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.units.min >= 1 && var.units.min <= var.units.max && var.units.max <= (var.persistent_buffer ? 384 : 96) && floor(var.units.min) == var.units.min && floor(var.units.max) == var.units.max
    error_message = "units must be whole numbers with 1 <= min <= max, and max at most 96, or 384 with persistent_buffer. Got ${jsonencode(var.units)}."
  }

  validation {
    condition     = var.units.min >= 2 || !(var.persistent_buffer || length(var.extra_vpcs) > 0 || length(var.allowed_account_ids) > 0)
    error_message = "units.min must be 2 or more with persistent_buffer, extra_vpcs and allowed_account_ids."
  }
}

variable "persistent_buffer" {
  description = "Keep records of http and otel on disk in several zones until they are written, so that they survive a failure. It uses half of the units. false (default) keeps them in memory. Pull sources need none: they read again."
  type        = bool
  default     = false
  nullable    = false

  validation {
    condition     = !var.persistent_buffer || var.definition != null || try(var.source_data.http, null) != null || try(var.source_data.otel, null) != null
    error_message = "persistent_buffer works only with the sources http and otel."
  }
}

variable "network" {
  description = "Where http, otel and definition receive records: subnet_ids (1 to 3, better 2) and security_group_ids that allow port 443 from the senders. public = true (default false) gives an address on the internet instead; requests still need a signature. Not needed for sources that the pipeline reads. A change makes a new pipeline."
  type = object({
    subnet_ids         = optional(list(string), [])
    security_group_ids = optional(list(string), [])
    public             = optional(bool, false)
  })
  default  = {}
  nullable = false

  validation {
    condition     = !local.receives || var.network.public || length(var.network.subnet_ids) > 0
    error_message = "http, otel and definition need network.subnet_ids with security_group_ids, or network.public = true for an address on the internet."
  }

  validation {
    condition     = !var.network.public || length(var.network.subnet_ids) + length(var.network.security_group_ids) == 0
    error_message = "network.public = true goes without subnet_ids and security_group_ids."
  }

  validation {
    condition     = (length(var.network.subnet_ids) > 0) == (length(var.network.security_group_ids) > 0) && length(var.network.subnet_ids) <= 3 && length(var.network.security_group_ids) <= 12
    error_message = "network.subnet_ids (at most 3) and security_group_ids (at most 12) belong together."
  }

  validation {
    condition     = alltrue([for id in var.network.subnet_ids : can(regex("^subnet-[0-9a-f]{8,17}$", id))]) && alltrue([for id in var.network.security_group_ids : can(regex("^sg-[0-9a-f]{8,17}$", id))])
    error_message = "network needs subnet IDs, subnet-..., and security group IDs, sg-... Got ${jsonencode(var.network)}."
  }
}

variable "extra_vpcs" {
  description = "More VPCs of this account whose apps send to the pipeline, by a label: subnet_ids and security_group_ids that allow port 443. Only with network.subnet_ids and units.min of 2."
  type = map(object({
    subnet_ids         = list(string)
    security_group_ids = list(string)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length(var.extra_vpcs) == 0 || (local.receives && !var.network.public)
    error_message = "extra_vpcs needs http, otel or definition with network.subnet_ids."
  }

  validation {
    condition     = alltrue([for vpc in values(var.extra_vpcs) : length(vpc.subnet_ids) > 0 && length(vpc.security_group_ids) > 0 && alltrue([for id in vpc.subnet_ids : can(regex("^subnet-[0-9a-f]{8,17}$", id))]) && alltrue([for id in vpc.security_group_ids : can(regex("^sg-[0-9a-f]{8,17}$", id))])])
    error_message = "extra_vpcs need subnet_ids, subnet-..., and security_group_ids, sg-..."
  }
}

variable "allowed_account_ids" {
  description = "Other accounts that may connect a VPC of theirs to the pipeline, with opensearch_endpoints of network/vpc-endpoint there. Their roles also need producer_policy_json. Only with network.subnet_ids and units.min of 2."
  type        = set(string)
  default     = []
  nullable    = false

  validation {
    condition     = alltrue([for id in var.allowed_account_ids : can(regex("^[0-9]{12}$", id))])
    error_message = "allowed_account_ids must be account IDs with 12 digits. Got ${join(", ", var.allowed_account_ids)}."
  }

  validation {
    condition     = length(var.allowed_account_ids) == 0 || (local.receives && !var.network.public)
    error_message = "allowed_account_ids needs http, otel or definition with network.subnet_ids."
  }
}

variable "pipeline_role" {
  description = "Role with which the pipeline reads and writes. The module creates one with only the rights that the inputs need. role = { arn } uses your own. managed_policy_arns and permissions_boundary_arn are for the created role."
  type = object({
    role                     = optional(object({ arn = string }), null)
    managed_policy_arns      = optional(list(string), [])
    permissions_boundary_arn = optional(string, null)
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.pipeline_role.role == null || can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/.+$", var.pipeline_role.role.arn)) && length(var.pipeline_role.managed_policy_arns) == 0 && var.pipeline_role.permissions_boundary_arn == null
    error_message = "pipeline_role.role.arn must be the ARN of an IAM role, without managed_policy_arns and permissions_boundary_arn, which are for the role of the module."
  }

  validation {
    condition     = alltrue([for arn in concat(var.pipeline_role.managed_policy_arns, compact([var.pipeline_role.permissions_boundary_arn])) : can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", arn))])
    error_message = "pipeline_role.managed_policy_arns and permissions_boundary_arn must be ARNs of IAM policies."
  }
}

variable "logs" {
  description = "Log with errors and warnings of the pipeline, off by default: set create = true. It keeps retention_in_days (3) and uses the encryption of the module."
  type = object({
    create            = optional(bool, false)
    retention_in_days = optional(number, 3)
  })
  default  = {}
  nullable = false

  validation {
    condition     = contains([0, 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, 3653], var.logs.retention_in_days)
    error_message = "logs.retention_in_days must be a number of days that CloudWatch Logs accepts, such as 3, 7, 30 or 365, or 0 for ever. Got ${var.logs.retention_in_days}."
  }
}

variable "alarms" {
  description = "CloudWatch alarms, off by default: set create = true. Keys: max_units (units at the max for 45 minutes), failed_records and refused_documents (1, with an OpenSearch sink), buffer_full (80 percent for 45 minutes), failed_files (1, with s3) and refused_senders (1, with http and otel). With definition only max_units."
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
