variable "application" {
  description = "First part of every name <application>-<environment>-<name>. Letters, digits, _, . and -. A change needs a new stream, so the plan stops for a stream that exists."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_.-]+$", var.application))
    error_message = "application must be non-empty and have only letters, digits, _, . and -. Got \"${var.application}\"."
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
  description = "Last part of every name <application>-<environment>-<name>. Letters, digits, _, . and -. A change needs a new stream, so the plan stops for a stream that exists."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_.-]+$", var.name))
    error_message = "name must be non-empty and have only letters, digits, _, . and -. Got \"${var.name}\"."
  }

  validation {
    condition     = length("${var.application}-${var.environment}-${var.name}") <= 128
    error_message = "<application>-<environment>-<name> must be at most 128 characters. Got ${length("${var.application}-${var.environment}-${var.name}")}."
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

variable "encryption" {
  description = "Encryption of the records: customer_key (default) uses kms_key_arn, aws_key uses the key alias/aws/kinesis of AWS, which other accounts cannot use. A change works while the stream runs and counts for new records."
  type        = string
  default     = "customer_key"
  nullable    = false

  validation {
    condition     = contains(["customer_key", "aws_key"], var.encryption)
    error_message = "encryption must be customer_key or aws_key. Got \"${var.encryption}\"."
  }
}

variable "kms_key_arn" {
  description = "ARN of your KMS key for the records, in the same account and Region. Who writes needs kms:GenerateDataKey and who reads kms:Decrypt; the policies in the outputs have both. Needed with encryption customer_key. Create it with security/kms."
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

variable "capacity" {
  description = "How the stream grows. mode provisioned (default) has a fixed number of shards, 1 when left out, each for 1 MB or 1,000 records per second in and 2 MB per second out, paid per hour. More than that is refused until you add shards. mode on_demand follows the load and is paid by use; only with it warm_mib_per_second keeps the stream ready for a known peak, which also needs On-demand Advantage in the account. AWS allows two changes of mode in 24 hours."
  type = object({
    mode                = optional(string, "provisioned")
    shards              = optional(number, null)
    warm_mib_per_second = optional(number, null)
  })
  default  = {}
  nullable = false

  validation {
    condition     = contains(["on_demand", "provisioned"], var.capacity.mode)
    error_message = "capacity.mode must be on_demand or provisioned. Got \"${var.capacity.mode}\"."
  }

  validation {
    condition     = var.capacity.shards == null ? true : var.capacity.mode == "provisioned" && var.capacity.shards >= 1 && var.capacity.shards <= 10000 && floor(var.capacity.shards) == var.capacity.shards
    error_message = "capacity.shards must be a whole number from 1 to 10000 and works only with mode provisioned: leave it out with on_demand. Got mode ${var.capacity.mode} and shards ${jsonencode(var.capacity.shards)}."
  }

  validation {
    condition     = var.capacity.warm_mib_per_second == null ? true : var.capacity.mode == "on_demand" && var.capacity.warm_mib_per_second >= 1 && var.capacity.warm_mib_per_second <= 10240 && floor(var.capacity.warm_mib_per_second) == var.capacity.warm_mib_per_second
    error_message = "capacity.warm_mib_per_second must be a whole number from 1 to 10240, and works only with on_demand: set capacity.mode = \"on_demand\". Got ${jsonencode(var.capacity.warm_mib_per_second)} with ${var.capacity.mode}."
  }
}

variable "retention_hours" {
  description = "How long records stay readable, 24 (default) to 8760 hours. More than 24 costs extra. **A lower value deletes older records at once.**"
  type        = number
  default     = 24
  nullable    = false

  validation {
    condition     = var.retention_hours >= 24 && var.retention_hours <= 8760 && floor(var.retention_hours) == var.retention_hours
    error_message = "retention_hours must be a whole number from 24 to 8760. Got ${var.retention_hours}."
  }
}

variable "max_record_kib" {
  description = "Largest record in KiB, 1024 (default) to 10240. More than 1024 is only for a few big records between small ones, and every reader must accept them."
  type        = number
  default     = 1024
  nullable    = false

  validation {
    condition     = var.max_record_kib >= 1024 && var.max_record_kib <= 10240 && floor(var.max_record_kib) == var.max_record_kib
    error_message = "max_record_kib must be a whole number from 1024 to 10240. Got ${var.max_record_kib}."
  }
}

variable "delete_with_consumers" {
  description = "Let a destroy delete the stream also when consumers that others registered still read it. false (default) stops the destroy then. Without such consumers a destroy always deletes the stream with its records."
  type        = bool
  default     = false
  nullable    = false
}

variable "shard_metrics" {
  description = "Metrics for each shard, to find an uneven partition key. Paid for each metric and shard, so none by default: IncomingBytes, IncomingRecords, IteratorAgeMilliseconds, OutgoingBytes, OutgoingRecords, ReadProvisionedThroughputExceeded and WriteProvisionedThroughputExceeded."
  type        = set(string)
  default     = []
  nullable    = false

  validation {
    condition     = length(setsubtract(var.shard_metrics, ["IncomingBytes", "IncomingRecords", "IteratorAgeMilliseconds", "OutgoingBytes", "OutgoingRecords", "ReadProvisionedThroughputExceeded", "WriteProvisionedThroughputExceeded"])) == 0
    error_message = "shard_metrics has unknown metrics: ${join(", ", setsubtract(var.shard_metrics, ["IncomingBytes", "IncomingRecords", "IteratorAgeMilliseconds", "OutgoingBytes", "OutgoingRecords", "ReadProvisionedThroughputExceeded", "WriteProvisionedThroughputExceeded"]))}."
  }
}

variable "consumers" {
  description = "Readers with a speed of their own (enhanced fan-out), by a label: each gets 2 MB per second from each shard. Paid. At most 20, or 50 on demand in an account with On-demand Advantage. principal_arns are roles, users or accounts (arn:aws:iam::<account>:root) that get the right in the policy of the stream; roles of this account can take consumer_policy_jsons instead. compute/lambda and other readers take the ARN from consumer_arns."
  type = map(object({
    principal_arns = optional(list(string), [])
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for label in keys(var.consumers) : can(regex("^[a-z][a-z0-9-]*$", label)) && length("${var.application}-${var.environment}-${var.name}-${label}") <= 128])
    error_message = "consumers labels must have only lowercase letters, digits and -, and <application>-<environment>-<name>-<label> at most 128 characters. Got ${join(", ", keys(var.consumers))}."
  }

  validation {
    condition     = length(var.consumers) <= (var.capacity.mode == "on_demand" ? 50 : 20)
    error_message = "consumers allows at most 20 entries. Up to 50 need capacity.mode = \"on_demand\" and On-demand Advantage in the account. Got ${length(var.consumers)} with ${var.capacity.mode}."
  }

  validation {
    condition     = alltrue(flatten([for consumer in values(var.consumers) : [for arn in consumer.principal_arns : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:(root|(role|user)/.+)$", arn))]]))
    error_message = "consumers[*].principal_arns must be ARNs of IAM roles, users or accounts, such as arn:aws:iam::111122223333:role/reader. AWS services and * are not allowed. Got ${jsonencode({ for label, consumer in var.consumers : label => consumer.principal_arns })}."
  }
}

variable "allow" {
  description = "Who gets rights in the policy of the stream, by a label: principal_arns (roles, users or accounts) and access: read, write or read_write. Needed for other accounts, which also need the right in their own policy and on your key. Roles of this account can take producer_policy_json and reader_policy_json instead."
  type = map(object({
    principal_arns = list(string)
    access         = string
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for label, allow in var.allow : can(regex("^[a-z][a-z0-9-]*$", label)) && length(allow.principal_arns) > 0 && contains(["read", "write", "read_write"], allow.access)])
    error_message = "allow needs labels with lowercase letters, digits and -, at least one of principal_arns, and access read, write or read_write. Got ${jsonencode(var.allow)}."
  }

  validation {
    condition     = alltrue(flatten([for allow in values(var.allow) : [for arn in allow.principal_arns : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:(root|(role|user)/.+)$", arn))]]))
    error_message = "allow[*].principal_arns must be ARNs of IAM roles, users or accounts, such as arn:aws:iam::111122223333:role/writer. AWS services and * are not allowed. Got ${jsonencode({ for label, allow in var.allow : label => allow.principal_arns })}."
  }
}

variable "alarms" {
  description = "CloudWatch alarms, off by default: set create = true. Keys: iterator_age (half of retention_hours, in milliseconds), write_throttles, read_throttles and failed_records (1 in each of 5 minutes), put_success and get_success (0.99), write_capacity and read_capacity (80 percent of all shards, only with provisioned), and <label>_behind for each of consumers (half of retention_hours, in milliseconds)."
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
    condition     = length([for key, value in var.alarms.thresholds : key if endswith(key, "_success") && try(value > 1, true)]) == 0
    error_message = "alarms.thresholds of put_success and get_success are a share from 0 to 1, such as 0.99."
  }

  validation {
    condition     = length([for key, value in var.alarms.thresholds : key if try(value <= 0, true)]) == 0
    error_message = "alarms.thresholds must be above 0. Invalid keys: ${join(", ", [for key, value in var.alarms.thresholds : key if try(value <= 0, true)])}."
  }
}
