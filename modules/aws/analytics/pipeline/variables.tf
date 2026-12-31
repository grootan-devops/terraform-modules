variable "application" {
  description = "First part of the name <application>-<environment>-<name>. Lowercase letters, digits and -. A change replaces the pipeline, and its history is lost."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]*$", var.application))
    error_message = "application must start with a lowercase letter or digit and have only lowercase letters, digits and -. Got \"${var.application}\"."
  }
}

variable "environment" {
  description = "Environment label: sandbox, dev, test, qa, uat, staging, preprod or prod. No default depends on it. A change replaces the pipeline, and its history is lost."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["sandbox", "dev", "test", "qa", "uat", "staging", "preprod", "prod"], var.environment)
    error_message = "environment must be sandbox, dev, test, qa, uat, staging, preprod or prod. Got \"${var.environment}\"."
  }
}

variable "name" {
  description = "Last part of the name <application>-<environment>-<name>. Lowercase letters, digits and -. A change replaces the pipeline, and its history is lost."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9-]*[a-z0-9]$", var.name))
    error_message = "name must end with a lowercase letter or digit and have only lowercase letters, digits and -. Got \"${var.name}\"."
  }

  validation {
    condition     = length("${var.application}-${var.environment}-${var.name}") <= 45
    error_message = "The name <application>-<environment>-<name> must be at most 45 characters, so that the names of the triggers and roles fit. Got ${length("${var.application}-${var.environment}-${var.name}")}."
  }
}

variable "tags" {
  description = "Additional tags of all resources. At most 46. The governance tags Application, Environment, Name and ManagedBy always win."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(var.tags) <= 46
    error_message = "tags must have at most 46 entries (AWS takes 50 tags and the 4 governance tags use the rest). Got ${length(var.tags)}."
  }

  validation {
    condition     = alltrue([for key, value in var.tags : can(regex("^[a-zA-Z0-9 +=._:/@-]{1,128}$", key)) && can(regex("^[a-zA-Z0-9 +=._:/@-]{0,256}$", value))])
    error_message = "tags keys must be 1 to 128 and values 0 to 256 letters, digits, spaces and + = . _ : / @ -. Invalid keys: ${join(", ", [for key, value in var.tags : key if !(can(regex("^[a-zA-Z0-9 +=._:/@-]{1,128}$", key)) && can(regex("^[a-zA-Z0-9 +=._:/@-]{0,256}$", value)))])}."
  }

  validation {
    condition     = alltrue([for key in keys(var.tags) : !startswith(lower(key), "aws:")])
    error_message = "tags keys must not start with aws: in any case (reserved by AWS). Invalid: ${join(", ", [for key in keys(var.tags) : key if startswith(lower(key), "aws:")])}."
  }
}

variable "stages" {
  description = "The pipeline: stages run one after the other, and the steps of one stage run at the same time. run_on is success (default) or failure: failure stages come last, and run only when a stage before failed. Each step, by label, has exactly one block: lambda, glue_job, glue_crawler, athena, redshift, batch, ecs, pipeline, http, sns, sqs, event, approval, wait or aws_api. Every step also takes when, for_each, output, retries (0), retry_wait_seconds (30), timeout_minutes (120, approval and pipeline 1440) and on_failure: stop (default) or continue. Text between {% and %} is an expression over $input and $results. See the README for the fields of each block."
  type = list(object({
    name   = string
    run_on = optional(string, "success")
    steps = map(object({
      lambda = optional(object({
        arn     = string
        payload = optional(string, null)
      }), null)

      glue_job = optional(object({
        name      = string
        arguments = optional(map(string), {})
      }), null)

      glue_crawler = optional(object({ name = string }), null)

      athena = optional(object({
        query       = optional(string, null)
        saved_query = optional(string, null)
        workgroup   = optional(string, null)
        database    = optional(string, null)
        catalog     = optional(string, null)
        parameters  = optional(list(string), [])
      }), null)

      redshift = optional(object({
        sql       = string
        database  = string
        workgroup = optional(object({ name = string, arn = string }), null)
        cluster   = optional(object({ name = string, arn = string }), null)
        secret    = optional(object({ arn = string }), null)
      }), null)

      batch = optional(object({
        job_queue_arn      = string
        job_definition_arn = string
        command            = optional(list(string), [])
        environment        = optional(map(string), {})
        parameters         = optional(map(string), {})
        array_size         = optional(number, null)
      }), null)

      ecs = optional(object({
        cluster_arn         = string
        task_definition_arn = string
        role_arns           = optional(list(string), [])
        subnet_ids          = list(string)
        security_group_ids  = list(string)
        container           = optional(string, null)
        command             = optional(list(string), [])
        environment         = optional(map(string), {})
        spot                = optional(bool, false)
      }), null)

      pipeline = optional(object({
        arn   = string
        input = optional(string, "{}")
      }), null)

      http = optional(object({
        url            = string
        connection_arn = string
        method         = optional(string, "GET")
        headers        = optional(map(string), {})
        query          = optional(map(string), {})
        body           = optional(string, null)
        allowed_url    = optional(string, null)
      }), null)

      sns = optional(object({
        topic_arn = string
        message   = string
        subject   = optional(string, null)
      }), null)

      sqs = optional(object({
        queue_arn        = string
        message          = string
        message_group_id = optional(string, null)
      }), null)

      event = optional(object({
        bus_arn     = string
        source      = string
        detail_type = string
        detail      = optional(string, "{}")
      }), null)

      approval = optional(object({
        topic_arn = string
        message   = string
        subject   = optional(string, "Approval needed")
      }), null)

      wait = optional(object({ seconds = number }), null)

      aws_api = optional(object({
        service         = string
        action          = string
        arguments       = optional(string, "{}")
        wait_for_result = optional(bool, false)
        statements = map(object({
          actions    = list(string)
          resources  = list(string)
          conditions = optional(list(object({ test = string, variable = string, values = list(string) })), [])
        }))
      }), null)

      when               = optional(string, null)
      for_each           = optional(object({ items = string, max_parallel = optional(number, 10) }), null)
      output             = optional(string, null)
      retries            = optional(number, 0)
      retry_wait_seconds = optional(number, 30)
      timeout_minutes    = optional(number, null)
      on_failure         = optional(string, "stop")
    }))
  }))
  nullable = false

  validation {
    condition     = length([for stage in var.stages : stage if stage.run_on == "success"]) > 0 && alltrue([for stage in var.stages : contains(["success", "failure"], stage.run_on) && length(stage.steps) >= 1 && length(stage.steps) <= 40])
    error_message = "stages needs at least one stage with run_on success, each with 1 to 40 steps, and run_on must be success or failure. Got ${jsonencode({ for stage in var.stages : stage.name => { run_on = stage.run_on, steps = length(stage.steps) }... })}."
  }

  validation {
    condition     = length(distinct([for stage in var.stages : stage.name])) == length(var.stages) && alltrue(flatten([for stage in var.stages : [for name in concat([stage.name], keys(stage.steps)) : can(regex("^[a-z][a-z0-9_]{0,29}$", name))]]))
    error_message = "Names of stages must be different, and names of stages and steps are 1 to 30 lowercase letters, digits and _, starting with a letter, so that $results.<stage>.<step> works. Got ${jsonencode([for stage in var.stages : { (stage.name) = keys(stage.steps) }])}."
  }

  validation {
    condition     = join(",", [for stage in var.stages : stage.run_on]) == join(",", concat([for stage in var.stages : stage.run_on if stage.run_on != "failure"], [for stage in var.stages : stage.run_on if stage.run_on == "failure"]))
    error_message = "Stages with run_on failure must come after all others. Got ${join(", ", [for stage in var.stages : "${stage.name} = ${stage.run_on}"])}."
  }

  validation {
    condition     = alltrue(flatten([for stage in var.stages : [for step in values(stage.steps) : length([for kind in local.kinds : kind if step[kind] != null]) == 1]]))
    error_message = "Each step needs exactly one of ${join(", ", local.kinds)}. Wrong steps: ${join(", ", flatten([for stage in var.stages : [for label, step in stage.steps : "${stage.name}/${label}" if length([for kind in local.kinds : kind if step[kind] != null]) != 1]]))}."
  }

  validation {
    condition     = alltrue(flatten([for stage in var.stages : [for step in values(stage.steps) : contains(["stop", "continue"], step.on_failure) && step.retries >= 0 && step.retries <= 99 && floor(step.retries) == step.retries && step.retry_wait_seconds >= 1 && step.retry_wait_seconds <= 86400 && (step.timeout_minutes == null ? true : step.timeout_minutes >= 1 && step.timeout_minutes <= 525600)]]))
    error_message = "Steps: on_failure must be stop or continue, retries a whole number from 0 to 99, retry_wait_seconds 1 to 86400, and timeout_minutes 1 to 525600."
  }

  validation {
    condition     = alltrue(flatten([for stage in var.stages : [for step in values(stage.steps) : [for text in [step.when, step.output] : text == null ? true : can(regex("^\\{%.*%\\}$", replace(text, "\n", " ")))]]]))
    error_message = "when and output of a step must be an expression such as {% $results.extract.count.files > 0 %}, that starts with {% and ends with %}."
  }

  validation {
    condition     = alltrue(flatten([for stage in var.stages : [for step in values(stage.steps) : step.for_each == null ? true : (can(regex("^\\{%.*%\\}$", replace(step.for_each.items, "\n", " "))) || can(tolist(jsondecode(step.for_each.items)))) && step.for_each.max_parallel >= 1 && step.for_each.max_parallel <= 40]]))
    error_message = "for_each.items must be an expression {% ... %} that gives a list, or a list as JSON from jsonencode([...]), and max_parallel 1 to 40."
  }

  validation {
    condition     = alltrue(flatten([for stage in var.stages : [for step in values(stage.steps) : [for text in [try(step.lambda.payload, null), try(step.pipeline.input, null), try(step.http.body, null), try(step.event.detail, null), try(step.aws_api.arguments, null)] : text == null ? true : can(jsondecode(text))]]]))
    error_message = "payload, input, body, detail and arguments of a step must be JSON, from jsonencode({ ... })."
  }

  validation {
    condition     = alltrue(flatten([for stage in var.stages : [for step in values(stage.steps) : step.wait == null ? true : step.wait.seconds >= 1 && step.wait.seconds <= 31536000 && step.retries == 0 && step.on_failure == "stop" && step.timeout_minutes == null && step.output == null]]))
    error_message = "wait.seconds must be 1 to 31536000, and a wait step takes no retries, on_failure, timeout_minutes or output."
  }

  validation {
    condition     = alltrue(flatten([for stage in var.stages : [for step in values(stage.steps) : step.lambda == null ? true : can(regex("^arn:aws[a-z-]*:lambda:[a-z0-9-]+:[0-9]{12}:function:[A-Za-z0-9_-]{1,64}(:[A-Za-z0-9_$-]{1,128})?$", step.lambda.arn))]]))
    error_message = "lambda.arn must be the ARN of a Lambda function, mostly alias_arn of compute/lambda."
  }

  validation {
    condition     = alltrue(flatten([for stage in var.stages : [for step in values(stage.steps) : [for name in compact([try(step.glue_job.name, null), try(step.glue_crawler.name, null)]) : can(regex("^[^*/:]{1,255}$", name))]]]))
    error_message = "glue_job.name and glue_crawler.name must be a name, such as job_names[\"<label>\"] of analytics/glue, not an ARN."
  }

  validation {
    condition     = alltrue(flatten([for stage in var.stages : [for step in values(stage.steps) : step.glue_job == null ? true : alltrue([for name in keys(step.glue_job.arguments) : startswith(name, "--")])]]))
    error_message = "glue_job.arguments need names that start with --, such as \"--day\"."
  }

  validation {
    condition     = alltrue(flatten([for stage in var.stages : [for step in values(stage.steps) : step.athena == null ? true : (step.athena.query == null) != (step.athena.saved_query == null) && (step.athena.saved_query == null ? true : contains(keys(var.query.saved_queries), step.athena.saved_query))]]))
    error_message = "athena needs exactly one of query, the SQL, and saved_query, a name from query.saved_queries. Known: ${jsonencode(keys(var.query.saved_queries))}."
  }

  validation {
    condition     = alltrue(flatten([for stage in var.stages : [for step in values(stage.steps) : step.athena == null ? true : step.athena.workgroup == null ? var.query.create : contains(keys(var.workgroups), step.athena.workgroup)]]))
    error_message = "athena.workgroup must be a label of workgroups. Without it the step uses the query section, which then needs query.create = true. Known: ${jsonencode(keys(var.workgroups))}."
  }

  validation {
    condition     = !(var.query.create && length(var.query.access.table_buckets) > 0 && coalesce(var.query.encryption, var.encryption) == "customer_key" && anytrue(flatten([for stage in var.stages : [for step in values(stage.steps) : step.athena != null && try(step.athena.workgroup, null) == null]])))
    error_message = "athena steps in the query section with table_buckets need query.encryption = \"aws_key\": Athena cannot write to S3 Tables when the results use your own key. The tables keep their own key."
  }

  validation {
    condition     = alltrue(flatten([for stage in var.stages : [for step in values(stage.steps) : step.redshift == null ? true : (step.redshift.workgroup == null) != (step.redshift.cluster == null) && (step.redshift.cluster == null ? true : can(regex("^arn:aws[a-z-]*:redshift:[a-z0-9-]+:[0-9]{12}:cluster:[a-z0-9-]+$", step.redshift.cluster.arn))) && (step.redshift.workgroup == null ? true : can(regex("^arn:aws[a-z-]*:redshift-serverless:[a-z0-9-]+:[0-9]{12}:workgroup/[a-z0-9-]+$", step.redshift.workgroup.arn)))]]))
    error_message = "redshift needs exactly one of workgroup and cluster, each with its name and ARN."
  }

  validation {
    condition     = alltrue(flatten([for stage in var.stages : [for step in values(stage.steps) : step.batch == null ? true : can(regex("^arn:aws[a-z-]*:batch:[a-z0-9-]+:[0-9]{12}:job-queue/[A-Za-z0-9_-]+$", step.batch.job_queue_arn)) && can(regex("^arn:aws[a-z-]*:batch:[a-z0-9-]+:[0-9]{12}:job-definition/[A-Za-z0-9_-]+(:[0-9]+)?$", step.batch.job_definition_arn)) && (step.batch.array_size == null ? true : step.batch.array_size >= 2 && step.batch.array_size <= 10000)]]))
    error_message = "batch needs the ARN of a job queue and of a job definition, and array_size is 2 to 10000."
  }

  validation {
    condition     = alltrue(flatten([for stage in var.stages : [for step in values(stage.steps) : step.ecs == null ? true : length(step.ecs.subnet_ids) > 0 && length(step.ecs.security_group_ids) > 0 && (step.ecs.container != null || length(step.ecs.command) + length(step.ecs.environment) == 0)]]))
    error_message = "ecs needs subnet_ids and security_group_ids, and command and environment need container, the name of the container that gets them."
  }

  validation {
    condition     = alltrue(flatten([for stage in var.stages : [for step in values(stage.steps) : step.pipeline == null ? true : can(regex("^arn:aws[a-z-]*:states:[a-z0-9-]+:[0-9]{12}:stateMachine:[A-Za-z0-9_-]{1,80}(:[A-Za-z0-9_.-]{1,80})?$", step.pipeline.arn))]]))
    error_message = "pipeline.arn must be the ARN of a state machine of the type STANDARD, such as arn of another analytics/pipeline."
  }

  validation {
    condition     = alltrue(flatten([for stage in var.stages : [for step in values(stage.steps) : step.http == null ? true : can(regex("^https://[^*/{]+/.*$", coalesce(step.http.allowed_url, step.http.url))) && contains(["DELETE", "GET", "HEAD", "OPTIONS", "PATCH", "POST", "PUT"], step.http.method)]]))
    error_message = "http.url must be https:// with a full host name and a path. When url is an expression, set allowed_url, such as https://api.example.com/orders/*. method is GET, POST, PUT, PATCH, DELETE, HEAD or OPTIONS."
  }

  validation {
    condition     = alltrue(flatten([for stage in var.stages : [for step in values(stage.steps) : [for arn in compact([try(step.sns.topic_arn, null), try(step.approval.topic_arn, null)]) : can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}$", arn))]]]))
    error_message = "sns.topic_arn and approval.topic_arn must be the ARN of a standard SNS topic."
  }

  validation {
    condition     = alltrue(flatten([for stage in var.stages : [for step in values(stage.steps) : step.sqs == null ? true : can(regex("^arn:aws[a-z-]*:sqs:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,80}(\\.fifo)?$", step.sqs.queue_arn)) && endswith(step.sqs.queue_arn, ".fifo") == (step.sqs.message_group_id != null)]]))
    error_message = "sqs.queue_arn must be the ARN of an SQS queue, and message_group_id is needed for a FIFO queue and only there."
  }

  validation {
    condition     = alltrue(flatten([for stage in var.stages : [for step in values(stage.steps) : step.event == null ? true : can(regex("^arn:aws[a-z-]*:events:[a-z0-9-]+:[0-9]{12}:event-bus/.+$", step.event.bus_arn)) && !startswith(step.event.source, "aws.")]]))
    error_message = "event.bus_arn must be the ARN of an event bus, and source must not start with aws."
  }

  validation {
    condition     = alltrue(flatten([for stage in var.stages : [for step in values(stage.steps) : step.aws_api == null ? true : can(regex("^[a-z0-9-]+$", step.aws_api.service)) && can(regex("^[a-z][A-Za-z0-9]+$", step.aws_api.action)) && length(step.aws_api.statements) > 0]]))
    error_message = "aws_api needs service in lowercase, such as emrserverless, action that starts with a lowercase letter, such as startJobRun, and statements with the rights for it."
  }
}

variable "triggers" {
  description = "What starts the pipeline, by label. Exactly one of schedule (expression, timezone UTC, flexible_window_minutes), s3 (a new file: bucket, prefix, suffix), event (pattern as JSON), pipeline (another one ended: arn, statuses SUCCEEDED), queue (an SQS queue: arn, batch_size 1, filters, kms_key) and stream (DynamoDB or Kinesis: arn, batch_size 100, starting_position LATEST, filters, kms_key). input is the $input of the run, as JSON; without it a schedule gives { trigger = <label> } and the others the event. enabled = false pauses it. Empty (default): only by hand or by an app with start_policy_json."
  type = map(object({
    schedule = optional(object({
      expression              = string
      timezone                = optional(string, "UTC")
      flexible_window_minutes = optional(number, null)
    }), null)
    s3 = optional(object({
      bucket = string
      prefix = optional(string, "")
      suffix = optional(string, "")
    }), null)
    event = optional(object({ pattern = string }), null)
    pipeline = optional(object({
      arn      = string
      statuses = optional(set(string), ["SUCCEEDED"])
    }), null)
    queue = optional(object({
      arn        = string
      batch_size = optional(number, 1)
      filters    = optional(list(string), [])
      kms_key    = optional(object({ arn = string }), null)
    }), null)
    stream = optional(object({
      arn               = string
      batch_size        = optional(number, 100)
      starting_position = optional(string, "LATEST")
      filters           = optional(list(string), [])
      kms_key           = optional(object({ arn = string }), null)
    }), null)
    input   = optional(string, null)
    enabled = optional(bool, true)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for label, trigger in var.triggers : can(regex("^[a-z][a-z0-9-]{0,16}$", label)) && length([for kind in [trigger.schedule != null, trigger.s3 != null, trigger.event != null, trigger.pipeline != null, trigger.queue != null, trigger.stream != null] : kind if kind]) == 1])
    error_message = "triggers need exactly one of schedule, s3, event, pipeline, queue and stream, and labels of at most 17 lowercase letters, digits and -. Got ${join(", ", keys(var.triggers))}."
  }

  validation {
    condition     = alltrue([for trigger in values(var.triggers) : trigger.input == null ? true : can(jsondecode(trigger.input)) && trigger.queue == null && trigger.stream == null])
    error_message = "triggers[*].input must be JSON, from jsonencode({ ... }), and is not for queue and stream, whose messages are the input."
  }

  validation {
    condition     = alltrue([for trigger in values(var.triggers) : trigger.s3 == null ? true : can(regex("^[a-z0-9.-]{3,63}$", trigger.s3.bucket)) && !strcontains("${trigger.s3.prefix}${trigger.s3.suffix}", "*") && !startswith(trigger.s3.prefix, "/")])
    error_message = "triggers[*].s3 needs the name of a bucket, not its ARN, and prefix and suffix without *, such as landing/ and .csv."
  }

  validation {
    condition     = alltrue([for trigger in values(var.triggers) : trigger.event == null ? true : can(keys(jsondecode(trigger.event.pattern)))])
    error_message = "triggers[*].event.pattern must be an event pattern as JSON, from jsonencode({ ... })."
  }

  validation {
    condition     = alltrue([for trigger in values(var.triggers) : trigger.pipeline == null ? true : can(regex("^arn:aws[a-z-]*:states:[a-z0-9-]+:[0-9]{12}:stateMachine:[A-Za-z0-9_-]{1,80}$", trigger.pipeline.arn)) && length(trigger.pipeline.statuses) > 0 && length(setsubtract(trigger.pipeline.statuses, ["ABORTED", "FAILED", "SUCCEEDED", "TIMED_OUT"])) == 0])
    error_message = "triggers[*].pipeline needs the ARN of a state machine, and statuses from SUCCEEDED, FAILED, TIMED_OUT and ABORTED."
  }

  validation {
    condition     = alltrue([for trigger in values(var.triggers) : (trigger.queue == null ? true : can(regex("^arn:aws[a-z-]*:sqs:", trigger.queue.arn))) && (trigger.stream == null ? true : can(regex("^arn:aws[a-z-]*:(dynamodb:[a-z0-9-]+:[0-9]{12}:table/[^/]+/stream/|kinesis:[a-z0-9-]+:[0-9]{12}:stream/).+$", trigger.stream.arn)) && contains(["LATEST", "TRIM_HORIZON"], trigger.stream.starting_position))])
    error_message = "triggers[*].queue.arn must be an SQS queue, stream.arn a DynamoDB stream or Kinesis stream, and starting_position LATEST or TRIM_HORIZON."
  }
}

variable "overlap" {
  description = "What a new run does while an older one still works: wait (default) looks once a minute and starts when all older runs ended, skip ends at once without doing anything, allow runs at the same time. With skip, the file or event of the new run is not worked on."
  type        = string
  default     = "wait"
  nullable    = false

  validation {
    condition     = contains(["allow", "skip", "wait"], var.overlap)
    error_message = "overlap must be wait, skip or allow. Got \"${var.overlap}\"."
  }
}

variable "timeout_minutes" {
  description = "Longest time of one run, with waiting for older runs and approvals. AWS then stops it as timed out. 1440 (default) is one day."
  type        = number
  default     = 1440
  nullable    = false

  validation {
    condition     = var.timeout_minutes >= 1 && var.timeout_minutes <= 525600 && floor(var.timeout_minutes) == var.timeout_minutes
    error_message = "timeout_minutes must be a whole number from 1 to 525600, one year. Got ${var.timeout_minutes}."
  }
}

variable "workgroups" {
  description = "Athena workgroups that exist, for athena steps, by label: name, and policy_json with the rights that the pipeline needs there, such as writer_policy_json of analytics/athena."
  type = map(object({
    name        = string
    policy_json = string
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for label, workgroup in var.workgroups : can(regex("^[a-z][a-z0-9-]{0,16}$", label)) && label != "query" && can(jsondecode(workgroup.policy_json).Statement)])
    error_message = "workgroups need labels of at most 17 lowercase letters, digits and -, not query, and policy_json as an IAM policy. Got ${join(", ", keys(var.workgroups))}."
  }
}

variable "query" {
  description = "Everything to query the results with SQL, off by default: create = true makes an Athena workgroup with analytics/athena. It has max_scan_gb for each query (100), saved_queries by name, access (databases, table_buckets, buckets, lake_formation) and results, all as in that module. athena steps without workgroup run there. encryption of the results is that of the pipeline; set aws_key when athena steps write to S3 Tables, because AWS refuses that with your own key. force_destroy = true deletes the workgroup also with queries in it."
  type = object({
    create        = optional(bool, false)
    encryption    = optional(string, null)
    max_scan_gb   = optional(number, 100)
    force_destroy = optional(bool, false)
    saved_queries = optional(map(object({
      database    = string
      query       = string
      description = optional(string, null)
    })), {})
    access = optional(object({
      databases = optional(map(object({
        name       = string
        tables     = optional(list(string), ["*"])
        account_id = optional(string, null)
      })), {})
      table_buckets = optional(map(object({
        arn         = string
        namespaces  = optional(list(string), ["*"])
        kms_key_arn = optional(string, null)
      })), {})
      buckets = optional(map(object({
        arn         = string
        prefix      = optional(string, "")
        kms_key_arn = optional(string, null)
      })), {})
      lake_formation = optional(bool, false)
    }), {})
    results = optional(object({
      bucket_arn = string
      prefix     = optional(string, null)
      account_id = optional(string, null)
    }), null)
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.query.encryption == null ? true : contains(["customer_key", "aws_key"], var.query.encryption) && (var.query.encryption == "aws_key" || var.encryption == "customer_key")
    error_message = "query.encryption must be aws_key or customer_key, and customer_key uses kms_key_arn of the pipeline, so encryption must be customer_key too."
  }

  validation {
    condition     = var.query.create || (length(var.query.saved_queries) == 0 && var.query.results == null && length(var.query.access.databases) + length(var.query.access.table_buckets) + length(var.query.access.buckets) == 0)
    error_message = "query.saved_queries, access and results need query.create = true."
  }
}

variable "encryption" {
  description = "Encryption of the definition, the runs with their data, the logs, and the input of schedules and streams: customer_key uses kms_key_arn, aws_key uses a key that AWS owns. AWS always encrypts, so there is no off."
  type        = string
  default     = "customer_key"
  nullable    = false

  validation {
    condition     = contains(["customer_key", "aws_key"], var.encryption)
    error_message = "encryption must be customer_key or aws_key. Got \"${var.encryption}\"."
  }
}

variable "kms_key_arn" {
  description = "ARN of your symmetric KMS key, in the same account and Region. Needed with customer_key, not allowed with aws_key. It is not for the data: jobs and tables have their own keys."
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

variable "kms_key_arns" {
  description = "KMS keys of the encrypted topics and queues that steps send to. The role may then use them."
  type        = list(string)
  default     = []
  nullable    = false

  validation {
    condition     = alltrue([for arn in var.kms_key_arns : can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/([0-9a-f-]{36}|mrk-[0-9a-f]{32})$", arn))])
    error_message = "kms_key_arns must be ARNs of KMS keys, not aliases. Got ${jsonencode(var.kms_key_arns)}."
  }
}

variable "role" {
  description = "Your own role for the workflow in place of the one that the module makes: { arn }. It must trust states.amazonaws.com and have all rights for the steps. The triggers keep their own roles."
  type        = object({ arn = string })
  default     = null

  validation {
    condition     = var.role == null || can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/[A-Za-z0-9+=,.@_/-]+$", var.role.arn))
    error_message = "role.arn must be the ARN of an IAM role. Got \"${try(coalesce(var.role.arn, "null"), "null")}\"."
  }
}

variable "managed_policy_arns" {
  description = "ARNs of more policies for the role of the workflow."
  type        = list(string)
  default     = []
  nullable    = false

  validation {
    condition     = alltrue([for arn in var.managed_policy_arns : can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", arn))])
    error_message = "managed_policy_arns must be ARNs of IAM policies. Got ${jsonencode(var.managed_policy_arns)}."
  }
}

variable "permissions_boundary_arn" {
  description = "ARN of a policy that limits what the roles of the module, for the workflow and the triggers, can ever do. null sets none."
  type        = string
  default     = null

  validation {
    condition     = var.permissions_boundary_arn == null || can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", var.permissions_boundary_arn))
    error_message = "permissions_boundary_arn must be the ARN of an IAM policy. Got \"${coalesce(var.permissions_boundary_arn, "null")}\"."
  }
}

variable "execution_logs" {
  description = "Logs of each step to CloudWatch Logs, off by default: set create = true. level is ALL (default), ERROR or FATAL. include_data = true also writes input and output, which can hold personal data. retention_in_days is 3. The console shows each run for 90 days also without them."
  type = object({
    create            = optional(bool, false)
    level             = optional(string, "ALL")
    include_data      = optional(bool, false)
    retention_in_days = optional(number, 3)
  })
  default  = {}
  nullable = false

  validation {
    condition     = contains(["ALL", "ERROR", "FATAL"], var.execution_logs.level)
    error_message = "execution_logs.level must be ALL, ERROR or FATAL. Got \"${var.execution_logs.level}\". To turn the logs off, set create = false."
  }

  validation {
    condition     = contains([0, 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, 3653], var.execution_logs.retention_in_days)
    error_message = "execution_logs.retention_in_days must be 0 (never expire), 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288 or 3653. Got ${var.execution_logs.retention_in_days}."
  }
}

variable "tracing_enabled" {
  description = "true sends traces of the runs to X-Ray, which costs money. Off by default."
  type        = bool
  default     = false
  nullable    = false
}

variable "alarms" {
  description = "CloudWatch alarms, off by default. Keys for the runs: failed, timed_out and throttled (number in 5 minutes, 1 by default), and slow (seconds of the slowest 5 percent), which exists only with an entry in thresholds. Each trigger also gets alarms for starts that failed. disabled skips single keys."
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
    condition     = length(setsubtract(setunion(var.alarms.disabled, keys(var.alarms.thresholds)), ["failed", "slow", "throttled", "timed_out"])) == 0 && alltrue([for threshold in values(var.alarms.thresholds) : try(threshold > 0, false)])
    error_message = "alarms.disabled and thresholds take failed, timed_out, throttled and slow, and thresholds must be greater than 0. Got ${jsonencode({ disabled = var.alarms.disabled, thresholds = var.alarms.thresholds })}."
  }
}

variable "alerts" {
  description = "Messages about single runs to an SNS topic, by your own label, off by default. events: failed, timed_out, aborted, started, succeeded, pending_redrive; the first three by default. enabled = false pauses it. The topic and its key must allow events.amazonaws.com."
  type = map(object({
    sns_topic_arn = string
    events        = optional(set(string), ["aborted", "failed", "timed_out"])
    enabled       = optional(bool, true)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for label, alert in var.alerts : alert != null && can(regex("^[a-z][a-z0-9-]*$", label)) && length("${var.application}-${var.environment}-${var.name}-step-functions-${label}") <= 64])
    error_message = "alerts must not be null, labels start with a lowercase letter and have only lowercase letters, digits and -, and <application>-<environment>-<name>-step-functions-<label> is at most 64 characters. Got ${join(", ", keys(var.alerts))}."
  }

  validation {
    condition     = alltrue([for alert in values(var.alerts) : try(can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}$", alert.sns_topic_arn)), false)])
    error_message = "alerts[*].sns_topic_arn must be the ARN of a standard SNS topic. EventBridge cannot send to a FIFO topic."
  }

  validation {
    condition     = alltrue([for alert in values(var.alerts) : try(length(alert.events) > 0 && length(setsubtract(alert.events, ["aborted", "failed", "pending_redrive", "started", "succeeded", "timed_out"])) == 0, false)])
    error_message = "alerts[*].events takes failed, timed_out, aborted, started, succeeded and pending_redrive, at least one. Got ${jsonencode({ for label, alert in var.alerts : label => try(alert.events, null) })}."
  }
}
