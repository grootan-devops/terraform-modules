variable "application" {
  description = "First part of the name <application>-<environment>-<name>. Lowercase letters, digits and -. A change replaces the group and all its schedules."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]*$", var.application))
    error_message = "application must start with a lowercase letter or digit and have only lowercase letters, digits and -. Got \"${var.application}\"."
  }
}

variable "environment" {
  description = "Environment label: sandbox, dev, test, qa, uat, staging, preprod or prod. No default depends on it. A change replaces the group and all its schedules."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["sandbox", "dev", "test", "qa", "uat", "staging", "preprod", "prod"], var.environment)
    error_message = "environment must be sandbox, dev, test, qa, uat, staging, preprod or prod. Got \"${var.environment}\"."
  }
}

variable "name" {
  description = "Last part of the name <application>-<environment>-<name>. Lowercase letters, digits and -. A change replaces the group and all its schedules."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9-]*[a-z0-9]$", var.name))
    error_message = "name must end with a lowercase letter or digit and have only lowercase letters, digits and -. Got \"${var.name}\"."
  }

  validation {
    condition     = length("${var.application}-${var.environment}-${var.name}") <= 62
    error_message = "The name <application>-<environment>-<name> must be at most 62 characters: a schedule name has 64, and the label is added. Got ${length("${var.application}-${var.environment}-${var.name}")}."
  }
}

variable "tags" {
  description = "Additional tags of the schedule group, the role and the alarms. AWS has no tags for a single schedule. At most 46. The governance tags Application, Environment, Name and ManagedBy always win."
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

variable "encryption" {
  description = "Encryption of the input of each schedule: customer_key uses kms_key_arn, aws_key uses a key that AWS owns. AWS encrypts name, time and target always with its own key. There is no off."
  type        = string
  default     = "customer_key"
  nullable    = false

  validation {
    condition     = contains(["customer_key", "aws_key"], var.encryption)
    error_message = "encryption must be customer_key or aws_key. Got \"${var.encryption}\"."
  }
}

variable "kms_key_arn" {
  description = "ARN of your symmetric KMS key, in the same account and Region. Needed with customer_key, not allowed with aws_key."
  type        = string
  default     = null

  validation {
    condition     = var.kms_key_arn == null || can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/([0-9a-f-]{36}|mrk-[0-9a-f]{32})$", var.kms_key_arn))
    error_message = "kms_key_arn must be a KMS key ARN. Key IDs and aliases are not accepted. Got \"${coalesce(var.kms_key_arn, "null")}\"."
  }

  validation {
    condition     = (var.encryption == "customer_key") == (var.kms_key_arn != null)
    error_message = "kms_key_arn is needed exactly when encryption is customer_key. Got encryption \"${var.encryption}\" and kms_key_arn \"${coalesce(var.kms_key_arn, "null")}\"."
  }
}

variable "schedules" {
  description = "Schedules by your own label. expression is rate(5 minutes), cron(<minutes> <hours> <day> <month> <weekday> <year>) or at(yyyy-mm-ddThh:mm:ss) for one time, in timezone (UTC by default). target has type, arn and input. For type universal, universal names any AWS API call and the rights that it needs. See the README for every field."
  type = map(object({
    expression              = string
    timezone                = optional(string, "UTC")
    description             = optional(string, null)
    enabled                 = optional(bool, true)
    start_date              = optional(string, null)
    end_date                = optional(string, null)
    flexible_window_minutes = optional(number, null)
    delete_after_completion = optional(bool, false)
    retry = optional(object({
      max_age_seconds = optional(number, 86400)
      max_attempts    = optional(number, 185)
    }), {})
    dead_letter_queue = optional(object({
      arn         = string
      kms_key_arn = optional(string, null)
    }), null)
    target = object({
      type           = string
      arn            = optional(string, null)
      input          = optional(string, null)
      kms_key_arn    = optional(string, null)
      pass_role_arns = optional(list(string), [])
      universal = optional(object({
        service       = string
        action        = string
        iam_actions   = list(string)
        iam_resources = list(string)
      }), null)
      sqs     = optional(object({ message_group_id = string }), null)
      kinesis = optional(object({ partition_key = string }), null)
      event   = optional(object({ source = string, detail_type = string }), null)
      ecs = optional(object({
        task_definition_arn = string
        task_count          = optional(number, 1)
        launch_type         = optional(string, null)
        platform_version    = optional(string, null)
        capacity_providers = optional(map(object({
          weight = optional(number, 1)
          base   = optional(number, 0)
        })), {})
        network = optional(object({
          subnet_ids         = list(string)
          security_group_ids = optional(list(string), [])
          assign_public_ip   = optional(bool, false)
        }), null)
        group                 = optional(string, null)
        reference_id          = optional(string, null)
        tags                  = optional(map(string), {})
        propagate_tags        = optional(bool, false)
        managed_tags          = optional(bool, false)
        execute_command       = optional(bool, false)
        placement_constraints = optional(list(object({ type = string, expression = optional(string, null) })), [])
        placement_strategies  = optional(list(object({ type = string, field = optional(string, null) })), [])
      }), null)
      sagemaker = optional(object({ parameters = map(string) }), null)
    })
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for label, schedule in var.schedules : try(schedule.target, null) != null && can(regex("^[a-z][a-z0-9-]*$", label)) && length("${var.application}-${var.environment}-${var.name}-${label}") <= 64])
    error_message = "schedules need a target and no null, labels start with a lowercase letter and have only lowercase letters, digits and -, and <application>-<environment>-<name>-<label> is at most 64 characters. Got ${join(", ", keys(var.schedules))}."
  }

  validation {
    condition     = length([for label, schedule in var.schedules : label if !(can(regex("^rate[(][1-9][0-9]* (minute|minutes|hour|hours|day|days)[)]$", schedule.expression)) || can(regex("^cron[(][0-9,*/-]+ [0-9,*/-]+ ([?] [0-9A-Za-z,*/-]+ [0-9A-Za-z,*/#-]+|[0-9A-Za-z,*/-]+ [0-9A-Za-z,*/-]+ [?]) [0-9,*/-]+[)]$", schedule.expression)) || (can(regex("^at[(][0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}[)]$", schedule.expression)) && can(timeadd("${trimsuffix(trimprefix(schedule.expression, "at("), ")")}Z", "0s"))))]) == 0
    error_message = "schedules[*].expression must be rate(<number> minutes), hours or days, cron() with 6 fields and ? for either day or weekday, or at(yyyy-mm-ddThh:mm:ss) without a time zone. Wrong schedules: ${join(", ", [for label, schedule in var.schedules : label if !(can(regex("^rate[(][1-9][0-9]* (minute|minutes|hour|hours|day|days)[)]$", schedule.expression)) || can(regex("^cron[(][0-9,*/-]+ [0-9,*/-]+ ([?] [0-9A-Za-z,*/-]+ [0-9A-Za-z,*/#-]+|[0-9A-Za-z,*/-]+ [0-9A-Za-z,*/-]+ [?]) [0-9,*/-]+[)]$", schedule.expression)) || (can(regex("^at[(][0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}[)]$", schedule.expression)) && can(timeadd("${trimsuffix(trimprefix(schedule.expression, "at("), ")")}Z", "0s"))))])}."
  }

  validation {
    condition     = length([for label, schedule in var.schedules : label if !(can(regex("^[A-Za-z0-9_+/-]{1,50}$", schedule.timezone)))]) == 0
    error_message = "schedules[*].timezone must be a name of the IANA database, such as Europe/Berlin. Wrong schedules: ${join(", ", [for label, schedule in var.schedules : label if !(can(regex("^[A-Za-z0-9_+/-]{1,50}$", schedule.timezone)))])}."
  }

  validation {
    condition     = length([for label, schedule in var.schedules : label if !(length(coalesce(try(schedule.description, null), "-")) <= 512)]) == 0
    error_message = "schedules[*].description must be at most 512 characters. Wrong schedules: ${join(", ", [for label, schedule in var.schedules : label if !(length(coalesce(try(schedule.description, null), "-")) <= 512)])}."
  }

  validation {
    condition     = length([for label, schedule in var.schedules : label if !(alltrue([for date in [try(schedule.start_date, null), try(schedule.end_date, null)] : date == null || can(timeadd(date, "0s"))]) && (try(schedule.start_date, null) == null || try(schedule.end_date, null) == null || try(timecmp(schedule.start_date, schedule.end_date) < 0, false)))]) == 0
    error_message = "schedules[*].start_date and end_date must look like 2027-01-31T08:00:00Z, and start_date must be before end_date. Wrong schedules: ${join(", ", [for label, schedule in var.schedules : label if !(alltrue([for date in [try(schedule.start_date, null), try(schedule.end_date, null)] : date == null || can(timeadd(date, "0s"))]) && (try(schedule.start_date, null) == null || try(schedule.end_date, null) == null || try(timecmp(schedule.start_date, schedule.end_date) < 0, false)))])}."
  }

  validation {
    condition     = length([for label, schedule in var.schedules : label if !(!can(regex("^at[(]", schedule.expression)) || (try(schedule.start_date, null) == null && try(schedule.end_date, null) == null))]) == 0
    error_message = "schedules[*].start_date and end_date do nothing for at(): AWS ignores them. Wrong schedules: ${join(", ", [for label, schedule in var.schedules : label if !(!can(regex("^at[(]", schedule.expression)) || (try(schedule.start_date, null) == null && try(schedule.end_date, null) == null))])}."
  }

  validation {
    condition     = length([for label, schedule in var.schedules : label if !(try(schedule.flexible_window_minutes, null) == null || try(schedule.flexible_window_minutes >= 1 && schedule.flexible_window_minutes <= 1440 && floor(schedule.flexible_window_minutes) == schedule.flexible_window_minutes, false))]) == 0
    error_message = "schedules[*].flexible_window_minutes must be a whole number from 1 to 1440, or null for no window. Wrong schedules: ${join(", ", [for label, schedule in var.schedules : label if !(try(schedule.flexible_window_minutes, null) == null || try(schedule.flexible_window_minutes >= 1 && schedule.flexible_window_minutes <= 1440 && floor(schedule.flexible_window_minutes) == schedule.flexible_window_minutes, false))])}."
  }

  validation {
    condition     = length([for label, schedule in var.schedules : label if !(!try(schedule.delete_after_completion, false) || can(regex("^at[(]", schedule.expression)) || try(schedule.end_date, null) != null)]) == 0
    error_message = "schedules[*].delete_after_completion needs at() or an end_date: without an end AWS never deletes the schedule. Wrong schedules: ${join(", ", [for label, schedule in var.schedules : label if !(!try(schedule.delete_after_completion, false) || can(regex("^at[(]", schedule.expression)) || try(schedule.end_date, null) != null)])}."
  }

  validation {
    condition     = length([for label, schedule in var.schedules : label if !(try(schedule.retry.max_age_seconds >= 60 && schedule.retry.max_age_seconds <= 86400 && floor(schedule.retry.max_age_seconds) == schedule.retry.max_age_seconds && schedule.retry.max_attempts >= 0 && schedule.retry.max_attempts <= 185 && floor(schedule.retry.max_attempts) == schedule.retry.max_attempts, schedule == null))]) == 0
    error_message = "schedules[*].retry takes max_age_seconds from 60 to 86400 and max_attempts from 0 to 185, as whole numbers. Wrong schedules: ${join(", ", [for label, schedule in var.schedules : label if !(try(schedule.retry.max_age_seconds >= 60 && schedule.retry.max_age_seconds <= 86400 && floor(schedule.retry.max_age_seconds) == schedule.retry.max_age_seconds && schedule.retry.max_attempts >= 0 && schedule.retry.max_attempts <= 185 && floor(schedule.retry.max_attempts) == schedule.retry.max_attempts, schedule == null))])}."
  }

  validation {
    condition     = length([for label, schedule in var.schedules : label if !(try(schedule.dead_letter_queue, null) == null || (can(regex("^arn:aws[a-z-]*:sqs:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,80}$", schedule.dead_letter_queue.arn)) && (try(schedule.dead_letter_queue.kms_key_arn, null) == null || can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/([0-9a-f-]{36}|mrk-[0-9a-f]{32})$", schedule.dead_letter_queue.kms_key_arn)))))]) == 0
    error_message = "schedules[*].dead_letter_queue needs the ARN of a standard SQS queue, not FIFO, and kms_key_arn must be the ARN of its KMS key. Wrong schedules: ${join(", ", [for label, schedule in var.schedules : label if !(try(schedule.dead_letter_queue, null) == null || (can(regex("^arn:aws[a-z-]*:sqs:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,80}$", schedule.dead_letter_queue.arn)) && (try(schedule.dead_letter_queue.kms_key_arn, null) == null || can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/([0-9a-f-]{36}|mrk-[0-9a-f]{32})$", schedule.dead_letter_queue.kms_key_arn)))))])}."
  }

  validation {
    condition     = length([for label, schedule in var.schedules : label if !(try(contains(keys(local.target_types), schedule.target.type), schedule == null))]) == 0
    error_message = "schedules[*].target.type must be one of ${join(", ", keys(local.target_types))}. Wrong schedules: ${join(", ", [for label, schedule in var.schedules : label if !(try(contains(keys(local.target_types), schedule.target.type), schedule == null))])}."
  }

  validation {
    condition     = length([for label, schedule in var.schedules : label if !(try(schedule.target.type == "universal" ? schedule.target.arn == null && schedule.target.universal != null : schedule.target.arn != null && schedule.target.universal == null, true))]) == 0
    error_message = "schedules[*].target needs arn, or for type universal the settings in universal and no arn. Wrong schedules: ${join(", ", [for label, schedule in var.schedules : label if !(try(schedule.target.type == "universal" ? schedule.target.arn == null && schedule.target.universal != null : schedule.target.arn != null && schedule.target.universal == null, true))])}."
  }

  validation {
    condition     = length([for label, schedule in var.schedules : label if !(try(schedule.target.type == "universal", false) || try(schedule.target.arn, null) == null || can(regex("^arn:aws[a-z-]*:${local.target_types[schedule.target.type].arn}$", schedule.target.arn)))]) == 0
    error_message = "schedules[*].target.arn does not fit to the type. The README shows the ARN of each type. A new Custom Event Bus and a FIFO topic are not possible here. Wrong schedules: ${join(", ", [for label, schedule in var.schedules : label if !(try(schedule.target.type == "universal", false) || try(schedule.target.arn, null) == null || can(regex("^arn:aws[a-z-]*:${local.target_types[schedule.target.type].arn}$", schedule.target.arn)))])}."
  }

  validation {
    condition     = length([for label, schedule in var.schedules : label if !(try(schedule.target.input, null) == null || (try(length(schedule.target.input) >= 1 && length(schedule.target.input) <= 262144, false) && (!contains(["event-bus", "lambda", "step-functions", "universal"], try(schedule.target.type, "-")) || can(jsondecode(schedule.target.input)))))]) == 0
    error_message = "schedules[*].target.input must have 1 to 262144 characters, and be JSON for event-bus, lambda, step-functions and universal. Wrong schedules: ${join(", ", [for label, schedule in var.schedules : label if !(try(schedule.target.input, null) == null || (try(length(schedule.target.input) >= 1 && length(schedule.target.input) <= 262144, false) && (!contains(["event-bus", "lambda", "step-functions", "universal"], try(schedule.target.type, "-")) || can(jsondecode(schedule.target.input)))))])}."
  }

  validation {
    condition     = length([for label, schedule in var.schedules : label if !(try(schedule.target.universal, null) == null || (can(regex("^[a-z0-9]+$", schedule.target.universal.service)) && can(regex("^[a-z][A-Za-z0-9]*$", schedule.target.universal.action)) && !can(regex("^(get|describe|list|poll|receive|search|scan|query|select|read|lookup|discover|validate|batchGet|batchDescribe|batchRead|transactGet|adminGet|adminList|retrieve|invokeModel|generateQuery|countTokens)([A-Z]|$)", schedule.target.universal.action))))]) == 0
    error_message = "schedules[*].target.universal needs service as the AWS SDK writes it, such as sfn or rds, and action with a small first letter, such as stopDBInstance. AWS does not accept calls that only read, such as get, list and describe. Wrong schedules: ${join(", ", [for label, schedule in var.schedules : label if !(try(schedule.target.universal, null) == null || (can(regex("^[a-z0-9]+$", schedule.target.universal.service)) && can(regex("^[a-z][A-Za-z0-9]*$", schedule.target.universal.action)) && !can(regex("^(get|describe|list|poll|receive|search|scan|query|select|read|lookup|discover|validate|batchGet|batchDescribe|batchRead|transactGet|adminGet|adminList|retrieve|invokeModel|generateQuery|countTokens)([A-Z]|$)", schedule.target.universal.action))))])}."
  }

  validation {
    condition     = length([for label, schedule in var.schedules : label if !(try(schedule.target.universal, null) == null || try(length(schedule.target.universal.iam_actions) > 0 && alltrue([for action in schedule.target.universal.iam_actions : can(regex("^[a-z0-9-]+:[A-Za-z0-9]+$", action))]) && length(schedule.target.universal.iam_resources) > 0 && alltrue([for arn in schedule.target.universal.iam_resources : arn == "*" || can(regex("^arn:aws[a-z-]*:", arn))]), false))]) == 0
    error_message = "schedules[*].target.universal needs the rights for the call: iam_actions such as rds:StopDBInstance, without *, and iam_resources as ARNs, or * only when the action knows no resource. Wrong schedules: ${join(", ", [for label, schedule in var.schedules : label if !(try(schedule.target.universal, null) == null || try(length(schedule.target.universal.iam_actions) > 0 && alltrue([for action in schedule.target.universal.iam_actions : can(regex("^[a-z0-9-]+:[A-Za-z0-9]+$", action))]) && length(schedule.target.universal.iam_resources) > 0 && alltrue([for arn in schedule.target.universal.iam_resources : arn == "*" || can(regex("^arn:aws[a-z-]*:", arn))]), false))])}."
  }

  validation {
    condition     = length([for label, schedule in var.schedules : label if !(try(schedule.target.kms_key_arn, null) == null || (can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/([0-9a-f-]{36}|mrk-[0-9a-f]{32})$", schedule.target.kms_key_arn)) && try(contains(["kinesis", "sns", "sqs"], schedule.target.type), false)))]) == 0
    error_message = "schedules[*].target.kms_key_arn must be the ARN of the KMS key of the queue, topic or stream, and is only for sqs, sns and kinesis. Wrong schedules: ${join(", ", [for label, schedule in var.schedules : label if !(try(schedule.target.kms_key_arn, null) == null || (can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/([0-9a-f-]{36}|mrk-[0-9a-f]{32})$", schedule.target.kms_key_arn)) && try(contains(["kinesis", "sns", "sqs"], schedule.target.type), false)))])}."
  }

  validation {
    condition     = length([for label, schedule in var.schedules : label if !(try(length(schedule.target.pass_role_arns) == 0 || (contains(["ecs", "universal"], schedule.target.type) && alltrue([for arn in schedule.target.pass_role_arns : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/[A-Za-z0-9+=,.@_/-]+$", arn))])), true))]) == 0
    error_message = "schedules[*].target.pass_role_arns must be ARNs of IAM roles, and is only for ecs (the roles of the task) and universal. Wrong schedules: ${join(", ", [for label, schedule in var.schedules : label if !(try(length(schedule.target.pass_role_arns) == 0 || (contains(["ecs", "universal"], schedule.target.type) && alltrue([for arn in schedule.target.pass_role_arns : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/[A-Za-z0-9+=,.@_/-]+$", arn))])), true))])}."
  }

  validation {
    condition     = length([for label, schedule in var.schedules : label if !(alltrue([for type, setting in { sqs = "sqs", kinesis = "kinesis", event-bus = "event", ecs = "ecs", sagemaker-pipeline = "sagemaker" } : try(schedule.target[setting], null) == null || try(schedule.target.type == type, true)]))]) == 0
    error_message = "schedules[*].target takes only the settings of its own type: sqs, kinesis, event (event-bus), ecs and sagemaker (sagemaker-pipeline). Wrong schedules: ${join(", ", [for label, schedule in var.schedules : label if !(alltrue([for type, setting in { sqs = "sqs", kinesis = "kinesis", event-bus = "event", ecs = "ecs", sagemaker-pipeline = "sagemaker" } : try(schedule.target[setting], null) == null || try(schedule.target.type == type, true)]))])}."
  }

  validation {
    condition     = length([for label, schedule in var.schedules : label if !(try(schedule.target.type, "-") != "ecs" || try(schedule.target.ecs, null) != null)]) == 0
    error_message = "schedules[*].target of type ecs needs ecs. Wrong schedules: ${join(", ", [for label, schedule in var.schedules : label if !(try(schedule.target.type, "-") != "ecs" || try(schedule.target.ecs, null) != null)])}."
  }

  validation {
    condition     = length([for label, schedule in var.schedules : label if !(try(schedule.target.type, "-") != "kinesis" || can(regex("^.{1,256}$", schedule.target.kinesis.partition_key)))]) == 0
    error_message = "schedules[*].target of type kinesis needs kinesis = { partition_key } with 1 to 256 characters. Wrong schedules: ${join(", ", [for label, schedule in var.schedules : label if !(try(schedule.target.type, "-") != "kinesis" || can(regex("^.{1,256}$", schedule.target.kinesis.partition_key)))])}."
  }

  validation {
    condition     = length([for label, schedule in var.schedules : label if !(try(schedule.target.type, "-") != "event-bus" || (can(regex("^[A-Za-z0-9/._-]{1,256}$", schedule.target.event.source)) && !startswith(schedule.target.event.source, "aws.") && can(regex("^.{1,128}$", schedule.target.event.detail_type))))]) == 0
    error_message = "schedules[*].target of type event-bus needs event = { source, detail_type }. source has at most 256 characters and must not start with aws., detail_type at most 128. Wrong schedules: ${join(", ", [for label, schedule in var.schedules : label if !(try(schedule.target.type, "-") != "event-bus" || (can(regex("^[A-Za-z0-9/._-]{1,256}$", schedule.target.event.source)) && !startswith(schedule.target.event.source, "aws.") && can(regex("^.{1,128}$", schedule.target.event.detail_type))))])}."
  }

  validation {
    condition     = length([for label, schedule in var.schedules : label if !(try(schedule.target.sqs, null) == null ? !endswith(try(coalesce(schedule.target.arn, "-"), "-"), ".fifo") : can(regex("^[^ ]{1,128}$", schedule.target.sqs.message_group_id)))]) == 0
    error_message = "schedules[*].target.sqs.message_group_id has 1 to 128 characters, and a FIFO queue needs it. Wrong schedules: ${join(", ", [for label, schedule in var.schedules : label if !(try(schedule.target.sqs, null) == null ? !endswith(try(coalesce(schedule.target.arn, "-"), "-"), ".fifo") : can(regex("^[^ ]{1,128}$", schedule.target.sqs.message_group_id)))])}."
  }

  validation {
    condition     = length([for label, schedule in var.schedules : label if !(try(schedule.target.ecs, null) == null || try(can(regex("^arn:aws[a-z-]*:ecs:[a-z0-9-]+:[0-9]{12}:task-definition/[A-Za-z0-9_-]{1,255}(:[0-9]+)?$", schedule.target.ecs.task_definition_arn)) && schedule.target.ecs.task_count >= 1 && schedule.target.ecs.task_count <= 10 && length(coalesce(schedule.target.ecs.reference_id, "-")) <= 1024 && floor(schedule.target.ecs.task_count) == schedule.target.ecs.task_count && length(coalesce(schedule.target.ecs.group, "-")) <= 255, false))]) == 0
    error_message = "schedules[*].target.ecs needs the ARN of a task definition, with or without a revision, a whole task_count from 1 to 10, a group of at most 255 and a reference_id of at most 1024 characters. Wrong schedules: ${join(", ", [for label, schedule in var.schedules : label if !(try(schedule.target.ecs, null) == null || try(can(regex("^arn:aws[a-z-]*:ecs:[a-z0-9-]+:[0-9]{12}:task-definition/[A-Za-z0-9_-]{1,255}(:[0-9]+)?$", schedule.target.ecs.task_definition_arn)) && schedule.target.ecs.task_count >= 1 && schedule.target.ecs.task_count <= 10 && length(coalesce(schedule.target.ecs.reference_id, "-")) <= 1024 && floor(schedule.target.ecs.task_count) == schedule.target.ecs.task_count && length(coalesce(schedule.target.ecs.group, "-")) <= 255, false))])}."
  }

  validation {
    condition     = length([for label, schedule in var.schedules : label if !(try(schedule.target.ecs, null) == null || try((schedule.target.ecs.launch_type == null || contains(["EC2", "EXTERNAL", "FARGATE"], coalesce(schedule.target.ecs.launch_type, "-"))) && (schedule.target.ecs.launch_type == null || length(schedule.target.ecs.capacity_providers) == 0) && (schedule.target.ecs.launch_type != "FARGATE" || schedule.target.ecs.network != null) && length(schedule.target.ecs.capacity_providers) <= 6 && alltrue([for provider in values(schedule.target.ecs.capacity_providers) : provider.weight >= 0 && provider.weight <= 1000 && provider.base >= 0 && provider.base <= 100000]) && length([for provider in values(schedule.target.ecs.capacity_providers) : provider if provider.base > 0]) <= 1, false))]) == 0
    error_message = "schedules[*].target.ecs takes launch_type EC2, EXTERNAL or FARGATE, or at most 6 capacity_providers with weight 0 to 1000 and base 0 to 100000 for one of them, not both. FARGATE needs network. Wrong schedules: ${join(", ", [for label, schedule in var.schedules : label if !(try(schedule.target.ecs, null) == null || try((schedule.target.ecs.launch_type == null || contains(["EC2", "EXTERNAL", "FARGATE"], coalesce(schedule.target.ecs.launch_type, "-"))) && (schedule.target.ecs.launch_type == null || length(schedule.target.ecs.capacity_providers) == 0) && (schedule.target.ecs.launch_type != "FARGATE" || schedule.target.ecs.network != null) && length(schedule.target.ecs.capacity_providers) <= 6 && alltrue([for provider in values(schedule.target.ecs.capacity_providers) : provider.weight >= 0 && provider.weight <= 1000 && provider.base >= 0 && provider.base <= 100000]) && length([for provider in values(schedule.target.ecs.capacity_providers) : provider if provider.base > 0]) <= 1, false))])}."
  }

  validation {
    condition     = length([for label, schedule in var.schedules : label if !(try(schedule.target.ecs.network, null) == null || try(length(schedule.target.ecs.network.subnet_ids) >= 1 && length(schedule.target.ecs.network.subnet_ids) <= 16 && length(schedule.target.ecs.network.security_group_ids) <= 5 && (!schedule.target.ecs.network.assign_public_ip || schedule.target.ecs.launch_type == "FARGATE"), false))]) == 0
    error_message = "schedules[*].target.ecs.network needs 1 to 16 subnet_ids and at most 5 security_group_ids. assign_public_ip works only with launch_type FARGATE. Wrong schedules: ${join(", ", [for label, schedule in var.schedules : label if !(try(schedule.target.ecs.network, null) == null || try(length(schedule.target.ecs.network.subnet_ids) >= 1 && length(schedule.target.ecs.network.subnet_ids) <= 16 && length(schedule.target.ecs.network.security_group_ids) <= 5 && (!schedule.target.ecs.network.assign_public_ip || schedule.target.ecs.launch_type == "FARGATE"), false))])}."
  }

  validation {
    condition     = length([for label, schedule in var.schedules : label if !(try(schedule.target.ecs, null) == null || try((schedule.target.ecs.platform_version == null || (can(regex("^(LATEST|[0-9]+[.][0-9]+[.][0-9]+)$", schedule.target.ecs.platform_version)) && schedule.target.ecs.launch_type == "FARGATE")) && length(schedule.target.ecs.placement_constraints) <= 10 && length(schedule.target.ecs.placement_strategies) <= 5 && alltrue([for constraint in schedule.target.ecs.placement_constraints : constraint.type == "memberOf" ? constraint.expression != null : constraint.type == "distinctInstance" && constraint.expression == null]) && alltrue([for strategy in schedule.target.ecs.placement_strategies : strategy.type == "random" ? strategy.field == null : contains(["binpack", "spread"], strategy.type) && strategy.field != null]) && (schedule.target.ecs.launch_type != "FARGATE" || length(schedule.target.ecs.placement_constraints) + length(schedule.target.ecs.placement_strategies) == 0), false))]) == 0
    error_message = "schedules[*].target.ecs takes platform_version such as 1.4.0 only with FARGATE. placement_constraints (at most 10: distinctInstance, or memberOf with expression) and placement_strategies (at most 5: random, or binpack and spread with field) do not work with FARGATE. Wrong schedules: ${join(", ", [for label, schedule in var.schedules : label if !(try(schedule.target.ecs, null) == null || try((schedule.target.ecs.platform_version == null || (can(regex("^(LATEST|[0-9]+[.][0-9]+[.][0-9]+)$", schedule.target.ecs.platform_version)) && schedule.target.ecs.launch_type == "FARGATE")) && length(schedule.target.ecs.placement_constraints) <= 10 && length(schedule.target.ecs.placement_strategies) <= 5 && alltrue([for constraint in schedule.target.ecs.placement_constraints : constraint.type == "memberOf" ? constraint.expression != null : constraint.type == "distinctInstance" && constraint.expression == null]) && alltrue([for strategy in schedule.target.ecs.placement_strategies : strategy.type == "random" ? strategy.field == null : contains(["binpack", "spread"], strategy.type) && strategy.field != null]) && (schedule.target.ecs.launch_type != "FARGATE" || length(schedule.target.ecs.placement_constraints) + length(schedule.target.ecs.placement_strategies) == 0), false))])}."
  }

  validation {
    condition     = length([for label, schedule in var.schedules : label if !(try(schedule.target.sagemaker, null) == null || try(length(schedule.target.sagemaker.parameters) <= 200 && alltrue([for name, value in schedule.target.sagemaker.parameters : can(regex("^[A-Za-z0-9](-*[A-Za-z0-9])*$", name)) && length(name) <= 256 && length(value) <= 1024]), false))]) == 0
    error_message = "schedules[*].target.sagemaker.parameters take at most 200 names of letters, digits and -, with values of at most 1024 characters. Wrong schedules: ${join(", ", [for label, schedule in var.schedules : label if !(try(schedule.target.sagemaker, null) == null || try(length(schedule.target.sagemaker.parameters) <= 200 && alltrue([for name, value in schedule.target.sagemaker.parameters : can(regex("^[A-Za-z0-9](-*[A-Za-z0-9])*$", name)) && length(name) <= 256 && length(value) <= 1024]), false))])}."
  }
}

variable "role" {
  description = "Your own role for all schedules, as { arn }. It must trust scheduler.amazonaws.com. By default the module makes one with rights only for the targets, the dead-letter queues and your key."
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

variable "alarms" {
  description = "CloudWatch alarms for the whole group, off by default. Keys: dropped_invocations, target_errors, throttled_invocations, and with a dead_letter_queue also dead_letter_messages and lost_runs. disabled skips single keys. thresholds are counts in 5 minutes, 0 by default, and an alarm starts above them."
  type = object({
    create        = optional(bool, false)
    sns_topic_arn = optional(string, null)
    disabled      = optional(set(string), [])
    thresholds    = optional(map(number), {})
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.alarms.sns_topic_arn == null || can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}$", var.alarms.sns_topic_arn))
    error_message = "alarms.sns_topic_arn must be null or the ARN of a standard SNS topic. Got \"${coalesce(var.alarms.sns_topic_arn, "null")}\"."
  }

  validation {
    condition     = length(setsubtract(try(setunion(var.alarms.disabled, keys(var.alarms.thresholds)), []), ["dead_letter_messages", "dropped_invocations", "lost_runs", "target_errors", "throttled_invocations"])) == 0
    error_message = "alarms.disabled and thresholds take dead_letter_messages, dropped_invocations, lost_runs, target_errors and throttled_invocations. Got ${join(", ", try(setunion(var.alarms.disabled, keys(var.alarms.thresholds)), []))}."
  }

  validation {
    condition     = alltrue([for threshold in values(try(coalesce(var.alarms.thresholds, {}), {})) : try(threshold >= 0, false)])
    error_message = "alarms.thresholds must be 0 or more. Got ${jsonencode(var.alarms.thresholds)}."
  }
}
