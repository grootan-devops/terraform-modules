variable "application" {
  description = "First part of the name <application>-<environment>-<name>. Lowercase letters, digits and -. A change replaces the pipe."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]*$", var.application))
    error_message = "application must start with a lowercase letter or digit and have only lowercase letters, digits and -. Got \"${var.application}\"."
  }
}

variable "environment" {
  description = "Environment label: sandbox, dev, test, qa, uat, staging, preprod or prod. No default depends on it. A change replaces the pipe."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["sandbox", "dev", "test", "qa", "uat", "staging", "preprod", "prod"], var.environment)
    error_message = "environment must be sandbox, dev, test, qa, uat, staging, preprod or prod. Got \"${var.environment}\"."
  }
}

variable "name" {
  description = "Last part of the name <application>-<environment>-<name>. Lowercase letters, digits and -. A change replaces the pipe."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9-]*[a-z0-9]$", var.name))
    error_message = "name must end with a lowercase letter or digit and have only lowercase letters, digits and -. Got \"${var.name}\"."
  }

  validation {
    condition     = length("${var.application}-${var.environment}-${var.name}") <= 64
    error_message = "The name <application>-<environment>-<name> must be at most 64 characters, the limit for the name of a pipe. Got ${length("${var.application}-${var.environment}-${var.name}")}."
  }
}

variable "tags" {
  description = "Additional tags of the pipe, the role and the logs. At most 46. The governance tags Application, Environment, Name and ManagedBy always win."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(var.tags) <= 46
    error_message = "tags allows at most 46 entries (AWS takes 50 tags and the 4 governance tags use the rest). Got ${length(var.tags)}."
  }

  validation {
    condition     = alltrue([for key, value in var.tags : can(regex("^[a-zA-Z0-9 +=._:/@-]{1,128}$", key)) && try(length(value) <= 256, false)])
    error_message = "tags keys must be 1 to 128 letters, digits, spaces and + = . _ : / @ -, and values at most 256 characters. Invalid keys: ${join(", ", [for key, value in var.tags : key if !(can(regex("^[a-zA-Z0-9 +=._:/@-]{1,128}$", key)) && try(length(value) <= 256, false))])}."
  }

  validation {
    condition     = alltrue([for key in keys(var.tags) : !startswith(lower(key), "aws:")])
    error_message = "tags keys must not start with aws: in any case (reserved by AWS). Invalid: ${join(", ", [for key in keys(var.tags) : key if startswith(lower(key), "aws:")])}."
  }
}

variable "description" {
  description = "What the pipe is for. At most 512 characters. Null is \"Managed by Terraform\"."
  type        = string
  default     = null

  validation {
    condition     = var.description == null ? true : length(var.description) >= 1 && length(var.description) <= 512 && !can(regex("[[:cntrl:]]", var.description))
    error_message = "description must be 1 to 512 characters without line breaks. Got ${length(coalesce(var.description, " "))} characters."
  }
}

variable "encryption" {
  description = "Encryption of the filters and templates of the pipe, and of the log group: customer_key uses kms_key_arn, aws_key uses a key of AWS. Events in a pipe are never stored."
  type        = string
  default     = "customer_key"
  nullable    = false

  validation {
    condition     = contains(["customer_key", "aws_key"], var.encryption)
    error_message = "encryption must be customer_key or aws_key. Got \"${var.encryption}\"."
  }
}

variable "kms_key_arn" {
  description = "ARN of your symmetric KMS key in the same account and Region. Needed with customer_key, not allowed with aws_key."
  type        = string
  default     = null

  validation {
    condition     = var.kms_key_arn == null || can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/([0-9a-f-]{36}|mrk-[0-9a-f]{32})$", var.kms_key_arn))
    error_message = "kms_key_arn must be the ARN of a KMS key. Key IDs and aliases are not accepted. Got \"${coalesce(var.kms_key_arn, "null")}\"."
  }

  validation {
    condition     = (var.encryption == "customer_key") == (var.kms_key_arn != null)
    error_message = "kms_key_arn is needed exactly when encryption is customer_key. Got encryption \"${var.encryption}\" and kms_key_arn \"${coalesce(var.kms_key_arn, "null")}\"."
  }
}

variable "paused" {
  description = "true stops the pipe. Events wait in the source, as long as the source keeps them."
  type        = bool
  default     = false
  nullable    = false
}

variable "event_source" {
  description = "Where events come from: arn of an SQS queue, Kinesis stream, DynamoDB stream, Amazon MQ broker or MSK cluster, or kafka.bootstrap_servers for your own Kafka. filters are up to 5 JSON patterns, one match is enough. stream is needed for Kinesis and DynamoDB, kafka for MSK and your own Kafka, broker and login for MQ. login takes the ARN of a secret, never its value. Another source replaces the pipe."
  type = object({
    arn                  = optional(string, null)
    filters              = optional(list(string), [])
    batch_size           = optional(number, null)
    batch_window_seconds = optional(number, 0)

    stream = optional(object({
      starting_position    = optional(string, "TRIM_HORIZON")
      starting_timestamp   = optional(string, null)
      split_failed_batches = optional(bool, false)
      parallel_batches     = optional(number, 1)
      dead_letter_queue    = optional(object({ arn = string }), null)

      retry = optional(object({
        max_attempts    = optional(number, -1)
        max_age_seconds = optional(number, -1)
      }), {})
    }), null)

    kafka = optional(object({
      topic              = string
      starting_position  = optional(string, "TRIM_HORIZON")
      consumer_group_id  = optional(string, null)
      bootstrap_servers  = optional(list(string), [])
      subnet_ids         = optional(list(string), [])
      security_group_ids = optional(list(string), [])
      ca_secret_arn      = optional(string, null)
    }), null)

    broker = optional(object({
      engine       = string
      queue        = string
      virtual_host = optional(string, null)
    }), null)

    login = optional(object({
      type       = string
      secret_arn = string
    }), null)
  })
  nullable = false

  validation {
    condition     = var.event_source.arn == null ? true : can(regex("^arn:aws[a-z-]*:(sqs:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,80}(\\.fifo)?|kinesis:[a-z0-9-]+:[0-9]{12}:stream/[A-Za-z0-9_.-]{1,128}|dynamodb:[a-z0-9-]+:[0-9]{12}:table/[A-Za-z0-9_.-]{3,255}/stream/[0-9T:.-]+|mq:[a-z0-9-]+:[0-9]{12}:broker:[A-Za-z0-9_-]+:b-[0-9a-f-]+|kafka:[a-z0-9-]+:[0-9]{12}:cluster/[^/]+/[^/]+)$", var.event_source.arn))
    error_message = "event_source.arn must be the ARN of an SQS queue, Kinesis stream, DynamoDB stream (with /stream/ and its date), Amazon MQ broker or MSK cluster. Got \"${coalesce(var.event_source.arn, "null")}\"."
  }

  validation {
    condition     = (var.event_source.arn == null) == (length(try(var.event_source.kafka.bootstrap_servers, [])) > 0)
    error_message = "event_source needs either arn, or kafka.bootstrap_servers for your own Kafka, and not both."
  }

  validation {
    condition     = length(var.event_source.filters) <= 5 && alltrue([for pattern in var.event_source.filters : can(keys(jsondecode(pattern))) && length(pattern) <= 4096])
    error_message = "event_source.filters takes at most 5 JSON event patterns of 4,096 characters. Use jsonencode({...}). Got ${length(var.event_source.filters)}."
  }

  validation {
    condition     = (var.event_source.batch_size == null ? true : var.event_source.batch_size >= 1 && var.event_source.batch_size <= 10000 && floor(var.event_source.batch_size) == var.event_source.batch_size) && try(var.event_source.batch_window_seconds >= 0 && var.event_source.batch_window_seconds <= 300 && floor(var.event_source.batch_window_seconds) == var.event_source.batch_window_seconds, false)
    error_message = "event_source.batch_size must be a whole number from 1 to 10000, and batch_window_seconds from 0 to 300."
  }

  validation {
    condition     = (var.event_source.stream != null) == (var.event_source.arn == null ? false : can(regex("^arn:aws[a-z-]*:(kinesis|dynamodb):", var.event_source.arn)))
    error_message = "event_source.stream is needed for a Kinesis or DynamoDB stream, at least stream = {}, and fits no other source."
  }

  validation {
    condition     = var.event_source.stream == null || try(contains(["TRIM_HORIZON", "LATEST", "AT_TIMESTAMP"], var.event_source.stream.starting_position) && (var.event_source.stream.starting_position == "AT_TIMESTAMP") == (var.event_source.stream.starting_timestamp != null) && (var.event_source.stream.starting_timestamp == null || can(timeadd(var.event_source.stream.starting_timestamp, "0s"))), false)
    error_message = "event_source.stream.starting_position must be TRIM_HORIZON, LATEST or AT_TIMESTAMP. AT_TIMESTAMP needs starting_timestamp such as 2026-12-24T00:00:00Z, and the others do not take it. Got ${jsonencode(try([var.event_source.stream.starting_position, var.event_source.stream.starting_timestamp], null))}."
  }

  validation {
    condition     = try(var.event_source.stream.starting_position, "LATEST") != "AT_TIMESTAMP" || try(can(regex("^arn:aws[a-z-]*:kinesis:", var.event_source.arn)), false)
    error_message = "event_source.stream.starting_position AT_TIMESTAMP works only with Kinesis."
  }

  validation {
    condition     = var.event_source.stream == null || try((var.event_source.stream.retry.max_attempts == -1 || var.event_source.stream.retry.max_attempts >= 1 && var.event_source.stream.retry.max_attempts <= 10000) && (var.event_source.stream.retry.max_age_seconds == -1 || var.event_source.stream.retry.max_age_seconds >= 60 && var.event_source.stream.retry.max_age_seconds <= 604800) && var.event_source.stream.parallel_batches >= 1 && var.event_source.stream.parallel_batches <= 10 && alltrue([for number in [var.event_source.stream.retry.max_attempts, var.event_source.stream.retry.max_age_seconds, var.event_source.stream.parallel_batches] : floor(number) == number]), false)
    error_message = "event_source.stream needs whole numbers: retry.max_attempts -1 (no limit) or 1 to 10000, retry.max_age_seconds -1 or 60 to 604800, parallel_batches 1 to 10. The provider cannot set 0 attempts. Got ${jsonencode(try([var.event_source.stream.retry.max_attempts, var.event_source.stream.retry.max_age_seconds, var.event_source.stream.parallel_batches], null))}."
  }

  validation {
    condition     = try(var.event_source.stream.dead_letter_queue, null) == null || can(regex("^arn:aws[a-z-]*:(sqs|sns):[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}$", var.event_source.stream.dead_letter_queue.arn))
    error_message = "event_source.stream.dead_letter_queue.arn must be the ARN of a standard SQS queue or SNS topic. FIFO is not possible. Got \"${try(coalesce(var.event_source.stream.dead_letter_queue.arn), "null")}\"."
  }

  validation {
    condition     = (var.event_source.kafka != null) == (var.event_source.arn == null || can(regex("^arn:aws[a-z-]*:kafka:", coalesce(var.event_source.arn, "none"))))
    error_message = "event_source.kafka is needed for an MSK cluster or your own Kafka, and fits no other source."
  }

  validation {
    condition     = var.event_source.kafka == null || try(can(regex("^[A-Za-z0-9_-][A-Za-z0-9_.-]{1,248}$", var.event_source.kafka.topic)) && contains(["TRIM_HORIZON", "LATEST"], var.event_source.kafka.starting_position) && (var.event_source.kafka.consumer_group_id == null || can(regex("^[A-Za-z0-9/*:_+=.@-]{1,200}$", var.event_source.kafka.consumer_group_id))), false)
    error_message = "event_source.kafka needs a topic of 2 to 249 letters, digits and . _ -, starting_position TRIM_HORIZON or LATEST, and a consumer_group_id of at most 200 characters. Got ${jsonencode(try([var.event_source.kafka.topic, var.event_source.kafka.starting_position, var.event_source.kafka.consumer_group_id], null))}."
  }

  validation {
    condition     = var.event_source.kafka == null || try(length(var.event_source.kafka.bootstrap_servers) <= 3 && alltrue([for server in var.event_source.kafka.bootstrap_servers : can(regex("^[A-Za-z0-9.-]+:[0-9]{1,5}$", server))]), false)
    error_message = "event_source.kafka.bootstrap_servers takes 1 to 3 entries such as kafka.example.com:9096."
  }

  validation {
    condition     = var.event_source.kafka == null || try((length(var.event_source.kafka.subnet_ids) > 0) == (length(var.event_source.kafka.security_group_ids) > 0) && length(var.event_source.kafka.subnet_ids) <= 16 && length(var.event_source.kafka.security_group_ids) <= 5 && alltrue([for id in var.event_source.kafka.subnet_ids : can(regex("^subnet-[0-9a-f]+$", id))]) && alltrue([for id in var.event_source.kafka.security_group_ids : can(regex("^sg-[0-9a-f]+$", id))]), false)
    error_message = "event_source.kafka needs subnet_ids (at most 16) and security_group_ids (at most 5) together."
  }

  validation {
    condition     = var.event_source.kafka == null || var.event_source.arn == null || try(length(var.event_source.kafka.subnet_ids) == 0 && var.event_source.kafka.ca_secret_arn == null, false)
    error_message = "event_source.kafka.subnet_ids, security_group_ids and ca_secret_arn are only for your own Kafka. AWS reads the network of an MSK cluster itself."
  }

  validation {
    condition     = try(var.event_source.kafka.ca_secret_arn, null) == null || can(regex("^arn:aws[a-z-]*:secretsmanager:[a-z0-9-]+:[0-9]{12}:secret:[A-Za-z0-9/_+=.@!-]+$", var.event_source.kafka.ca_secret_arn))
    error_message = "event_source.kafka.ca_secret_arn must be the ARN of a secret in Secrets Manager."
  }

  validation {
    condition     = (var.event_source.broker != null) == can(regex("^arn:aws[a-z-]*:mq:", coalesce(var.event_source.arn, "none")))
    error_message = "event_source.broker is needed for an Amazon MQ broker, and fits no other source."
  }

  validation {
    condition     = var.event_source.broker == null || try(contains(["activemq", "rabbitmq"], var.event_source.broker.engine) && length(var.event_source.broker.queue) >= 1 && length(var.event_source.broker.queue) <= 1000 && (var.event_source.broker.virtual_host == null || var.event_source.broker.engine == "rabbitmq" && can(regex("^[A-Za-z0-9/*:_+=.@-]{1,200}$", var.event_source.broker.virtual_host))), false)
    error_message = "event_source.broker needs engine activemq or rabbitmq, and a queue. virtual_host is only for rabbitmq. Got ${jsonencode(var.event_source.broker)}."
  }

  validation {
    condition     = var.event_source.login == null || can(regex("^arn:aws[a-z-]*:secretsmanager:[a-z0-9-]+:[0-9]{12}:secret:[A-Za-z0-9/_+=.@!-]+$", var.event_source.login.secret_arn))
    error_message = "event_source.login.secret_arn must be the ARN of a secret in Secrets Manager. Never write a user or password here."
  }

  validation {
    condition     = var.event_source.broker == null || try(var.event_source.login.type, null) == "basic"
    error_message = "event_source.login with type basic is needed for an Amazon MQ broker."
  }

  validation {
    condition     = var.event_source.login == null || try(contains(var.event_source.broker != null ? ["basic"] : var.event_source.kafka == null ? [] : var.event_source.arn != null ? ["mtls", "scram_512"] : ["basic", "mtls", "scram_256", "scram_512"], var.event_source.login.type), false)
    error_message = "event_source.login.type must be basic for Amazon MQ, scram_512 or mtls for MSK, and basic, scram_256, scram_512 or mtls for your own Kafka. Other sources take no login. Got \"${try(coalesce(var.event_source.login.type), "null")}\"."
  }
}

variable "enrichment" {
  description = "Optional step that adds data before the target: arn of a Lambda function, Express state machine, API Gateway method or API destination. template changes what the step gets. http is only for API Gateway and API destinations."
  type = object({
    arn      = string
    template = optional(string, null)
    http = optional(object({
      path_value = optional(string, null)
      headers    = optional(map(string), {})
      query      = optional(map(string), {})
    }), null)
  })
  default = null

  validation {
    condition     = var.enrichment == null || can(regex("^arn:aws[a-z-]*:(lambda:[a-z0-9-]+:[0-9]{12}:function:[A-Za-z0-9_-]{1,64}(:[A-Za-z0-9$_-]{1,128})?|states:[a-z0-9-]+:[0-9]{12}:stateMachine:[A-Za-z0-9_-]{1,80}(:[A-Za-z0-9_-]{1,80})?|execute-api:[a-z0-9-]+:[0-9]{12}:[a-z0-9]+/.+|events:[a-z0-9-]+:[0-9]{12}:api-destination/[A-Za-z0-9._-]+/[a-z0-9-]+)$", var.enrichment.arn))
    error_message = "enrichment.arn must be the ARN of a Lambda function, Express state machine, API Gateway method or API destination. Got \"${try(coalesce(var.enrichment.arn), "null")}\"."
  }

  validation {
    condition     = try(var.enrichment.template, null) == null || try(length(var.enrichment.template) >= 1 && length(var.enrichment.template) <= 8192, false)
    error_message = "enrichment.template must have 1 to 8,192 characters."
  }

  validation {
    condition     = try(var.enrichment.http, null) == null || can(regex(":(execute-api|events):", var.enrichment.arn))
    error_message = "enrichment.http fits only API Gateway and API destinations."
  }
}

variable "target" {
  description = "Where events go: arn of an SQS queue, SNS topic, Lambda function, state machine, Kinesis stream, Firehose stream, Classic event bus, API destination, API Gateway method, log group, ECS cluster, Batch job queue, Redshift or SageMaker pipeline. template changes the event. The README lists which other field belongs to which target."
  type = object({
    arn                      = string
    template                 = optional(string, null)
    wait_for_result          = optional(bool, null)
    message_group_id         = optional(string, null)
    message_deduplication_id = optional(string, null)
    partition_key            = optional(string, null)

    event = optional(object({
      source      = optional(string, null)
      detail_type = optional(string, null)
      resources   = optional(list(string), null)
      time        = optional(string, null)
    }), null)

    log = optional(object({
      stream_name = optional(string, null)
      timestamp   = optional(string, null)
    }), null)

    http = optional(object({
      path_value = optional(string, null)
      headers    = optional(map(string), {})
      query      = optional(map(string), {})
    }), null)

    task = optional(object({
      task_definition_arn = string
      role_arns           = optional(map(string), {})
      count               = optional(number, 1)
      launch_type         = optional(string, "FARGATE")
      platform_version    = optional(string, null)
      group               = optional(string, null)
      execute_command     = optional(bool, false)
      subnet_ids          = optional(list(string), [])
      security_group_ids  = optional(list(string), [])
      public_ip           = optional(bool, false)
      cpu                 = optional(string, null)
      memory              = optional(string, null)
      propagate_tags      = optional(bool, false)
      managed_tags        = optional(bool, false)

      capacity_providers = optional(map(object({
        weight = optional(number, 1)
        base   = optional(number, 0)
      })), {})

      containers = optional(map(object({
        command     = optional(list(string), null)
        environment = optional(map(string), {})
      })), {})
    }), null)

    job = optional(object({
      job_definition_arn = string
      name               = string
      parameters         = optional(map(string), {})
      array_size         = optional(number, null)
      attempts           = optional(number, null)
      command            = optional(list(string), [])
      environment        = optional(map(string), {})
      resources          = optional(map(string), {})
    }), null)

    sql = optional(object({
      database   = string
      secret_arn = string
      statements = list(string)
      name       = optional(string, null)
      with_event = optional(bool, false)
    }), null)

    pipeline_parameters = optional(map(string), {})
  })
  nullable = false

  validation {
    condition     = can(regex("^arn:aws[a-z-]*:(sqs:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,80}(\\.fifo)?|sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}|lambda:[a-z0-9-]+:[0-9]{12}:function:[A-Za-z0-9_-]{1,64}(:[A-Za-z0-9$_-]{1,128})?|states:[a-z0-9-]+:[0-9]{12}:stateMachine:[A-Za-z0-9_-]{1,80}(:[A-Za-z0-9_-]{1,80})?|kinesis:[a-z0-9-]+:[0-9]{12}:stream/[A-Za-z0-9_.-]{1,128}|firehose:[a-z0-9-]+:[0-9]{12}:deliverystream/[A-Za-z0-9_.-]{1,64}|events:[a-z0-9-]+:[0-9]{12}:(event-bus/[A-Za-z0-9._/-]+|api-destination/[A-Za-z0-9._-]+/[a-z0-9-]+)|execute-api:[a-z0-9-]+:[0-9]{12}:[a-z0-9]+/.+|logs:[a-z0-9-]+:[0-9]{12}:log-group:[A-Za-z0-9._/#-]+(:\\*)?|ecs:[a-z0-9-]+:[0-9]{12}:cluster/[A-Za-z0-9_-]+|batch:[a-z0-9-]+:[0-9]{12}:job-queue/[A-Za-z0-9_-]+|redshift:[a-z0-9-]+:[0-9]{12}:cluster:[a-z0-9-]+|redshift-serverless:[a-z0-9-]+:[0-9]{12}:workgroup/[a-z0-9-]+|sagemaker:[a-z0-9-]+:[0-9]{12}:pipeline/[A-Za-z0-9-]+)$", var.target.arn))
    error_message = "target.arn must be the ARN of an SQS queue, standard SNS topic, Lambda function, state machine, Kinesis stream, Firehose stream, Classic event bus, API destination, API Gateway method, log group, ECS cluster, Batch job queue, Redshift cluster or workgroup, or SageMaker pipeline. A pipe cannot send to a Custom Event Bus (event-busv2). Got \"${coalesce(var.target.arn, "null")}\"."
  }

  validation {
    condition     = var.target.template == null || try(length(var.target.template) >= 1 && length(var.target.template) <= 8192, false)
    error_message = "target.template must have 1 to 8,192 characters."
  }

  validation {
    condition     = var.target.wait_for_result == null || can(regex("^arn:aws[a-z-]*:(lambda|states):", var.target.arn))
    error_message = "target.wait_for_result fits only a Lambda function or an Express state machine."
  }

  validation {
    condition     = can(regex(":sqs:.*\\.fifo$", var.target.arn)) ? var.target.message_group_id != null : var.target.message_group_id == null && var.target.message_deduplication_id == null
    error_message = "target.message_group_id is needed for a FIFO queue, such as $.messageAttributes.group. message_group_id and message_deduplication_id fit no other target."
  }

  validation {
    condition     = alltrue([for id in [var.target.message_group_id, var.target.message_deduplication_id] : id == null || try(length(id) >= 1 && length(id) <= 100, false)])
    error_message = "target.message_group_id and message_deduplication_id must have 1 to 100 characters."
  }

  validation {
    condition     = (var.target.partition_key != null) == can(regex("^arn:aws[a-z-]*:kinesis:", var.target.arn)) && (var.target.partition_key == null || try(length(var.target.partition_key) >= 1 && length(var.target.partition_key) <= 256, false))
    error_message = "target.partition_key, 1 to 256 characters such as $.partitionKey, is needed for a Kinesis stream and fits no other target."
  }

  validation {
    condition     = var.target.event == null || can(regex(":event-bus/", var.target.arn))
    error_message = "target.event fits only an event bus."
  }

  validation {
    condition     = var.target.event == null || try((var.target.event.source == null || length(var.target.event.source) <= 256 && length(var.target.event.source) >= 1 && !startswith(var.target.event.source, "aws.")) && (var.target.event.detail_type == null || length(var.target.event.detail_type) <= 128 && length(var.target.event.detail_type) >= 1) && length(coalesce(var.target.event.resources, [])) <= 10 && (var.target.event.time == null || startswith(var.target.event.time, "$.")), false)
    error_message = "target.event needs a source of at most 256 characters that does not start with aws., a detail_type of at most 128, at most 10 resources, and time as a path such as $.body.time."
  }

  validation {
    condition     = var.target.log == null || can(regex("^arn:aws[a-z-]*:logs:", var.target.arn))
    error_message = "target.log fits only a log group."
  }

  validation {
    condition     = try(var.target.log.timestamp, null) == null || startswith(try(var.target.log.timestamp, ""), "$.")
    error_message = "target.log.timestamp must be a path such as $.timestamp."
  }

  validation {
    condition     = var.target.http == null || can(regex("^arn:aws[a-z-]*:(execute-api:|events:.*:api-destination/)", var.target.arn))
    error_message = "target.http fits only API Gateway and API destinations."
  }

  validation {
    condition     = (var.target.task != null) == can(regex("^arn:aws[a-z-]*:ecs:", var.target.arn))
    error_message = "target.task is needed for an ECS cluster, and fits no other target."
  }

  validation {
    condition     = var.target.task == null || can(regex("^arn:aws[a-z-]*:ecs:[a-z0-9-]+:[0-9]{12}:task-definition/[A-Za-z0-9_-]+(:[0-9]+)?$", var.target.task.task_definition_arn)) && try(alltrue([for arn in values(var.target.task.role_arns) : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/[A-Za-z0-9+=,.@_/-]+$", arn))]), false)
    error_message = "target.task.task_definition_arn must be the ARN of a task definition, with or without a revision, and role_arns the ARNs of its execution role and task role by your own label."
  }

  validation {
    condition     = var.target.task == null || try(var.target.task.count >= 1 && var.target.task.count <= 10 && floor(var.target.task.count) == var.target.task.count && contains(["FARGATE", "EC2", "EXTERNAL"], var.target.task.launch_type), false)
    error_message = "target.task.count must be 1 to 10, and launch_type FARGATE, EC2 or EXTERNAL."
  }

  validation {
    condition     = var.target.task == null || try(length(var.target.task.subnet_ids) <= 16 && length(var.target.task.security_group_ids) <= 5 && (length(var.target.task.subnet_ids) > 0 || length(var.target.task.security_group_ids) == 0 && !var.target.task.public_ip) && (length(var.target.task.subnet_ids) > 0 || var.target.task.launch_type != "FARGATE" || length(var.target.task.capacity_providers) > 0) && alltrue([for id in var.target.task.subnet_ids : can(regex("^subnet-[0-9a-f]+$", id))]) && alltrue([for id in var.target.task.security_group_ids : can(regex("^sg-[0-9a-f]+$", id))]), false)
    error_message = "target.task.subnet_ids (at most 16) is needed for FARGATE and for security_group_ids (at most 5) and public_ip."
  }

  validation {
    condition     = var.target.task == null || try(length(var.target.task.capacity_providers) <= 6 && alltrue([for provider in values(var.target.task.capacity_providers) : provider.weight >= 0 && provider.weight <= 1000 && provider.base >= 0 && provider.base <= 100000]) && length([for provider in values(var.target.task.capacity_providers) : provider if provider.base > 0]) <= 1, false)
    error_message = "target.task.capacity_providers takes at most 6 entries with weight 0 to 1000 and base 0 to 100000, and only one of them may have a base above 0."
  }

  validation {
    condition     = (var.target.job != null) == can(regex("^arn:aws[a-z-]*:batch:", var.target.arn))
    error_message = "target.job is needed for a Batch job queue, and fits no other target."
  }

  validation {
    condition     = var.target.job == null || try(can(regex("^arn:aws[a-z-]*:batch:[a-z0-9-]+:[0-9]{12}:job-definition/[A-Za-z0-9_-]+(:[0-9]+)?$", var.target.job.job_definition_arn)) && length(var.target.job.name) >= 1 && length(var.target.job.name) <= 128 && (var.target.job.array_size == null ? true : var.target.job.array_size >= 2 && var.target.job.array_size <= 10000) && (var.target.job.attempts == null ? true : var.target.job.attempts >= 1 && var.target.job.attempts <= 10) && length(setsubtract(keys(var.target.job.resources), ["GPU", "MEMORY", "VCPU"])) == 0, false)
    error_message = "target.job needs the ARN of a job definition, a name of 1 to 128 characters, array_size 2 to 10000, attempts 1 to 10, and resources with the keys GPU, MEMORY and VCPU."
  }

  validation {
    condition     = (var.target.sql != null) == can(regex("^arn:aws[a-z-]*:redshift(-serverless)?:", var.target.arn))
    error_message = "target.sql is needed for Redshift, and fits no other target."
  }

  validation {
    condition     = var.target.sql == null || try(length(var.target.sql.database) >= 1 && length(var.target.sql.database) <= 64 && can(regex("^arn:aws[a-z-]*:secretsmanager:[a-z0-9-]+:[0-9]{12}:secret:[A-Za-z0-9/_+=.@!-]+$", var.target.sql.secret_arn)) && length(var.target.sql.statements) >= 1 && length(var.target.sql.statements) <= 40 && (var.target.sql.name == null || length(var.target.sql.name) <= 500), false)
    error_message = "target.sql needs a database, secret_arn as the ARN of a secret in Secrets Manager, 1 to 40 statements, and a name of at most 500 characters."
  }

  validation {
    condition     = try(length(var.target.pipeline_parameters) == 0 || can(regex("^arn:aws[a-z-]*:sagemaker:", var.target.arn)) && length(var.target.pipeline_parameters) <= 200, false)
    error_message = "target.pipeline_parameters fits only a SageMaker pipeline, with at most 200 entries."
  }
}

variable "connected_kms_key_arns" {
  description = "KMS keys of the encrypted source, target, dead-letter queue and secrets, by your own label. The role may then use them. Each key policy must allow the role too."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = alltrue([for arn in values(var.connected_kms_key_arns) : can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/([0-9a-f-]{36}|mrk-[0-9a-f]{32})$", arn))])
    error_message = "connected_kms_key_arns must be ARNs of KMS keys, not aliases. Got ${jsonencode(var.connected_kms_key_arns)}."
  }

  validation {
    condition     = length(var.connected_kms_key_arns) == 0 || var.role == null
    error_message = "connected_kms_key_arns gives rights to the role of the module. Leave it out with role."
  }
}

variable "role" {
  description = "Your own role for the pipe, as { arn }. It must trust pipes.amazonaws.com. By default the module makes one with rights only for this source, enrichment and target."
  type        = object({ arn = string })
  default     = null

  validation {
    condition     = var.role == null ? true : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/[A-Za-z0-9+=,.@_/-]+$", var.role.arn))
    error_message = "role.arn must be the ARN of an IAM role. Got \"${try(coalesce(var.role.arn, "null"), "null")}\"."
  }

  validation {
    condition     = var.role == null || length(var.managed_policy_arns) == 0 && var.permissions_boundary_arn == null
    error_message = "managed_policy_arns and permissions_boundary_arn belong to the role of the module. Leave them out together with role."
  }
}

variable "managed_policy_arns" {
  description = "More policies for the role of the module, as ARNs."
  type        = list(string)
  default     = []
  nullable    = false

  validation {
    condition     = alltrue([for arn in var.managed_policy_arns : can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", arn))])
    error_message = "managed_policy_arns must be ARNs of IAM policies. Got ${jsonencode(var.managed_policy_arns)}."
  }
}

variable "permissions_boundary_arn" {
  description = "ARN of a policy that limits what the role of the module can do."
  type        = string
  default     = null

  validation {
    condition     = var.permissions_boundary_arn == null || can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", var.permissions_boundary_arn))
    error_message = "permissions_boundary_arn must be the ARN of an IAM policy. Got \"${coalesce(var.permissions_boundary_arn, "null")}\"."
  }
}

variable "pipe_logs" {
  description = "Log of the pipe in CloudWatch Logs, off by default. level: ERROR, INFO or TRACE. include_execution_data = true writes the events, requests and answers into the log."
  type = object({
    create                 = optional(bool, false)
    level                  = optional(string, "ERROR")
    include_execution_data = optional(bool, false)
    retention_in_days      = optional(number, 3)
  })
  default  = {}
  nullable = false

  validation {
    condition     = contains(["ERROR", "INFO", "TRACE"], var.pipe_logs.level)
    error_message = "pipe_logs.level must be ERROR, INFO or TRACE. Got \"${var.pipe_logs.level}\"."
  }

  validation {
    condition     = contains([0, 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, 3653], var.pipe_logs.retention_in_days)
    error_message = "pipe_logs.retention_in_days must be 0 (forever), 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288 or 3653. Got ${var.pipe_logs.retention_in_days}."
  }
}

variable "alarms" {
  description = "CloudWatch alarms, off by default. Keys: failed, partially_failed, throttled and timeout. Each fires above 0 in 5 minutes, or above your number in thresholds. disabled skips single keys."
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
    condition     = length(setsubtract(setunion(var.alarms.disabled, keys(var.alarms.thresholds)), ["failed", "partially_failed", "throttled", "timeout"])) == 0 && alltrue([for threshold in values(var.alarms.thresholds) : try(threshold >= 0, false)])
    error_message = "alarms.disabled and thresholds take these keys: failed, partially_failed, throttled, timeout. Thresholds are 0 or more. Got ${join(", ", setunion(var.alarms.disabled, keys(var.alarms.thresholds)))}."
  }
}
