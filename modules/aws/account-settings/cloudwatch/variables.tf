variable "application" {
  description = "First part of every name, <application>-<environment>-<name>."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-zA-Z0-9_.-]+$", var.application))
    error_message = "application takes only letters, digits and _ . -. Got \"${var.application}\"."
  }
}

variable "environment" {
  description = "Environment label: sandbox, dev, test, qa, uat, staging, preprod or prod. Changes no default."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["sandbox", "dev", "test", "qa", "uat", "staging", "preprod", "prod"], var.environment)
    error_message = "environment must be sandbox, dev, test, qa, uat, staging, preprod or prod. Got \"${var.environment}\"."
  }
}

variable "name" {
  description = "Last part of the name."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-zA-Z0-9_.-]+$", var.name))
    error_message = "name takes only letters, digits and _ . -. Got \"${var.name}\"."
  }

  validation {
    condition     = length("${var.application}-${var.environment}-${var.name}") <= 155
    error_message = "<application>-<environment>-<name> must be at most 155 characters, because a log policy name adds up to 101 more and AWS allows 256. Got ${length("${var.application}-${var.environment}-${var.name}")}."
  }
}

variable "tags" {
  description = "Extra tags, at most 46. Application, Environment, Name and ManagedBy always win."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(var.tags) <= 46
    error_message = "tags takes at most 46 entries: AWS allows 50 and this module adds 4. Got ${length(var.tags)}."
  }

  validation {
    condition     = alltrue([for key, value in var.tags : try(can(regex("^[a-zA-Z0-9+=._:/@ -]{1,128}$", key)) && !startswith(lower(key), "aws:") && can(regex("^[\\p{L}\\p{Z}\\p{N}_.:/=+@-]{0,256}$", value)), false)])
    error_message = "tags keys take 1 to 128 and values 0 to 256 letters, digits, spaces and _ . : / = + @ -, and keys must not start with aws:. Invalid keys: ${join(", ", [for key, value in var.tags : key if !try(can(regex("^[a-zA-Z0-9+=._:/@ -]{1,128}$", key)) && !startswith(lower(key), "aws:") && can(regex("^[\\p{L}\\p{Z}\\p{N}_.:/=+@-]{0,256}$", value)), false)])}."
  }
}

variable "encryption" {
  description = "Encryption of the S3 table bucket of s3_tables: customer_key uses kms_key_arn, aws_key uses a key of Amazon S3. Nothing else in this module takes a key."
  type        = string
  default     = "customer_key"
  nullable    = false

  validation {
    condition     = contains(["customer_key", "aws_key"], var.encryption)
    error_message = "encryption must be customer_key or aws_key. Got \"${var.encryption}\"."
  }
}

variable "kms_key_arn" {
  description = "ARN of your key for the S3 table bucket. Needed only when s3_tables.create is true and encryption is customer_key. Create it with security/kms."
  type        = string
  default     = null

  validation {
    condition     = var.kms_key_arn == null || can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/([0-9a-f-]{36}|mrk-[0-9a-f]{32})$", var.kms_key_arn))
    error_message = "kms_key_arn must be a KMS key ARN. Key IDs and aliases are not accepted. Got \"${coalesce(var.kms_key_arn, "null")}\"."
  }

  validation {
    condition     = (var.s3_tables.create && var.encryption == "customer_key") == (var.kms_key_arn != null)
    error_message = "kms_key_arn is needed exactly when s3_tables.create is true and encryption is customer_key. Got s3_tables.create ${var.s3_tables.create}, encryption \"${var.encryption}\" and kms_key_arn \"${coalesce(var.kms_key_arn, "null")}\"."
  }
}

variable "log_policies" {
  description = "CloudWatch Logs policies for all log groups of the account in this Region, by label: the type, the policy document as JSON, and optionally which log groups it covers. See the README for each type."
  type = map(object({
    type               = string
    document           = string
    selection_criteria = optional(string, null)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in keys(var.log_policies) : can(regex("^[a-zA-Z0-9_./-]{1,100}$", key))])
    error_message = "log_policies keys take 1 to 100 letters, digits and _ . / -. Invalid keys: ${join(", ", [for key in keys(var.log_policies) : key if !can(regex("^[a-zA-Z0-9_./-]{1,100}$", key))])}."
  }

  validation {
    condition     = alltrue([for key, policy in var.log_policies : try(contains(["DATA_PROTECTION_POLICY", "SUBSCRIPTION_FILTER_POLICY", "FIELD_INDEX_POLICY", "TRANSFORMER_POLICY", "METRIC_EXTRACTION_POLICY"], policy.type), false)])
    error_message = "log_policies type must be DATA_PROTECTION_POLICY, SUBSCRIPTION_FILTER_POLICY, FIELD_INDEX_POLICY, TRANSFORMER_POLICY or METRIC_EXTRACTION_POLICY. AWS also has RETENTION_POLICY, which provider 6.75.0 does not support. Invalid keys: ${join(", ", [for key, policy in var.log_policies : key if !try(contains(["DATA_PROTECTION_POLICY", "SUBSCRIPTION_FILTER_POLICY", "FIELD_INDEX_POLICY", "TRANSFORMER_POLICY", "METRIC_EXTRACTION_POLICY"], policy.type), false)])}."
  }

  validation {
    condition     = alltrue([for key, policy in var.log_policies : try(policy.type == "TRANSFORMER_POLICY" ? startswith(trimspace(policy.document), "[") && length([for step in jsondecode(policy.document) : keys(step)]) > 0 : length(keys(jsondecode(policy.document))) > 0, false)])
    error_message = "log_policies document must be JSON: a list of steps for TRANSFORMER_POLICY and an object for every other type. Invalid keys: ${join(", ", [for key, policy in var.log_policies : key if !try(policy.type == "TRANSFORMER_POLICY" ? startswith(trimspace(policy.document), "[") && length([for step in jsondecode(policy.document) : keys(step)]) > 0 : length(keys(jsondecode(policy.document))) > 0, false)])}."
  }

  validation {
    condition     = alltrue([for key, policy in var.log_policies : try(policy.type != "DATA_PROTECTION_POLICY" || length(policy.document) <= 30720 && length(jsondecode(policy.document).Statement) == 2 && toset(jsondecode(policy.document).Statement[0].DataIdentifier) == toset(jsondecode(policy.document).Statement[1].DataIdentifier) && can(jsondecode(policy.document).Statement[0].Operation.Audit.FindingsDestination) && can(jsondecode(policy.document).Statement[1].Operation.Deidentify.MaskConfig), false)])
    error_message = "A DATA_PROTECTION_POLICY document needs two statements with the same DataIdentifier list, first Audit with FindingsDestination and then Deidentify with MaskConfig, in at most 30720 characters. Invalid keys: ${join(", ", [for key, policy in var.log_policies : key if !try(policy.type != "DATA_PROTECTION_POLICY" || length(policy.document) <= 30720 && length(jsondecode(policy.document).Statement) == 2 && toset(jsondecode(policy.document).Statement[0].DataIdentifier) == toset(jsondecode(policy.document).Statement[1].DataIdentifier) && can(jsondecode(policy.document).Statement[0].Operation.Audit.FindingsDestination) && can(jsondecode(policy.document).Statement[1].Operation.Deidentify.MaskConfig), false)])}."
  }

  validation {
    condition     = alltrue([for key, policy in var.log_policies : try(policy.type != "SUBSCRIPTION_FILTER_POLICY" || can(jsondecode(policy.document).DestinationArn) != can(jsondecode(policy.document).OtlpDestination), false)])
    error_message = "A SUBSCRIPTION_FILTER_POLICY document needs exactly one of DestinationArn and OtlpDestination. Invalid keys: ${join(", ", [for key, policy in var.log_policies : key if !try(policy.type != "SUBSCRIPTION_FILTER_POLICY" || can(jsondecode(policy.document).DestinationArn) != can(jsondecode(policy.document).OtlpDestination), false)])}."
  }

  validation {
    condition     = alltrue([for key, policy in var.log_policies : try(policy.type != "FIELD_INDEX_POLICY" || length(try(jsondecode(policy.document).Fields, [])) + length(try(jsondecode(policy.document).FieldsV2, {})) > 0, false)])
    error_message = "A FIELD_INDEX_POLICY document needs at least one field in Fields or FieldsV2. Invalid keys: ${join(", ", [for key, policy in var.log_policies : key if !try(policy.type != "FIELD_INDEX_POLICY" || length(try(jsondecode(policy.document).Fields, [])) + length(try(jsondecode(policy.document).FieldsV2, {})) > 0, false)])}."
  }

  validation {
    condition     = alltrue([for key, policy in var.log_policies : try(policy.type != "METRIC_EXTRACTION_POLICY" || can(jsondecode(policy.document).EmbeddedMetricFormat.Status), false)])
    error_message = "A METRIC_EXTRACTION_POLICY document needs EmbeddedMetricFormat.Status. Invalid keys: ${join(", ", [for key, policy in var.log_policies : key if !try(policy.type != "METRIC_EXTRACTION_POLICY" || can(jsondecode(policy.document).EmbeddedMetricFormat.Status), false)])}."
  }

  validation {
    condition = alltrue([for key, policy in var.log_policies : try(policy.selection_criteria == null || can(regex({
      SUBSCRIPTION_FILTER_POLICY = "^LogGroupName NOT IN \\[.+\\]$"
      TRANSFORMER_POLICY         = "^LogGroupNamePrefix ?= ?\"[^\"]+\"$"
      FIELD_INDEX_POLICY         = "^LogGroupNamePrefix ?= ?\"[^\"]+\"$|^DataSource(Name|Type)\\b.+ AND DataSource(Name|Type)\\b.+$"
      METRIC_EXTRACTION_POLICY   = "^LogGroupName(Prefix)? (NOT )?IN \\[.+\\]$"
    }[policy.type], policy.selection_criteria)), false)])
    error_message = "log_policies selection_criteria does not fit the type. DATA_PROTECTION_POLICY takes none; the README shows the form for the others. Invalid keys: ${join(", ", [for key, policy in var.log_policies : key if !try(policy.selection_criteria == null || can(regex({
      SUBSCRIPTION_FILTER_POLICY = "^LogGroupName NOT IN \\[.+\\]$"
      TRANSFORMER_POLICY         = "^LogGroupNamePrefix ?= ?\"[^\"]+\"$"
      FIELD_INDEX_POLICY         = "^LogGroupNamePrefix ?= ?\"[^\"]+\"$|^DataSource(Name|Type)\\b.+ AND DataSource(Name|Type)\\b.+$"
      METRIC_EXTRACTION_POLICY   = "^LogGroupName(Prefix)? (NOT )?IN \\[.+\\]$"
    }[policy.type], policy.selection_criteria)), false)])}."
  }

  validation {
    condition     = length([for policy in values(var.log_policies) : policy if try(policy.type == "DATA_PROTECTION_POLICY" && true, false)]) <= 1 && length([for policy in values(var.log_policies) : policy if try(policy.type == "SUBSCRIPTION_FILTER_POLICY" && true, false)]) <= 1
    error_message = "AWS allows one DATA_PROTECTION_POLICY and one SUBSCRIPTION_FILTER_POLICY for each account and Region. Got ${length([for policy in values(var.log_policies) : policy if try(policy.type == "DATA_PROTECTION_POLICY" && true, false)])} and ${length([for policy in values(var.log_policies) : policy if try(policy.type == "SUBSCRIPTION_FILTER_POLICY" && true, false)])}."
  }

  validation {
    condition     = alltrue([for type, limit in { TRANSFORMER_POLICY = 20, FIELD_INDEX_POLICY = 40, METRIC_EXTRACTION_POLICY = 5 } : length([for policy in values(var.log_policies) : policy if try(policy.type == type, false)]) <= (anytrue([for policy in values(var.log_policies) : try(policy.type == type && policy.selection_criteria == null, false)]) ? 1 : limit)])
    error_message = "AWS allows 20 TRANSFORMER_POLICY, 40 FIELD_INDEX_POLICY and 5 METRIC_EXTRACTION_POLICY entries, or only one of a type when it has no selection_criteria."
  }
}

variable "log_storage_tier" {
  description = "Storage tier of all log groups in this Region: INTELLIGENT_TIERING moves logs that nobody reads to cheaper storage, STANDARD does not. Null leaves the account as it is."
  type        = string
  default     = null

  validation {
    condition     = var.log_storage_tier == null || try(contains(["STANDARD", "INTELLIGENT_TIERING"], var.log_storage_tier), false)
    error_message = "log_storage_tier must be STANDARD, INTELLIGENT_TIERING or null. Got \"${coalesce(var.log_storage_tier, "null")}\"."
  }
}

variable "transaction_search" {
  description = "Traces of the whole account in CloudWatch, needed to see the traces of AgentCore agents. enabled = true sends them to the log group aws/spans, false sends them to X-Ray again. indexed_percent of them also get a summary in X-Ray: 1 percent is free, above it AWS charges for each span. Null (default) leaves the account as it is."
  type = object({
    enabled         = bool
    indexed_percent = optional(number)
  })
  default = null

  validation {
    condition     = var.transaction_search == null ? true : var.transaction_search.indexed_percent == null ? true : var.transaction_search.enabled && var.transaction_search.indexed_percent >= 0 && var.transaction_search.indexed_percent <= 100
    error_message = "transaction_search.indexed_percent must be 0 to 100, and needs enabled = true. Got ${jsonencode(var.transaction_search)}."
  }
}

variable "telemetry_enrichment" {
  description = "Add the tags of your AWS resources to their metrics and logs. One for each account and Region."
  type        = bool
  default     = false
  nullable    = false
}

variable "otel_enrichment" {
  description = "Make the metrics of AWS services searchable with PromQL. Costs money, see the README. include and exclude map a namespace to metric names, where an empty list means all its metrics. Needs telemetry_enrichment."
  type = object({
    create  = optional(bool, false)
    include = optional(map(set(string)), {})
    exclude = optional(map(set(string)), {})
  })
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key, metrics in var.otel_enrichment.include : try(can(regex("^[^:].{0,254}$", key)) && length(metrics) <= 100 && alltrue([for metric in metrics : length(metric) >= 1 && length(metric) <= 255]), false)])
    error_message = "otel_enrichment.include takes namespaces of 1 to 255 characters that do not start with a colon, each with at most 100 metric names of 1 to 255 characters. Invalid keys: ${join(", ", [for key, metrics in var.otel_enrichment.include : key if !try(can(regex("^[^:].{0,254}$", key)) && length(metrics) <= 100 && alltrue([for metric in metrics : length(metric) >= 1 && length(metric) <= 255]), false)])}."
  }

  validation {
    condition     = alltrue([for key, metrics in var.otel_enrichment.exclude : try(can(regex("^[^:].{0,254}$", key)) && length(metrics) <= 100 && alltrue([for metric in metrics : length(metric) >= 1 && length(metric) <= 255]), false)])
    error_message = "otel_enrichment.exclude takes namespaces of 1 to 255 characters that do not start with a colon, each with at most 100 metric names of 1 to 255 characters. Invalid keys: ${join(", ", [for key, metrics in var.otel_enrichment.exclude : key if !try(can(regex("^[^:].{0,254}$", key)) && length(metrics) <= 100 && alltrue([for metric in metrics : length(metric) >= 1 && length(metric) <= 255]), false)])}."
  }

  validation {
    condition     = length(var.otel_enrichment.include) + length(var.otel_enrichment.exclude) <= 100
    error_message = "otel_enrichment takes at most 100 namespaces in include and exclude together. Got ${length(var.otel_enrichment.include) + length(var.otel_enrichment.exclude)}."
  }

  validation {
    condition     = var.otel_enrichment.create || length(var.otel_enrichment.include) + length(var.otel_enrichment.exclude) == 0
    error_message = "otel_enrichment.include and exclude do nothing while otel_enrichment.create is false."
  }
}

variable "resource_metrics" {
  description = "Detailed metrics of single resources, by label. Costs money. AWS supports only ElastiCache replication groups. An empty metrics list means all metrics."
  type = map(object({
    resource_arn = string
    metrics      = optional(set(string), [])
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key, resource in var.resource_metrics : try(can(regex("^arn:aws[a-z-]*:elasticache:[a-z0-9-]+:[0-9]{12}:replicationgroup:.+$", resource.resource_arn)), false)])
    error_message = "resource_metrics resource_arn must be the ARN of an ElastiCache replication group. Invalid keys: ${join(", ", [for key, resource in var.resource_metrics : key if !try(can(regex("^arn:aws[a-z-]*:elasticache:[a-z0-9-]+:[0-9]{12}:replicationgroup:.+$", resource.resource_arn)), false)])}."
  }

  validation {
    condition     = alltrue([for key, resource in var.resource_metrics : try(length(resource.metrics) <= 500 && alltrue([for metric in resource.metrics : length(metric) >= 1 && length(metric) <= 255]), false)])
    error_message = "resource_metrics metrics takes at most 500 names of 1 to 255 characters. Invalid keys: ${join(", ", [for key, resource in var.resource_metrics : key if !try(length(resource.metrics) <= 500 && alltrue([for metric in resource.metrics : length(metric) >= 1 && length(metric) <= 255]), false)])}."
  }

  validation {
    condition     = length(distinct([for resource in values(var.resource_metrics) : try(resource.resource_arn, null)])) == length(var.resource_metrics)
    error_message = "resource_metrics must name each resource_arn once."
  }
}

variable "pipelines" {
  description = "Telemetry pipelines, by name. A pipeline changes logs while they arrive. Set data_source for logs in CloudWatch Logs, and the module writes the configuration and its role. Set body for any other source: the whole configuration as YAML or JSON, with your own role in it. If it reads from S3 or another company, its log group must exist and allow it first, see the README."
  type = map(object({
    data_source = optional(object({
      name = string
      type = string
    }), null)
    processors = optional(string, "[]")
    body       = optional(string, null)
    role = optional(object({
      arn = string
    }), null)
    managed_policy_arns      = optional(list(string), [])
    permissions_boundary_arn = optional(string, null)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for pipeline in values(var.pipelines) : try(pipeline.role == null, true) ? true : pipeline.data_source != null && can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/.+$", pipeline.role.arn)) && length(pipeline.managed_policy_arns) == 0 && pipeline.permissions_boundary_arn == null])
    error_message = "pipelines[*].role.arn must be the ARN of an IAM role. It goes with data_source, and without managed_policy_arns and permissions_boundary_arn, which are for the role of the module. Invalid keys: ${join(", ", [for key, pipeline in var.pipelines : key if !(try(pipeline.role == null, true) ? true : pipeline.data_source != null && can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/.+$", pipeline.role.arn)) && length(pipeline.managed_policy_arns) == 0 && pipeline.permissions_boundary_arn == null)])}."
  }

  validation {
    condition     = alltrue([for key in keys(var.pipelines) : can(regex("^[a-z][a-z0-9-]{2,27}$", key))])
    error_message = "pipelines keys are the pipeline names: 3 to 28 lowercase letters, digits and -, starting with a letter. Invalid keys: ${join(", ", [for key in keys(var.pipelines) : key if !can(regex("^[a-z][a-z0-9-]{2,27}$", key))])}."
  }

  validation {
    condition     = alltrue([for key, pipeline in var.pipelines : try((pipeline.data_source == null) != (pipeline.body == null), false)])
    error_message = "pipelines need exactly one of data_source and body. Invalid keys: ${join(", ", [for key, pipeline in var.pipelines : key if !try((pipeline.data_source == null) != (pipeline.body == null), false)])}."
  }

  validation {
    condition     = alltrue([for key, pipeline in var.pipelines : try(startswith(trimspace(pipeline.processors), "[") && length([for step in jsondecode(pipeline.processors) : keys(step)]) <= 100 && (pipeline.data_source != null || pipeline.processors == "[]"), false)])
    error_message = "pipelines processors must be a JSON list of at most 100 steps, from jsonencode, and goes only with data_source. Invalid keys: ${join(", ", [for key, pipeline in var.pipelines : key if !try(startswith(trimspace(pipeline.processors), "[") && length([for step in jsondecode(pipeline.processors) : keys(step)]) <= 100 && (pipeline.data_source != null || pipeline.processors == "[]"), false)])}."
  }

  validation {
    condition     = alltrue([for key, pipeline in var.pipelines : try(pipeline.data_source == null || length(pipeline.data_source.name) > 0 && length(pipeline.data_source.type) > 0, false)])
    error_message = "pipelines data_source needs a name and a type, such as amazon_vpc and flow. Invalid keys: ${join(", ", [for key, pipeline in var.pipelines : key if !try(pipeline.data_source == null || length(pipeline.data_source.name) > 0 && length(pipeline.data_source.type) > 0, false)])}."
  }

  validation {
    condition     = alltrue([for key, pipeline in var.pipelines : try(pipeline.body == null || length(pipeline.body) <= 24000 && can(yamldecode(pipeline.body).pipeline.source) && can(yamldecode(pipeline.body).pipeline.sink), false)])
    error_message = "pipelines body must be YAML or JSON of at most 24000 characters with pipeline.source and pipeline.sink. Invalid keys: ${join(", ", [for key, pipeline in var.pipelines : key if !try(pipeline.body == null || length(pipeline.body) <= 24000 && can(yamldecode(pipeline.body).pipeline.source) && can(yamldecode(pipeline.body).pipeline.sink), false)])}."
  }

  validation {
    condition     = length(distinct([for pipeline in values(var.pipelines) : pipeline.data_source if try(pipeline.data_source != null, false)])) == length([for pipeline in values(var.pipelines) : pipeline if try(pipeline.data_source != null, false)])
    error_message = "AWS allows one pipeline for each data source. Two entries of pipelines have the same data_source."
  }

  validation {
    condition     = alltrue([for key, pipeline in var.pipelines : pipeline == null || try(alltrue([for arn in pipeline.managed_policy_arns : can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", arn))]) && length(distinct(pipeline.managed_policy_arns)) == length(pipeline.managed_policy_arns) && (pipeline.permissions_boundary_arn == null || can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", pipeline.permissions_boundary_arn))), false)])
    error_message = "pipelines managed_policy_arns and permissions_boundary_arn must be ARNs of IAM policies, each only once. Invalid keys: ${join(", ", [for key, pipeline in var.pipelines : key if !(pipeline == null || try(alltrue([for arn in pipeline.managed_policy_arns : can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", arn))]) && length(distinct(pipeline.managed_policy_arns)) == length(pipeline.managed_policy_arns) && (pipeline.permissions_boundary_arn == null || can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", pipeline.permissions_boundary_arn))), false))])}."
  }

  validation {
    condition     = alltrue([for key, pipeline in var.pipelines : pipeline == null || try(pipeline.data_source != null || length(pipeline.managed_policy_arns) == 0 && pipeline.permissions_boundary_arn == null, false)])
    error_message = "pipelines managed_policy_arns and permissions_boundary_arn are for the role of the module, so they need data_source. Invalid keys: ${join(", ", [for key, pipeline in var.pipelines : key if !(pipeline == null || try(pipeline.data_source != null || length(pipeline.managed_policy_arns) == 0 && pipeline.permissions_boundary_arn == null, false))])}."
  }
}

variable "s3_tables" {
  description = "Copy new logs to a managed S3 table bucket for Athena and Redshift. sources are data source names and types; the default * and * means all logs. The tables keep a log only as long as its log group does. Encrypted with encryption and kms_key_arn."
  type = object({
    create = optional(bool, false)
    sources = optional(set(object({
      name = string
      type = string
    })), [{ name = "*", type = "*" }])
    role = optional(object({
      arn = string
    }), null)
    managed_policy_arns      = optional(list(string), [])
    permissions_boundary_arn = optional(string, null)
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.s3_tables.role == null ? true : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/.+$", var.s3_tables.role.arn)) && length(var.s3_tables.managed_policy_arns) == 0 && var.s3_tables.permissions_boundary_arn == null
    error_message = "s3_tables.role.arn must be the ARN of an IAM role, without managed_policy_arns and permissions_boundary_arn, which are for the role of the module. Got \"${try(var.s3_tables.role.arn, "null")}\"."
  }

  validation {
    condition     = alltrue([for source in var.s3_tables.sources : try(length(source.name) > 0 && length(source.type) > 0, false)])
    error_message = "s3_tables.sources entries need a name and a type."
  }

  validation {
    condition     = length(var.s3_tables.sources) <= 1 || !contains([for source in var.s3_tables.sources : try("${source.name}/${source.type}", "")], "*/*")
    error_message = "s3_tables.sources with * and * already covers all logs. Remove the other entries."
  }

  validation {
    condition     = try(alltrue([for arn in var.s3_tables.managed_policy_arns : can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", arn))]) && length(distinct(var.s3_tables.managed_policy_arns)) == length(var.s3_tables.managed_policy_arns) && (var.s3_tables.permissions_boundary_arn == null || can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", var.s3_tables.permissions_boundary_arn))), false)
    error_message = "s3_tables managed_policy_arns and permissions_boundary_arn must be ARNs of IAM policies, each only once. Got ${jsonencode([var.s3_tables.managed_policy_arns, var.s3_tables.permissions_boundary_arn])}."
  }
}

variable "alarms" {
  description = "Alarms for pipelines and log policies, off by default: set create = true. disabled skips single alarms and thresholds changes them. Both use the alarm keys <pipeline>_errors, <pipeline>_warnings, subscription_delivery_errors, subscription_delivery_throttling and transformation_errors."
  type = object({
    create        = optional(bool, false)
    sns_topic_arn = optional(string, null)
    disabled      = optional(set(string), [])
    thresholds    = optional(map(number), {})
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.alarms.sns_topic_arn == null || can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}(\\.fifo)?$", var.alarms.sns_topic_arn))
    error_message = "alarms.sns_topic_arn must be null or an SNS topic ARN. Got \"${coalesce(var.alarms.sns_topic_arn, "null")}\"."
  }

  validation {
    condition     = alltrue([for key in var.alarms.disabled : contains(keys(local.possible_alarms), key)])
    error_message = "alarms.disabled has unknown keys: ${join(", ", [for key in var.alarms.disabled : key if !contains(keys(local.possible_alarms), key)])}. Allowed: ${join(", ", keys(local.possible_alarms))}."
  }

  validation {
    condition     = alltrue([for key in keys(var.alarms.thresholds) : contains(keys(local.possible_alarms), key)])
    error_message = "alarms.thresholds has unknown keys: ${join(", ", [for key in keys(var.alarms.thresholds) : key if !contains(keys(local.possible_alarms), key)])}. Allowed: ${join(", ", keys(local.possible_alarms))}."
  }

  validation {
    condition     = alltrue([for value in values(var.alarms.thresholds) : try(value > 0, false)])
    error_message = "alarms.thresholds must be above 0. Invalid keys: ${join(", ", [for key, value in var.alarms.thresholds : key if !try(value > 0, false)])}."
  }
}
