variable "application" {
  description = "First part of the function name <application>-<environment>-<name>. A change makes a new function."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_-]+$", var.application))
    error_message = "application may have only letters, digits, - and _. Got \"${var.application}\"."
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
  description = "Last part of the function name <application>-<environment>-<name>, which has at most 64 characters. A change makes a new function."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_-]+$", var.name))
    error_message = "name may have only letters, digits, - and _. Got \"${var.name}\"."
  }

  validation {
    condition     = var.function_name != null || length("${var.application}-${var.environment}-${var.name}") <= 64
    error_message = "The function name ${var.application}-${var.environment}-${var.name} has more than 64 characters."
  }
}

variable "function_name" {
  description = "Own full name of the function, for services that accept only a fixed start, such as AWSClientVPN-... for client_connect of network/client-vpn. Null (default) is <application>-<environment>-<name>. A change makes a new function."
  type        = string
  default     = null

  validation {
    condition     = var.function_name == null ? true : can(regex("^[A-Za-z0-9_-]{1,64}$", var.function_name))
    error_message = "function_name must have 1 to 64 letters, digits, - and _. Got \"${coalesce(var.function_name, "null")}\"."
  }
}

variable "tags" {
  description = "Extra tags. Application, Environment, Name and ManagedBy always win."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(var.tags) <= 46
    error_message = "tags has ${length(var.tags)} entries. Allowed: at most 46."
  }

  validation {
    condition     = alltrue([for key in keys(var.tags) : !startswith(lower(key), "aws:")])
    error_message = "tags keys must not start with aws:, which AWS reserves."
  }
}

variable "description" {
  description = "What the function does. Null uses its name."
  type        = string
  default     = null

  validation {
    condition     = var.description == null ? true : length(var.description) <= 256
    error_message = "description must have at most 256 characters."
  }
}

variable "code" {
  description = "The code. managed_by says who releases it: pipeline (Terraform makes the function once and then ignores its code and the alias) or terraform (each change of the code here is a release). One of file (path of a .zip or .jar, with file_hash when Terraform makes the zip itself), s3 (bucket, key, version) or image (uri of a private ECR image in the Region of the function, command, entry_point, working_directory). Without one, the module makes a small starter function for nodejs and python. Changing between zip and image, or changing managed_by, makes a new function."
  type = object({
    managed_by = optional(string, "pipeline")
    file       = optional(string)
    file_hash  = optional(string)
    s3 = optional(object({
      bucket  = string
      key     = string
      version = optional(string)
    }))
    image = optional(object({
      uri               = string
      command           = optional(list(string), [])
      entry_point       = optional(list(string), [])
      working_directory = optional(string)
    }))
  })
  default  = {}
  nullable = false

  validation {
    condition     = contains(["pipeline", "terraform"], var.code.managed_by)
    error_message = "code.managed_by must be pipeline or terraform. Got \"${var.code.managed_by}\"."
  }

  validation {
    condition     = length([for source in [var.code.file != null, var.code.s3 != null, var.code.image != null] : source if source]) <= 1
    error_message = "code takes only one of file, s3 and image."
  }

  validation {
    condition     = var.code.managed_by == "pipeline" || var.code.file != null || var.code.s3 != null || var.code.image != null
    error_message = "code.managed_by = \"terraform\" needs file, s3 or image."
  }

  validation {
    condition     = var.code.file == null ? true : can(regex("\\.(zip|jar)$", var.code.file))
    error_message = "code.file must be the path of a .zip or .jar file. Got \"${coalesce(var.code.file, "null")}\"."
  }

  validation {
    condition     = var.code.file_hash == null ? true : var.code.file != null && var.code.managed_by == "terraform" && can(regex("^[A-Za-z0-9+/]{43}=$", var.code.file_hash))
    error_message = "code.file_hash needs file and managed_by = \"terraform\", and is a SHA256 in base64, such as output_base64sha256 of archive_file. Got \"${coalesce(var.code.file_hash, "null")}\"."
  }

  validation {
    condition     = var.code.image == null ? true : can(regex("^[0-9]{12}\\.dkr\\.ecr\\.[a-z0-9-]+\\.amazonaws\\.com(\\.cn)?/[^:@]+(:[^:@]+|@sha256:[0-9a-f]{64})$", var.code.image.uri))
    error_message = "code.image.uri must be a private ECR image with a tag or a digest. Got \"${try(var.code.image.uri, "null")}\"."
  }
}

variable "runtime" {
  description = "Language and version, such as nodejs24.x, python3.14, java25 or provided.al2023. Needed for zip code, not allowed for an image."
  type        = string
  default     = null

  validation {
    condition     = (var.runtime != null) == (var.code.image == null)
    error_message = "runtime is \"${coalesce(var.runtime, "null")}\". Set it for zip code and for the starter function, and leave it out for an image."
  }

  validation {
    condition     = var.runtime == null ? true : !can(regex("^(nodejs|nodejs([4-9]|1[0-9]|20)\\..*|python2\\..*|python3\\.([0-9]|10)|java8|go1\\.x|dotnet[5-8]|dotnetcore.*|ruby2\\..*|ruby3\\.[0-2]|provided|provided\\.al2)$", var.runtime))
    error_message = "runtime \"${coalesce(var.runtime, "null")}\" is deprecated by AWS. Use a supported one: https://docs.aws.amazon.com/lambda/latest/dg/lambda-runtimes.html."
  }

  validation {
    condition     = var.code.file != null || var.code.s3 != null || var.code.image != null || can(regex("^(nodejs|python)", var.runtime))
    error_message = "The starter function exists only for nodejs and python. Set code.file or code.s3 for runtime \"${coalesce(var.runtime, "null")}\"."
  }
}

variable "handler" {
  description = "File and function that Lambda calls. Null uses index.handler for nodejs and lambda_function.handler for python. Other runtimes need it."
  type        = string
  default     = null

  validation {
    condition     = var.handler == null || var.code.image == null
    error_message = "handler is not used for an image. Set code.image.command."
  }

  validation {
    condition     = var.handler != null || var.code.image != null || can(regex("^(nodejs|python)", var.runtime))
    error_message = "handler is needed for runtime \"${coalesce(var.runtime, "null")}\"."
  }
}

variable "architecture" {
  description = "arm64 (cheaper) or x86_64. Libraries and layers in the code must be built for it."
  type        = string
  default     = "arm64"
  nullable    = false

  validation {
    condition     = contains(["arm64", "x86_64"], var.architecture)
    error_message = "architecture must be arm64 or x86_64. Got \"${var.architecture}\"."
  }
}

variable "memory_size" {
  description = "Memory in MB, 128 to 10240, or 2048 to 32768 with capacity_provider. More memory also gives more CPU."
  type        = number
  default     = 128
  nullable    = false

  validation {
    condition     = floor(var.memory_size) == var.memory_size && var.memory_size >= (var.capacity_provider == null ? 128 : 2048) && var.memory_size <= (var.capacity_provider == null ? 10240 : 32768)
    error_message = "memory_size is ${var.memory_size}. Allowed: 128 to 10240, or 2048 to 32768 with capacity_provider."
  }
}

variable "timeout" {
  description = "Longest run in seconds, 1 to 1800, or to 5400 with capacity_provider."
  type        = number
  default     = 30
  nullable    = false

  validation {
    condition     = floor(var.timeout) == var.timeout && var.timeout >= 1 && var.timeout <= (var.capacity_provider == null ? 1800 : 5400)
    error_message = "timeout is ${var.timeout}. Allowed: 1 to 1800, or to 5400 with capacity_provider."
  }
}

variable "ephemeral_storage" {
  description = "Size of /tmp in MB, 512 to 10240."
  type        = number
  default     = 512
  nullable    = false

  validation {
    condition     = floor(var.ephemeral_storage) == var.ephemeral_storage && var.ephemeral_storage >= 512 && var.ephemeral_storage <= 10240
    error_message = "ephemeral_storage is ${var.ephemeral_storage}. Allowed: 512 to 10240."
  }
}

variable "environment_variables" {
  description = "Settings for the code, together at most 4 KB. Never a secret: they are in the Terraform state. Use secrets."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = alltrue([for key in keys(var.environment_variables) : can(regex("^[a-zA-Z][a-zA-Z0-9_]+$", key))])
    error_message = "environment_variables names start with a letter and have at least 2 letters, digits and _."
  }

  validation {
    condition     = length(setintersection(keys(var.environment_variables), ["_HANDLER", "_X_AMZN_TRACE_ID", "AWS_DEFAULT_REGION", "AWS_REGION", "AWS_EXECUTION_ENV", "AWS_LAMBDA_FUNCTION_NAME", "AWS_LAMBDA_FUNCTION_MEMORY_SIZE", "AWS_LAMBDA_FUNCTION_VERSION", "AWS_LAMBDA_INITIALIZATION_TYPE", "AWS_LAMBDA_LOG_GROUP_NAME", "AWS_LAMBDA_LOG_STREAM_NAME", "AWS_ACCESS_KEY", "AWS_ACCESS_KEY_ID", "AWS_SECRET_ACCESS_KEY", "AWS_SESSION_TOKEN", "AWS_LAMBDA_RUNTIME_API", "LAMBDA_TASK_ROOT", "LAMBDA_RUNTIME_DIR"])) == 0
    error_message = "environment_variables has names that Lambda sets itself, such as AWS_REGION or _HANDLER."
  }
}

variable "secrets" {
  description = "Label to a secret that the function may read: arn of a secret in Secrets Manager or of a parameter in SSM, and kms_key_arn if it has another key than the module. The module gives only the right. The code reads the value."
  type = map(object({
    arn         = string
    kms_key_arn = optional(string)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for secret in values(var.secrets) : can(regex("^arn:aws[a-z-]*:(secretsmanager:[a-z0-9-]+:[0-9]{12}:secret:|ssm:[a-z0-9-]+:[0-9]{12}:parameter/).+$", secret.arn))])
    error_message = "secrets arn must be the ARN of a secret in Secrets Manager or of a parameter in SSM."
  }

  validation {
    condition     = alltrue([for secret in values(var.secrets) : secret.kms_key_arn == null ? true : can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/.+$", secret.kms_key_arn))])
    error_message = "secrets kms_key_arn must be the ARN of a KMS key."
  }
}

variable "reserved_concurrency" {
  description = "Most runs at the same time, kept free for this function. 0 stops it. Null sets no limit."
  type        = number
  default     = null

  validation {
    condition     = var.reserved_concurrency == null ? true : floor(var.reserved_concurrency) == var.reserved_concurrency && var.reserved_concurrency >= 0
    error_message = "reserved_concurrency must be null or a whole number from 0."
  }
}

variable "alias" {
  description = "The alias that callers use: name, description, and other_versions (one version number to its share of the calls, 0 to 1, only with code.managed_by terraform). Not used with capacity_provider."
  type = object({
    name           = optional(string, "live")
    description    = optional(string)
    other_versions = optional(map(number), {})
  })
  default  = {}
  nullable = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_-]{1,128}$", var.alias.name)) && !can(regex("^[0-9]+$", var.alias.name))
    error_message = "alias.name has 1 to 128 letters, digits, - and _, and not only digits. Got \"${var.alias.name}\"."
  }

  validation {
    condition     = length(var.alias.other_versions) <= 1 && alltrue([for version, share in var.alias.other_versions : can(regex("^[0-9]+$", version)) && share >= 0 && share <= 1])
    error_message = "alias.other_versions takes one version number with a share from 0 to 1."
  }

  validation {
    condition     = length(var.alias.other_versions) == 0 || (var.code.managed_by == "terraform" && var.capacity_provider == null)
    error_message = "alias.other_versions needs code.managed_by = \"terraform\" and no capacity_provider. Otherwise the pipeline shifts the traffic."
  }
}

variable "provisioned_concurrency" {
  description = "Copies of the function that are always warm, on the alias. Costs money all the time. Null turns it off."
  type        = number
  default     = null

  validation {
    condition     = var.provisioned_concurrency == null ? true : floor(var.provisioned_concurrency) == var.provisioned_concurrency && var.provisioned_concurrency >= 1 && var.provisioned_concurrency <= coalesce(var.reserved_concurrency, var.provisioned_concurrency)
    error_message = "provisioned_concurrency must be a whole number from 1, and not above reserved_concurrency."
  }

  validation {
    condition     = var.provisioned_concurrency == null || (var.capacity_provider == null && !var.snap_start)
    error_message = "provisioned_concurrency does not work with capacity_provider or snap_start."
  }
}

variable "provisioned_scaling" {
  description = "Changes the number of warm copies by itself, from provisioned_concurrency (the smallest number) to max. By load: AWS keeps target_percent (10 to 90) of the copies busy; by_load = false turns this off. wait_after_adding_seconds and wait_after_removing_seconds (0 to 3600) are pauses before the next change of the same kind; null does not wait. By time: schedules, by label, set a new min and max at the time in expression, such as cron(0 8 ? * MON-FRI *), in the timezone, and only between start_time and end_time when you set them, such as 2026-11-20T00:00:00Z. Null keeps the number fixed."
  type = object({
    max                         = number
    by_load                     = optional(bool, true)
    target_percent              = optional(number, 70)
    wait_after_adding_seconds   = optional(number)
    wait_after_removing_seconds = optional(number)
    schedules = optional(map(object({
      expression = string
      timezone   = optional(string, "UTC")
      min        = number
      max        = number
      start_time = optional(string)
      end_time   = optional(string)
    })), {})
  })
  default = null

  validation {
    condition     = var.provisioned_scaling == null || var.provisioned_concurrency != null
    error_message = "provisioned_scaling needs provisioned_concurrency: the number of warm copies to start with."
  }

  validation {
    condition     = var.provisioned_scaling == null ? true : try(floor(var.provisioned_scaling.max) == var.provisioned_scaling.max && var.provisioned_scaling.max >= coalesce(var.provisioned_concurrency, 1) && var.provisioned_scaling.max <= coalesce(var.reserved_concurrency, var.provisioned_scaling.max), false)
    error_message = "provisioned_scaling.max must be a whole number, not below provisioned_concurrency and not above reserved_concurrency. Got ${jsonencode(try(var.provisioned_scaling.max, null))}."
  }

  validation {
    condition     = var.provisioned_scaling == null ? true : try(var.provisioned_scaling.target_percent >= 10 && var.provisioned_scaling.target_percent <= 90, false)
    error_message = "provisioned_scaling.target_percent must be 10 to 90. Got ${jsonencode(try(var.provisioned_scaling.target_percent, null))}."
  }

  validation {
    condition     = var.provisioned_scaling == null ? true : alltrue([for seconds in [var.provisioned_scaling.wait_after_adding_seconds, var.provisioned_scaling.wait_after_removing_seconds] : seconds == null ? true : var.provisioned_scaling.by_load && floor(seconds) == seconds && seconds >= 0 && seconds <= 3600])
    error_message = "provisioned_scaling.wait_after_adding_seconds and wait_after_removing_seconds must be whole numbers from 0 to 3600, and need by_load. Got ${jsonencode(try([var.provisioned_scaling.wait_after_adding_seconds, var.provisioned_scaling.wait_after_removing_seconds], null))}."
  }

  validation {
    condition     = var.provisioned_scaling == null ? true : alltrue([for schedule in values(var.provisioned_scaling.schedules) : try(alltrue([for time in [schedule.start_time, schedule.end_time] : time == null ? true : can(timeadd(time, "0s"))]) && (schedule.start_time == null || schedule.end_time == null ? true : timecmp(schedule.start_time, schedule.end_time) < 0), false)])
    error_message = "provisioned_scaling.schedules[*].start_time and end_time must be times such as 2026-11-20T00:00:00Z, with start_time before end_time. Got ${jsonencode({ for label, schedule in try(var.provisioned_scaling.schedules, {}) : label => try([schedule.start_time, schedule.end_time], null) })}."
  }

  validation {
    condition     = var.provisioned_scaling == null ? true : try(var.provisioned_scaling.by_load || length(var.provisioned_scaling.schedules) > 0, false)
    error_message = "provisioned_scaling does nothing with by_load = false and without schedules. Set provisioned_scaling to null for a fixed number."
  }

  validation {
    condition     = var.provisioned_scaling == null ? true : alltrue([for label, schedule in var.provisioned_scaling.schedules : schedule != null && can(regex("^[a-z0-9]+(-[a-z0-9]+)*$", label)) && length(label) <= 64])
    error_message = "provisioned_scaling.schedules labels are lowercase letters, digits and single -, at most 64, and entries must not be null. Got ${jsonencode(try(keys(var.provisioned_scaling.schedules), []))}."
  }

  validation {
    condition     = var.provisioned_scaling == null ? true : alltrue([for schedule in values(var.provisioned_scaling.schedules) : try(can(regex("^(cron|rate|at)\\(.+\\)$", schedule.expression)) && can(regex("^[A-Za-z0-9_+/-]+$", schedule.timezone)), false)])
    error_message = "provisioned_scaling.schedules[*].expression must be cron(...), rate(...) or at(...), and timezone a name such as Europe/Berlin. Got ${jsonencode({ for label, schedule in try(var.provisioned_scaling.schedules, {}) : label => try([schedule.expression, schedule.timezone], null) })}."
  }

  validation {
    condition     = var.provisioned_scaling == null ? true : alltrue([for schedule in values(var.provisioned_scaling.schedules) : try(floor(schedule.min) == schedule.min && floor(schedule.max) == schedule.max && schedule.min >= 1 && schedule.min <= schedule.max && schedule.max <= coalesce(var.reserved_concurrency, schedule.max), false)])
    error_message = "provisioned_scaling.schedules[*] min and max must be whole numbers from 1, min not above max, and max not above reserved_concurrency. 0 is not possible: AWS then removes the setting, and Terraform would make it again. Got ${jsonencode({ for label, schedule in try(var.provisioned_scaling.schedules, {}) : label => try([schedule.min, schedule.max], null) })}."
  }
}

variable "snap_start" {
  description = "Starts new copies from a snapshot. Only Java 11, Python 3.12 and .NET 10 and later."
  type        = bool
  default     = false
  nullable    = false

  validation {
    condition     = !var.snap_start || var.runtime == null || can(regex("^(java(1[1-9]|[2-9][0-9])|python3\\.(1[2-9]|[2-9][0-9])|dotnet[1-9][0-9])", var.runtime))
    error_message = "snap_start does not work with runtime \"${coalesce(var.runtime, "null")}\". Allowed: Java 11, Python 3.12, .NET 10 and later."
  }

  validation {
    condition     = !var.snap_start || (var.file_system == null && var.ephemeral_storage == 512 && var.capacity_provider == null)
    error_message = "snap_start does not work with file_system, capacity_provider or an ephemeral_storage above 512."
  }
}

variable "durable" {
  description = "Runs that can wait and go on for up to a year: execution_timeout in seconds (1 to 31622400) and retention_days (1 to 90) of their history. With function_url, invocation or event_sources execution_timeout is at most 1800, or 5400 for event_sources with capacity_provider. Adding or removing it makes a new function."
  type = object({
    execution_timeout = number
    retention_days    = optional(number, 14)
  })
  default = null

  validation {
    condition     = var.durable == null ? true : var.durable.execution_timeout >= 1 && var.durable.execution_timeout <= 31622400 && var.durable.retention_days >= 1 && var.durable.retention_days <= 90
    error_message = "durable.execution_timeout must be 1 to 31622400 and durable.retention_days 1 to 90."
  }

  validation {
    condition     = var.durable == null ? true : var.durable.execution_timeout <= 1800 || (var.function_url == null && var.invocation == null && (length(var.event_sources) == 0 || (var.capacity_provider != null && var.durable.execution_timeout <= 5400)))
    error_message = "durable.execution_timeout must be at most 1800 with function_url, invocation or event_sources, or 5400 for event_sources with capacity_provider. Start longer runs with a call that does not wait for the answer."
  }

  validation {
    condition     = var.durable == null || alltrue([for source in values(var.event_sources) : source.on_failure == null])
    error_message = "durable does not work with event_sources on_failure: AWS has no destinations for durable functions. Leave on_failure out."
  }
}

variable "tenant_isolation" {
  description = "Never shares a copy of the function between tenants. Each call then needs a tenant ID. A change makes a new function."
  type        = bool
  default     = false
  nullable    = false

  validation {
    condition     = !var.tenant_isolation || (var.function_url == null && var.provisioned_concurrency == null && !var.snap_start && var.capacity_provider == null && length(var.event_sources) == 0)
    error_message = "tenant_isolation does not work with function_url, provisioned_concurrency, snap_start, capacity_provider or event_sources."
  }
}

variable "allow_recursion" {
  description = "Lets the function call itself through SQS, SNS or S3. False stops such a loop after about 16 rounds."
  type        = bool
  default     = false
  nullable    = false
}

variable "runtime_updates" {
  description = "When AWS moves the function to a new patch of the runtime: mode Auto, FunctionUpdate (only with your next release) or Manual with version_arn. Null leaves Auto."
  type = object({
    mode        = string
    version_arn = optional(string)
  })
  default = null

  validation {
    condition     = var.runtime_updates == null || var.code.image == null
    error_message = "runtime_updates is not for an image, which brings its own runtime."
  }

  validation {
    condition     = var.runtime_updates == null ? true : contains(["Auto", "FunctionUpdate", "Manual"], var.runtime_updates.mode) && (var.runtime_updates.mode == "Manual") == (var.runtime_updates.version_arn != null)
    error_message = "runtime_updates.mode must be Auto, FunctionUpdate or Manual, and version_arn goes only with Manual."
  }
}

variable "code_signing_config_arn" {
  description = "ARN of an existing code signing configuration. Only signed zip code can then be released."
  type        = string
  default     = null

  validation {
    condition     = var.code_signing_config_arn == null ? true : var.code.image == null && can(regex("^arn:aws[a-z-]*:lambda:[a-z0-9-]+:[0-9]{12}:code-signing-config:csc-[a-z0-9]{17}$", var.code_signing_config_arn))
    error_message = "code_signing_config_arn must be the ARN of a code signing configuration, and is not for an image."
  }
}

variable "layers" {
  description = "Label to a layer that the module makes: file (path of a zip) or s3, description, runtimes, license, and who else may use it: accounts, or organization_id for a whole organization. A change makes a new version and deletes the old one; keep_old_versions = true keeps them, for functions that still name them."
  type = map(object({
    file = optional(string)
    s3 = optional(object({
      bucket  = string
      key     = string
      version = optional(string)
    }))
    description     = optional(string)
    runtimes        = optional(set(string), [])
    license         = optional(string)
    accounts        = optional(set(string), [])
    organization_id = optional(string)

    keep_old_versions = optional(bool, false)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for label in keys(var.layers) : can(regex("^[a-z][a-z0-9_-]{0,31}$", label))])
    error_message = "layers labels start with a lowercase letter and have at most 32 lowercase letters, digits, - and _."
  }

  validation {
    condition     = alltrue([for layer in values(var.layers) : (layer.file != null) != (layer.s3 != null)])
    error_message = "layers need either file or s3."
  }

  validation {
    condition     = alltrue([for layer in values(var.layers) : length(layer.runtimes) <= 15])
    error_message = "layers take at most 15 runtimes."
  }

  validation {
    condition     = alltrue([for layer in values(var.layers) : alltrue([for account in layer.accounts : can(regex("^[0-9]{12}$", account))]) && (layer.organization_id == null ? true : can(regex("^o-[a-z0-9]{10,32}$", layer.organization_id)))])
    error_message = "layers accounts must be 12-digit account IDs, and organization_id must look like o-a1b2c3d4e5."
  }
}

variable "layer_arns" {
  description = "ARNs of existing layer versions. A function has at most 5 layers together with layers, insights_layer_arn and application_signals_layer_arn."
  type        = list(string)
  default     = []
  nullable    = false

  validation {
    condition     = alltrue([for arn in var.layer_arns : can(regex("^arn:aws[a-z-]*:lambda:[a-z0-9-]+:[0-9]{12}:layer:[A-Za-z0-9_-]+:[0-9]+$", arn))])
    error_message = "layer_arns must be ARNs of layer versions, with the version number at the end."
  }

  validation {
    condition     = length(var.layer_arns) + length(var.layers) + length(compact([var.insights_layer_arn, var.application_signals_layer_arn])) <= 5
    error_message = "A function has at most 5 layers."
  }

  validation {
    condition     = var.code.image == null || (length(var.layer_arns) == 0 && length(var.layers) == 0)
    error_message = "An image cannot use layer_arns or layers. Put the files into the image."
  }
}

variable "insights_layer_arn" {
  description = "ARN of the Lambda Insights layer for your Region and architecture. It adds metrics for memory, disk and network, for a price. Null turns it off."
  type        = string
  default     = null

  validation {
    condition     = var.insights_layer_arn == null ? true : var.code.image == null && can(regex(":layer:LambdaInsightsExtension(-Arm64)?:[0-9]+$", var.insights_layer_arn))
    error_message = "insights_layer_arn must be the ARN of a LambdaInsightsExtension layer version, and is not for an image."
  }

  validation {
    condition     = var.insights_layer_arn == null ? true : strcontains(var.insights_layer_arn, "-Arm64") == (var.architecture == "arm64")
    error_message = "insights_layer_arn is for the other architecture. The arm64 layer has -Arm64 in its name."
  }
}

variable "application_signals_layer_arn" {
  description = "ARN of the OpenTelemetry layer of AWS for your Region and language. It turns on CloudWatch Application Signals, for a price. Null turns it off."
  type        = string
  default     = null

  validation {
    condition     = var.application_signals_layer_arn == null ? true : var.code.image == null && can(regex("^arn:aws[a-z-]*:lambda:[a-z0-9-]+:[0-9]{12}:layer:[A-Za-z0-9_-]+:[0-9]+$", var.application_signals_layer_arn))
    error_message = "application_signals_layer_arn must be the ARN of a layer version, and is not for an image."
  }
}

variable "tracing" {
  description = "Sends traces to X-Ray, for a price."
  type        = bool
  default     = false
  nullable    = false
}

variable "network" {
  description = "Puts the function into a VPC: subnet_ids (1 to 16), security_group_ids (1 to 5), ipv6, and multi_az, which asks for two zones. It then has no internet without a NAT gateway. security_group_ids_on_destroy (up to 5) take the place of the groups just before the function is deleted, so that its own groups can be deleted at once. Null runs it outside a VPC."
  type = object({
    subnet_ids         = list(string)
    security_group_ids = list(string)
    ipv6               = optional(bool, false)
    multi_az           = optional(bool, true)

    security_group_ids_on_destroy = optional(list(string), [])
  })
  default = null

  validation {
    condition     = var.network == null ? true : length(var.network.subnet_ids) >= 1 && length(var.network.subnet_ids) <= 16 && alltrue([for id in var.network.subnet_ids : can(regex("^subnet-[0-9a-f]{8,17}$", id))])
    error_message = "network.subnet_ids needs 1 to 16 subnet IDs."
  }

  validation {
    condition     = var.network == null ? true : length(var.network.security_group_ids) >= 1 && length(var.network.security_group_ids) <= 5 && alltrue([for id in var.network.security_group_ids : can(regex("^sg-[0-9a-f]{8,17}$", id))])
    error_message = "network.security_group_ids needs 1 to 5 security group IDs."
  }

  validation {
    condition     = var.network == null ? true : length(var.network.security_group_ids_on_destroy) <= 5 && alltrue([for id in var.network.security_group_ids_on_destroy : can(regex("^sg-[0-9a-f]{8,17}$", id))])
    error_message = "network.security_group_ids_on_destroy takes at most 5 security group IDs."
  }

  validation {
    condition     = var.network == null || var.capacity_provider == null
    error_message = "network does not work with capacity_provider, which has its own subnets."
  }
}

variable "file_system" {
  description = "Mounts one file system: arn of an access point of EFS or of S3 Files, path below /mnt/, read_only, and for S3 Files bucket_arn and bucket_kms_key_arn, for fast reads directly from the bucket. Needs network."
  type = object({
    arn                = string
    path               = string
    read_only          = optional(bool, false)
    bucket_arn         = optional(string)
    bucket_kms_key_arn = optional(string)
  })
  default = null

  validation {
    condition     = var.file_system == null ? true : can(regex("^arn:aws[a-z-]*:(elasticfilesystem:[a-z0-9-]+:[0-9]{12}:access-point/fsap-[0-9a-f]{17}|s3files:[a-z0-9-]+:[0-9]{12}:file-system/fs-[0-9a-f]{17,40}/access-point/fsap-[0-9a-f]{17,40})$", var.file_system.arn))
    error_message = "file_system.arn must be the ARN of an access point of EFS or S3 Files."
  }

  validation {
    condition     = var.file_system == null ? true : can(regex("^/mnt/[A-Za-z0-9_.-]+$", var.file_system.path)) && length(var.file_system.path) <= 160
    error_message = "file_system.path must be one folder below /mnt/, such as /mnt/data."
  }

  validation {
    condition     = var.file_system == null ? true : var.file_system.bucket_arn == null || (can(regex("^arn:aws[a-z-]*:s3:::[a-z0-9.-]+$", var.file_system.bucket_arn)) && strcontains(var.file_system.arn, ":s3files:"))
    error_message = "file_system.bucket_arn must be the ARN of a bucket, and is only for S3 Files."
  }

  validation {
    condition     = var.file_system == null ? true : var.file_system.bucket_kms_key_arn == null || (var.file_system.bucket_arn != null && can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/.+$", var.file_system.bucket_kms_key_arn)))
    error_message = "file_system.bucket_kms_key_arn must be the ARN of a KMS key, and needs bucket_arn."
  }

  validation {
    condition     = var.file_system == null || var.network != null
    error_message = "file_system needs network with subnets that reach it."
  }
}

variable "capacity_provider" {
  description = "Runs the function on EC2 servers that Lambda manages (Lambda Managed Instances), which cost money all the time. arn of an existing capacity provider, or create to make one: subnet_ids, security_group_ids, max_vcpus (2 to 15000), instance_types or excluded_instance_types, and cpu_target in percent. memory_per_vcpu (2 to 8 GiB), max_concurrency for each copy, min_copies, max_copies, and gpu_memory in GiB. Adding it makes a new function."
  type = object({
    arn = optional(string)
    create = optional(object({
      subnet_ids              = list(string)
      security_group_ids      = list(string)
      max_vcpus               = number
      instance_types          = optional(list(string), [])
      excluded_instance_types = optional(list(string), [])
      cpu_target              = optional(number)
    }))
    memory_per_vcpu = optional(number)
    max_concurrency = optional(number)
    min_copies      = optional(number)
    max_copies      = optional(number)
    gpu_memory      = optional(number)
  })
  default = null

  validation {
    condition     = var.capacity_provider == null ? true : (var.capacity_provider.arn != null) != (var.capacity_provider.create != null)
    error_message = "capacity_provider needs either arn or create."
  }

  validation {
    condition     = try(var.capacity_provider.arn, null) == null ? true : can(regex("^arn:aws[a-z-]*:lambda:[a-z0-9-]+:[0-9]{12}:capacity-provider:[A-Za-z0-9_-]+$", var.capacity_provider.arn))
    error_message = "capacity_provider.arn must be the ARN of a capacity provider."
  }

  validation {
    condition     = try(var.capacity_provider.create, null) == null ? true : length(var.capacity_provider.create.subnet_ids) >= 1 && length(var.capacity_provider.create.subnet_ids) <= 16 && length(var.capacity_provider.create.security_group_ids) >= 1 && alltrue([for id in var.capacity_provider.create.subnet_ids : can(regex("^subnet-[0-9a-f]{8,17}$", id))]) && alltrue([for id in var.capacity_provider.create.security_group_ids : can(regex("^sg-[0-9a-f]{8,17}$", id))])
    error_message = "capacity_provider.create needs 1 to 16 subnet_ids and at least one of security_group_ids."
  }

  validation {
    condition     = try(var.capacity_provider.create, null) == null ? true : var.capacity_provider.create.max_vcpus >= 2 && var.capacity_provider.create.max_vcpus <= 15000 && (length(var.capacity_provider.create.instance_types) == 0 || length(var.capacity_provider.create.excluded_instance_types) == 0)
    error_message = "capacity_provider.create.max_vcpus must be 2 to 15000, and only one of instance_types and excluded_instance_types may be set."
  }

  validation {
    condition     = var.capacity_provider == null || var.runtime == null ? true : can(regex("^(java(2[1-9]|[3-9][0-9])|python3\\.(1[3-9]|[2-9][0-9])|nodejs(2[2-9]|[3-9][0-9])\\.x|dotnet[1-9][0-9]|provided\\.al2023)", var.runtime))
    error_message = "capacity_provider does not work with runtime \"${coalesce(var.runtime, "null")}\". Allowed: Java 21, Python 3.13, Node.js 22, .NET 10 and later, and provided.al2023."
  }

  validation {
    condition     = try(var.capacity_provider.create.cpu_target, null) == null ? true : var.capacity_provider.create.cpu_target > 0 && var.capacity_provider.create.cpu_target <= 100
    error_message = "capacity_provider.create.cpu_target must be above 0 and at most 100."
  }

  validation {
    condition     = var.capacity_provider == null ? true : (var.capacity_provider.memory_per_vcpu == null ? true : var.capacity_provider.memory_per_vcpu >= 2 && var.capacity_provider.memory_per_vcpu <= 8) && (var.capacity_provider.max_concurrency == null ? true : var.capacity_provider.max_concurrency >= 1 && var.capacity_provider.max_concurrency <= 1600)
    error_message = "capacity_provider.memory_per_vcpu must be 2 to 8 and max_concurrency 1 to 1600."
  }

  validation {
    condition     = var.capacity_provider == null ? true : (var.capacity_provider.min_copies == null) == (var.capacity_provider.max_copies == null) && (var.capacity_provider.min_copies == null ? true : var.capacity_provider.min_copies >= 0 && var.capacity_provider.min_copies <= var.capacity_provider.max_copies && var.capacity_provider.max_copies <= 15000)
    error_message = "capacity_provider.min_copies and max_copies go together, 0 to 15000, with min_copies not above max_copies."
  }

  validation {
    condition     = try(var.capacity_provider.gpu_memory, null) == null ? true : contains([3, 6, 12, 16, 24, 48], var.capacity_provider.gpu_memory)
    error_message = "capacity_provider.gpu_memory must be 3, 6, 12, 16, 24 or 48."
  }
}

variable "event_sources" {
  description = "Label to a source that Lambda reads for you. type: sqs, dynamodb, kinesis, msk, kafka (your own servers), mq or documentdb. See Event sources in the README for the fields of each type."
  type = map(object({
    type                    = string
    arn                     = optional(string)
    enabled                 = optional(bool, true)
    kms_key_arn             = optional(string)
    batch_size              = optional(number)
    window_seconds          = optional(number)
    filters                 = optional(list(string), [])
    partial_failures        = optional(bool)
    metrics                 = optional(set(string), [])
    max_concurrency         = optional(number)
    pollers                 = optional(object({ min = number, max = number, group = optional(string) }))
    start                   = optional(string)
    start_time              = optional(string)
    split_on_error          = optional(bool)
    retries                 = optional(number)
    max_age_seconds         = optional(number)
    parallel                = optional(number)
    tumbling_window_seconds = optional(number)
    on_failure              = optional(object({ arn = string, kms_key_arn = optional(string) }))
    topic                   = optional(string)
    consumer_group_id       = optional(string)
    brokers                 = optional(list(string), [])
    login                   = optional(string)
    secret_arn              = optional(string)
    secret_kms_key_arn      = optional(string)
    root_ca_secret_arn      = optional(string)
    subnet_ids              = optional(list(string), [])
    security_group_ids      = optional(list(string), [])
    queue                   = optional(string)
    virtual_host            = optional(string)
    database                = optional(string)
    collection              = optional(string)
    full_document           = optional(bool, false)

    schema_registry = optional(object({
      uri                = string
      validate           = optional(set(string), ["VALUE"])
      format             = optional(string, "JSON")
      login              = optional(string)
      secret_arn         = optional(string)
      root_ca_secret_arn = optional(string)
    }))
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for label in keys(var.event_sources) : can(regex("^[a-z][a-z0-9_-]{0,31}$", label))])
    error_message = "event_sources labels start with a lowercase letter and have at most 32 lowercase letters, digits, - and _."
  }

  validation {
    condition     = alltrue([for source in values(var.event_sources) : contains(["sqs", "dynamodb", "kinesis", "msk", "kafka", "mq", "documentdb"], source.type)])
    error_message = "event_sources type must be sqs, dynamodb, kinesis, msk, kafka, mq or documentdb."
  }

  validation {
    condition = alltrue([for source in values(var.event_sources) : source.type == "kafka" ? source.arn == null : can(regex(lookup({
      sqs        = "^arn:aws[a-z-]*:sqs:[a-z0-9-]+:[0-9]{12}:.+$"
      dynamodb   = "^arn:aws[a-z-]*:dynamodb:[a-z0-9-]+:[0-9]{12}:table/.+/stream/.+$"
      kinesis    = "^arn:aws[a-z-]*:kinesis:[a-z0-9-]+:[0-9]{12}:stream/[A-Za-z0-9_.-]+$"
      msk        = "^arn:aws[a-z-]*:kafka:[a-z0-9-]+:[0-9]{12}:cluster/.+$"
      mq         = "^arn:aws[a-z-]*:mq:[a-z0-9-]+:[0-9]{12}:broker:.+$"
      documentdb = "^arn:aws[a-z-]*:rds:[a-z0-9-]+:[0-9]{12}:cluster:.+$"
    }, source.type, ""), source.arn))])
    error_message = "event_sources arn must be the ARN of the queue, stream, cluster or broker that fits the type. Type kafka has no arn."
  }

  validation {
    condition     = alltrue([for source in values(var.event_sources) : source.batch_size == null ? true : source.batch_size >= 1 && source.batch_size <= (endswith(coalesce(source.arn, "-"), ".fifo") && source.pollers == null ? 10 : 10000)])
    error_message = "event_sources batch_size must be 1 to 10000, or 1 to 10 for a FIFO queue."
  }

  validation {
    condition     = alltrue([for source in values(var.event_sources) : source.window_seconds == null ? true : source.window_seconds >= 0 && source.window_seconds <= 300 && (source.window_seconds == 0 || !endswith(coalesce(source.arn, "-"), ".fifo") || source.pollers != null)])
    error_message = "event_sources window_seconds must be 0 to 300, and a FIFO queue takes it only with pollers."
  }

  validation {
    condition     = alltrue([for source in values(var.event_sources) : source.type != "sqs" || coalesce(source.batch_size, 10) <= 10 || coalesce(source.window_seconds, 0) >= 1])
    error_message = "event_sources of type sqs with a batch_size above 10 need window_seconds of at least 1."
  }

  validation {
    condition     = alltrue([for source in values(var.event_sources) : length(source.filters) <= 10 && alltrue([for filter in source.filters : can(keys(jsondecode(filter))) && length(filter) <= 4096])])
    error_message = "event_sources filters take at most 10 JSON patterns with at most 4096 characters each."
  }

  validation {
    condition     = alltrue([for source in values(var.event_sources) : source.type == "sqs" ? length(setsubtract(source.metrics, ["EventCount"])) == 0 : contains(["dynamodb", "kinesis"], source.type) ? length(setsubtract(source.metrics, ["EventCount"])) == 0 : contains(["msk", "kafka"], source.type) ? length(setsubtract(source.metrics, ["EventCount", "ErrorCount", "KafkaMetrics"])) == 0 : length(source.metrics) == 0])
    error_message = "event_sources metrics: EventCount for sqs, dynamodb and kinesis, also ErrorCount and KafkaMetrics for msk and kafka, and none for mq and documentdb."
  }

  validation {
    condition     = alltrue([for source in values(var.event_sources) : source.max_concurrency == null ? true : source.type == "sqs" && source.pollers == null && source.max_concurrency >= 2 && source.max_concurrency <= 1000])
    error_message = "event_sources max_concurrency is only for sqs without pollers, from 2 to 1000."
  }

  validation {
    condition     = alltrue([for source in values(var.event_sources) : source.pollers == null ? true : contains(["sqs", "msk", "kafka"], source.type) && source.pollers.min >= (source.type == "sqs" ? 2 : 1) && source.pollers.min <= 200 && source.pollers.max >= source.pollers.min && source.pollers.max <= 2000 && (source.pollers.group == null || source.type != "sqs")])
    error_message = "event_sources pollers are for sqs (min 2 to 200), msk and kafka (min 1 to 200), with max from min to 2000. group is only for msk and kafka."
  }

  validation {
    condition     = alltrue([for source in values(var.event_sources) : source.start == null ? true : contains(["dynamodb", "kinesis", "msk", "kafka", "documentdb"], source.type) && contains(source.type == "dynamodb" ? ["LATEST", "TRIM_HORIZON"] : ["LATEST", "TRIM_HORIZON", "AT_TIMESTAMP"], source.start)])
    error_message = "event_sources start must be LATEST, TRIM_HORIZON or, not for dynamodb, AT_TIMESTAMP. sqs and mq have no start."
  }

  validation {
    condition     = alltrue([for source in values(var.event_sources) : (coalesce(source.start, "-") == "AT_TIMESTAMP") == (source.start_time != null) && (source.start_time == null ? true : can(timeadd(source.start_time, "0s")))])
    error_message = "event_sources start_time is needed with start = \"AT_TIMESTAMP\" and only there, such as 2026-01-31T08:00:00Z."
  }

  validation {
    condition     = alltrue([for source in values(var.event_sources) : contains(["dynamodb", "kinesis"], source.type) || (source.parallel == null && source.tumbling_window_seconds == null && ((contains(["msk", "kafka"], source.type) && source.pollers != null) || (source.split_on_error == null && source.retries == null && source.max_age_seconds == null)))])
    error_message = "event_sources split_on_error, retries and max_age_seconds are only for dynamodb, kinesis, and msk and kafka with pollers. parallel and tumbling_window_seconds are only for dynamodb and kinesis."
  }

  validation {
    condition     = alltrue([for source in values(var.event_sources) : (source.retries == null ? true : source.retries >= -1 && source.retries <= 10000) && (source.max_age_seconds == null ? true : source.max_age_seconds == -1 || (source.max_age_seconds >= 60 && source.max_age_seconds <= 604800)) && (source.parallel == null ? true : source.parallel >= 1 && source.parallel <= 10) && (source.tumbling_window_seconds == null ? true : source.tumbling_window_seconds >= 1 && source.tumbling_window_seconds <= 900)])
    error_message = "event_sources limits: retries -1 to 10000, max_age_seconds -1 or 60 to 604800, parallel 1 to 10, tumbling_window_seconds 1 to 900."
  }

  validation {
    condition     = alltrue([for source in values(var.event_sources) : coalesce(source.partial_failures, false) ? contains(["sqs", "dynamodb", "kinesis"], source.type) || (contains(["msk", "kafka"], source.type) && source.pollers != null) : true])
    error_message = "event_sources partial_failures is only for sqs, dynamodb, kinesis, and msk and kafka with pollers."
  }

  validation {
    condition     = alltrue([for source in values(var.event_sources) : source.on_failure == null ? true : can(regex("^arn:aws[a-z-]*:(sqs|sns):[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]+$|^arn:aws[a-z-]*:s3:::[a-z0-9.-]+$", source.on_failure.arn)) && contains(["dynamodb", "kinesis", "msk", "kafka"], source.type)])
    error_message = "event_sources on_failure takes a standard SQS queue, a standard SNS topic or a bucket, for dynamodb, kinesis, msk and kafka. For sqs set a dead-letter queue on the queue."
  }

  validation {
    condition     = alltrue([for source in values(var.event_sources) : contains(["msk", "kafka"], source.type) == (source.topic != null) && (source.consumer_group_id == null || contains(["msk", "kafka"], source.type))])
    error_message = "event_sources topic is needed for msk and kafka and only there, and so is consumer_group_id."
  }

  validation {
    condition     = alltrue([for source in values(var.event_sources) : (source.type == "kafka") == (length(source.brokers) > 0) && alltrue([for broker in source.brokers : can(regex("^[A-Za-z0-9.-]+:[0-9]{1,5}$", broker))]) && (source.type == "kafka" || (length(source.subnet_ids) == 0 && length(source.security_group_ids) == 0 && source.root_ca_secret_arn == null)) && (length(source.subnet_ids) == 0) == (length(source.security_group_ids) == 0)])
    error_message = "event_sources of type kafka need brokers as host:port. subnet_ids, which go together with security_group_ids, and root_ca_secret_arn are only for kafka."
  }

  validation {
    condition     = alltrue([for source in values(var.event_sources) : source.type == "kafka" ? contains(["BASIC_AUTH", "SASL_SCRAM_256_AUTH", "SASL_SCRAM_512_AUTH", "CLIENT_CERTIFICATE_TLS_AUTH"], coalesce(source.login, "-")) : source.type == "msk" ? contains(["IAM", "SASL_SCRAM_512_AUTH", "CLIENT_CERTIFICATE_TLS_AUTH"], coalesce(source.login, "IAM")) : source.login == null])
    error_message = "event_sources login: IAM (default), SASL_SCRAM_512_AUTH or CLIENT_CERTIFICATE_TLS_AUTH for msk. BASIC_AUTH, SASL_SCRAM_256_AUTH, SASL_SCRAM_512_AUTH or CLIENT_CERTIFICATE_TLS_AUTH is needed for kafka. Other types have none."
  }

  validation {
    condition     = alltrue([for source in values(var.event_sources) : (contains(["kafka", "mq", "documentdb"], source.type) || (source.type == "msk" && coalesce(source.login, "IAM") != "IAM")) == (source.secret_arn != null)])
    error_message = "event_sources secret_arn is needed for kafka, mq, documentdb and for msk with another login than IAM, and only there."
  }

  validation {
    condition     = alltrue([for source in values(var.event_sources) : alltrue([for arn in [source.secret_arn, source.root_ca_secret_arn] : arn == null ? true : can(regex("^arn:aws[a-z-]*:secretsmanager:[a-z0-9-]+:[0-9]{12}:secret:.+$", arn))])])
    error_message = "event_sources secret_arn and root_ca_secret_arn must be ARNs of secrets in Secrets Manager."
  }

  validation {
    condition     = alltrue([for source in values(var.event_sources) : source.schema_registry == null ? true : contains(["msk", "kafka"], source.type) && source.pollers != null && can(regex("^(https://.+|arn:aws[a-z-]*:glue:[a-z0-9-]+:[0-9]{12}:registry/.+)$", source.schema_registry.uri))])
    error_message = "event_sources schema_registry is only for msk and kafka with pollers, and uri must be the ARN of a Glue schema registry or the https address of a Confluent one."
  }

  validation {
    condition     = alltrue([for source in values(var.event_sources) : source.schema_registry == null ? true : length(source.schema_registry.validate) > 0 && length(setsubtract(source.schema_registry.validate, ["KEY", "VALUE"])) == 0 && contains(["JSON", "SOURCE"], source.schema_registry.format)])
    error_message = "event_sources schema_registry.validate must be KEY, VALUE or both, and format JSON or SOURCE."
  }

  validation {
    condition     = alltrue([for source in values(var.event_sources) : source.schema_registry == null ? true : (source.schema_registry.login == null) == (source.schema_registry.secret_arn == null) && contains(["BASIC_AUTH", "CLIENT_CERTIFICATE_TLS_AUTH", "OAUTHBEARER_AUTH"], coalesce(source.schema_registry.login, "BASIC_AUTH")) && (startswith(source.schema_registry.uri, "https://") || (source.schema_registry.login == null && source.schema_registry.root_ca_secret_arn == null))])
    error_message = "event_sources schema_registry.login must be BASIC_AUTH, CLIENT_CERTIFICATE_TLS_AUTH or OAUTHBEARER_AUTH, and goes together with secret_arn. A Glue schema registry takes no login and no root_ca_secret_arn: the role is enough."
  }

  validation {
    condition     = alltrue([for source in values(var.event_sources) : source.schema_registry == null ? true : alltrue([for arn in [source.schema_registry.secret_arn, source.schema_registry.root_ca_secret_arn] : arn == null ? true : can(regex("^arn:aws[a-z-]*:secretsmanager:[a-z0-9-]+:[0-9]{12}:secret:.+$", arn))])])
    error_message = "event_sources schema_registry.secret_arn and root_ca_secret_arn must be ARNs of secrets in Secrets Manager."
  }

  validation {
    condition     = alltrue([for source in values(var.event_sources) : (source.type == "mq") == (source.queue != null) && (source.virtual_host == null || source.type == "mq")])
    error_message = "event_sources queue is needed for mq and only there. virtual_host is only for mq."
  }

  validation {
    condition     = alltrue([for source in values(var.event_sources) : (source.type == "documentdb") == (source.database != null) && ((source.collection == null && !source.full_document) || source.type == "documentdb")])
    error_message = "event_sources database is needed for documentdb and only there. collection and full_document are only for documentdb."
  }

  validation {
    condition     = alltrue([for source in values(var.event_sources) : !contains(["mq", "documentdb"], source.type) || var.timeout <= 840])
    error_message = "event_sources of type mq and documentdb need a timeout of at most 840 seconds."
  }
}

variable "async" {
  description = "What happens to calls that do not wait for an answer: max_age_seconds (60 to 21600), retries (0 to 2), on_failure and on_success, each with arn and, if it has another key than the module, kms_key_arn. Both take a standard SQS queue, a standard SNS topic, a function or an event bus, and on_failure also a bucket. With durable, on_failure is the dead-letter queue of the function and takes only a queue or a topic, and on_success is not possible. Null leaves what AWS does."
  type = object({
    max_age_seconds = optional(number, 21600)
    retries         = optional(number, 2)
    on_failure      = optional(object({ arn = string, kms_key_arn = optional(string) }))
    on_success      = optional(object({ arn = string, kms_key_arn = optional(string) }))
  })
  default = null

  validation {
    condition     = var.async == null ? true : var.async.max_age_seconds >= 60 && var.async.max_age_seconds <= 21600 && contains([0, 1, 2], var.async.retries)
    error_message = "async.max_age_seconds must be 60 to 21600 and async.retries 0 to 2."
  }

  validation {
    condition     = try(var.async.on_failure, null) == null ? true : can(regex("^arn:aws[a-z-]*:((sqs|sns):[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]+|s3:::[a-z0-9.-]+|lambda:[a-z0-9-]+:[0-9]{12}:function:.+|events:[a-z0-9-]+:[0-9]{12}:event-bus/.+)$", var.async.on_failure.arn))
    error_message = "async.on_failure.arn must be a standard SQS queue, a standard SNS topic, a bucket, a function or an event bus."
  }

  validation {
    condition     = try(var.async.on_success, null) == null ? true : can(regex("^arn:aws[a-z-]*:((sqs|sns):[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]+|lambda:[a-z0-9-]+:[0-9]{12}:function:.+|events:[a-z0-9-]+:[0-9]{12}:event-bus/.+)$", var.async.on_success.arn))
    error_message = "async.on_success.arn must be a standard SQS queue, a standard SNS topic, a function or an event bus."
  }

  validation {
    condition     = var.durable == null || try(var.async.on_failure, null) == null ? true : can(regex("^arn:aws[a-z-]*:(sqs|sns):", var.async.on_failure.arn))
    error_message = "async.on_failure.arn must be a standard SQS queue or a standard SNS topic with durable, where it is the dead-letter queue of the function."
  }

  validation {
    condition     = var.durable == null || try(var.async.on_success, null) == null
    error_message = "async.on_success does not work with durable: AWS has no destinations for durable functions. Use alerts with SUCCEEDED."
  }
}

variable "invoke_permissions" {
  description = "Label to somebody who may call the function: principal (a service such as events.amazonaws.com, an account ID, or the ARN of a role or user), source_arn and source_account (a service needs one of them), or organization_id with principal * for a whole organization. The modules of this repository that call functions add their own permission."
  type = map(object({
    principal       = string
    source_arn      = optional(string)
    source_account  = optional(string)
    organization_id = optional(string)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for label in keys(var.invoke_permissions) : can(regex("^[a-z][a-z0-9_-]{0,31}$", label))])
    error_message = "invoke_permissions labels start with a lowercase letter and have at most 32 lowercase letters, digits, - and _."
  }

  validation {
    condition     = alltrue([for item in values(var.invoke_permissions) : can(regex("^[a-z0-9.-]+\\.amazonaws\\.com(\\.cn)?$", item.principal)) || can(regex("^([0-9]{12}|arn:aws[a-z-]*:iam::[0-9]{12}:(root|role/.+|user/.+))$", item.principal)) || item.principal == "*"])
    error_message = "invoke_permissions principal must be a service, a 12-digit account ID, the ARN of a role or user, or *."
  }

  validation {
    condition     = alltrue([for item in values(var.invoke_permissions) : (item.principal == "*") == (item.organization_id != null) && (item.organization_id == null ? true : can(regex("^o-[a-z0-9]{10,32}$", item.organization_id)))])
    error_message = "invoke_permissions principal * needs organization_id, and only there. Nobody else may call a function without a limit."
  }

  validation {
    condition     = alltrue([for item in values(var.invoke_permissions) : !can(regex("amazonaws", item.principal)) || item.source_arn != null || item.source_account != null])
    error_message = "invoke_permissions for a service need source_arn or source_account, so that nobody else can use the service to call the function."
  }

  validation {
    condition     = alltrue([for item in values(var.invoke_permissions) : item.principal != "s3.amazonaws.com" || item.source_account != null])
    error_message = "invoke_permissions for s3.amazonaws.com need source_account, because the ARN of a bucket has no account."
  }

  validation {
    condition     = alltrue([for item in values(var.invoke_permissions) : item.source_account == null ? true : can(regex("^[0-9]{12}$", item.source_account))])
    error_message = "invoke_permissions source_account must be a 12-digit account ID."
  }
}

variable "resource_policy" {
  description = "A full policy as JSON in place of invoke_permissions. It replaces every permission on the alias, also those of other modules. Null turns it off."
  type        = string
  default     = null

  validation {
    condition     = var.resource_policy == null ? true : can(jsondecode(var.resource_policy).Statement) && length(var.resource_policy) <= 20480
    error_message = "resource_policy must be a JSON policy with Statement and at most 20480 characters."
  }

  validation {
    condition     = var.resource_policy == null || (length(var.invoke_permissions) == 0 && (var.function_url == null ? true : !var.function_url.public && length(var.function_url.principals) == 0))
    error_message = "resource_policy replaces all permissions, so it does not work with invoke_permissions, function_url.principals or function_url.public. Write them into the policy."
  }
}

variable "function_url" {
  description = "Gives the function its own HTTPS address. principals (label to account ID or ARN of a role or user) may call it with a signature of IAM. public = true lets everybody on the internet call it. stream sends the answer in parts. cors for calls from a browser. Null makes none."
  type = object({
    public     = optional(bool, false)
    principals = optional(map(string), {})
    stream     = optional(bool, false)
    cors = optional(object({
      allow_origins     = set(string)
      allow_methods     = optional(set(string), [])
      allow_headers     = optional(set(string), [])
      expose_headers    = optional(set(string), [])
      allow_credentials = optional(bool, false)
      max_age           = optional(number, 0)
    }))
  })
  default = null

  validation {
    condition     = var.function_url == null ? true : alltrue([for label, principal in var.function_url.principals : can(regex("^[a-z][a-z0-9_-]{0,31}$", label)) && can(regex("^([0-9]{12}|arn:aws[a-z-]*:iam::[0-9]{12}:(root|role/.+|user/.+))$", principal))])
    error_message = "function_url.principals must be a label with an account ID or the ARN of a role or user."
  }

  validation {
    condition     = var.function_url == null ? true : !var.function_url.public || length(var.function_url.principals) == 0
    error_message = "function_url.public lets everybody call it, so principals have no effect. Set one of them."
  }

  validation {
    condition     = try(var.function_url.cors, null) == null ? true : length(var.function_url.cors.allow_origins) >= 1 && var.function_url.cors.max_age >= 0 && var.function_url.cors.max_age <= 86400 && length(setsubtract(var.function_url.cors.allow_methods, ["*", "GET", "PUT", "HEAD", "POST", "PATCH", "DELETE"])) == 0
    error_message = "function_url.cors needs allow_origins, max_age from 0 to 86400, and methods of *, GET, PUT, HEAD, POST, PATCH and DELETE."
  }

  validation {
    condition     = try(var.function_url.cors, null) == null ? true : !(var.function_url.cors.allow_credentials && contains(var.function_url.cors.allow_origins, "*"))
    error_message = "function_url.cors.allow_credentials does not work with the origin *. Name the origins."
  }
}

variable "invocation" {
  description = "Calls the function once after it is made: input as JSON, and triggers, whose change calls it again. every_change = true also calls it at each change and before it is destroyed. tenant_id is the tenant of the call, needed with tenant_isolation. The answer is in the Terraform state, so it must hold no secret. Null calls nothing."
  type = object({
    input        = optional(string, "{}")
    triggers     = optional(map(string), {})
    every_change = optional(bool, false)
    tenant_id    = optional(string)
  })
  default = null

  validation {
    condition     = var.invocation == null ? true : can(jsondecode(var.invocation.input))
    error_message = "invocation.input must be JSON."
  }

  validation {
    condition     = var.invocation == null ? true : var.tenant_isolation == (var.invocation.tenant_id != null)
    error_message = "invocation.tenant_id is needed with tenant_isolation and only there."
  }

  validation {
    condition     = try(var.invocation.tenant_id, null) == null ? true : can(regex("^[a-zA-Z0-9._:/=+@ -]{1,256}$", var.invocation.tenant_id))
    error_message = "invocation.tenant_id must have 1 to 256 letters, digits, spaces and . _ : / = + @ -."
  }
}

variable "release" {
  description = "Moves the traffic to a new version with AWS CodeDeploy, when your pipeline releases the code. type: canary (canary_percent of the calls first, 10 by default, and the rest after wait_minutes), linear (step_percent more, 20 by default, after each wait_minutes) or blue_green (all at once). wait_minutes is 10 by default. It goes back when it fails or when one of alarm_names fires, unless auto_rollback = false. hook_arns: functions that your pipeline calls as a test before or after. alerts: label to an SNS topic (sns_topic_arn, and kms_key_arn of its key) that hears of events: failed, stopped and rolled_back by default, and started and succeeded. Null lets the pipeline move the alias by itself."
  type = object({
    type           = optional(string, "canary")
    canary_percent = optional(number)
    step_percent   = optional(number)
    wait_minutes   = optional(number)
    auto_rollback  = optional(bool, true)
    alarm_names    = optional(set(string), [])
    hook_arns      = optional(map(string), {})

    alerts = optional(map(object({
      sns_topic_arn = string
      kms_key_arn   = optional(string)
      events        = optional(set(string), ["failed", "stopped", "rolled_back"])
    })), {})
  })
  default = null

  validation {
    condition     = var.release == null || (var.code.managed_by == "pipeline" && var.capacity_provider == null)
    error_message = "release needs code.managed_by = \"pipeline\" and no capacity_provider. Terraform moves the alias at once, and a capacity provider has no alias."
  }

  validation {
    condition     = try(var.release == null ? true : contains(["canary", "linear", "blue_green"], var.release.type), false)
    error_message = "release.type must be canary, linear or blue_green. Got \"${try(var.release.type, "null")}\"."
  }

  validation {
    condition     = try(var.release == null ? true : (var.release.canary_percent == null || var.release.type == "canary") && (var.release.step_percent == null || var.release.type == "linear") && (var.release.wait_minutes == null || var.release.type != "blue_green"), false)
    error_message = "release.canary_percent works only with canary, step_percent only with linear, and wait_minutes with both of them."
  }

  validation {
    condition     = try(var.release == null ? true : alltrue([for percent in [coalesce(var.release.canary_percent, 10), coalesce(var.release.step_percent, 20)] : percent >= 1 && percent <= 99 && floor(percent) == percent]), false)
    error_message = "release.canary_percent and step_percent must be whole numbers from 1 to 99."
  }

  validation {
    condition     = try(var.release == null ? true : coalesce(var.release.wait_minutes, 10) >= 1 && floor(coalesce(var.release.wait_minutes, 10)) == coalesce(var.release.wait_minutes, 10) && (var.release.type == "linear" ? ceil(100 / coalesce(var.release.step_percent, 20)) - 1 : 1) * coalesce(var.release.wait_minutes, 10) <= 2880, false)
    error_message = "release.wait_minutes must be a whole number from 1, and all waits together at most 2880 minutes (48 hours)."
  }

  validation {
    condition     = try(var.release == null ? true : length(var.release.alarm_names) <= 50 && alltrue([for name in var.release.alarm_names : length(name) > 0 && !startswith(name, "arn:")]), false)
    error_message = "release.alarm_names takes at most 50 names of CloudWatch alarms, not ARNs."
  }

  validation {
    condition     = try(var.release == null ? true : alltrue([for arn in values(var.release.hook_arns) : can(regex("^arn:aws[a-z-]*:lambda:[a-z0-9-]+:[0-9]{12}:function:[A-Za-z0-9_-]+$", arn))]), false)
    error_message = "release.hook_arns must be ARNs of functions, without a version or alias."
  }

  validation {
    condition     = try(var.release == null ? true : length(var.release.alerts) <= 10 && alltrue([for label, alert in var.release.alerts : can(regex("^[a-z][a-z0-9-]{0,31}$", label)) && length(alert.events) > 0 && length(setsubtract(alert.events, ["started", "succeeded", "failed", "stopped", "rolled_back"])) == 0]), false)
    error_message = "release.alerts takes at most 10 labels of lowercase letters, digits and -, and events of started, succeeded, failed, stopped and rolled_back."
  }

  validation {
    condition     = try(var.release == null ? true : alltrue([for alert in values(var.release.alerts) : can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}$", alert.sns_topic_arn)) && (alert.kms_key_arn == null ? true : can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/.+$", alert.kms_key_arn)))]), false)
    error_message = "release.alerts[*].sns_topic_arn must be the ARN of a standard SNS topic, and kms_key_arn the ARN of a KMS key."
  }
}

variable "deployer" {
  description = "Makes a role for your pipeline that may only release code of this function. principal_arns: roles that may take it. artifacts: bucket_arn, prefix (the name of the function without it) and kms_key_arn of the bucket. repository_arn: the ECR repository to push images to. managed_policy_arns: more policies. Null makes none."
  type = object({
    principal_arns = map(string)
    artifacts = optional(object({
      bucket_arn  = string
      prefix      = optional(string)
      kms_key_arn = optional(string)
    }))
    repository_arn      = optional(object({ arn = string }))
    managed_policy_arns = optional(list(string), [])
  })
  default = null

  validation {
    condition     = var.deployer == null ? true : length(var.deployer.principal_arns) > 0 && alltrue([for arn in values(var.deployer.principal_arns) : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/[A-Za-z0-9+=,.@_/-]+$", arn))])
    error_message = "deployer.principal_arns needs at least one label with the exact ARN of a role, without *."
  }

  validation {
    condition     = try(var.deployer.artifacts, null) == null ? true : can(regex("^arn:aws[a-z-]*:s3:::[a-z0-9.-]+$", var.deployer.artifacts.bucket_arn)) && (var.deployer.artifacts.prefix == null ? true : can(regex("^[A-Za-z0-9!_.()/-]*[A-Za-z0-9!_.()-]$", var.deployer.artifacts.prefix)))
    error_message = "deployer.artifacts needs the ARN of a bucket, and a prefix without / at the end and without *."
  }
}

variable "managed_policy_arns" {
  description = "More policies for the role of the function. Add new ones at the end."
  type        = list(string)
  default     = []
  nullable    = false

  validation {
    condition     = alltrue([for arn in var.managed_policy_arns : can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", arn))])
    error_message = "managed_policy_arns must be ARNs of IAM policies."
  }
}

variable "inline_policies" {
  description = "Name to JSON of own policies for the role of the function. The name lambda is taken."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = alltrue([for name, policy in var.inline_policies : name != "lambda" && can(regex("^[A-Za-z0-9_+=,.@-]{1,128}$", name)) && can(keys(jsondecode(policy)))])
    error_message = "inline_policies must be JSON policies with a name of 1 to 128 letters, digits and _ + = , . @ -, other than lambda."
  }
}

variable "permissions_boundary_arn" {
  description = "Permissions boundary for the roles that the module makes."
  type        = string
  default     = null

  validation {
    condition     = var.permissions_boundary_arn == null ? true : can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", var.permissions_boundary_arn))
    error_message = "permissions_boundary_arn must be null or the ARN of an IAM policy. Got \"${coalesce(var.permissions_boundary_arn, "null")}\"."
  }
}

variable "encryption" {
  description = "customer_key uses your key for the settings, the zip code, the logs, filters and the history of durable runs. aws_key uses keys of AWS. Lambda has no off."
  type        = string
  default     = "customer_key"
  nullable    = false

  validation {
    condition     = contains(["customer_key", "aws_key"], var.encryption)
    error_message = "encryption must be customer_key or aws_key. Got \"${var.encryption}\"."
  }
}

variable "kms_key_arn" {
  description = "ARN or ID of your KMS key in the Region of the function. Needed with customer_key. Make it with security/kms."
  type        = string
  default     = null

  validation {
    condition     = var.kms_key_arn == null ? true : can(regex("^(arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/)?(mrk-[0-9a-f]{32}|[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12})$", var.kms_key_arn))
    error_message = "kms_key_arn is \"${coalesce(var.kms_key_arn, "null")}\". Allowed: a KMS key ARN or key ID, not an alias."
  }

  validation {
    condition     = (var.encryption == "customer_key") == (var.kms_key_arn != null)
    error_message = "kms_key_arn is \"${coalesce(var.kms_key_arn, "null")}\" and encryption is \"${var.encryption}\". Set kms_key_arn with customer_key, and leave it out with aws_key."
  }
}

variable "logs" {
  description = "Lambda always writes logs. retention_in_days, infrequent (cheaper class, without alarms on the text, read only when the log group is made), format JSON or Text, and with JSON the least important level that is kept: app_level (TRACE to FATAL) and system_level (DEBUG, INFO, WARN)."
  type = object({
    retention_in_days = optional(number, 3)
    infrequent        = optional(bool, false)
    format            = optional(string, "JSON")
    app_level         = optional(string)
    system_level      = optional(string)
  })
  default  = {}
  nullable = false

  validation {
    condition     = contains([1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, 3653], var.logs.retention_in_days)
    error_message = "logs.retention_in_days is ${var.logs.retention_in_days}. Allowed: 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, 3653."
  }

  validation {
    condition     = contains(["JSON", "Text"], var.logs.format) && (var.logs.format == "JSON" || (var.logs.app_level == null && var.logs.system_level == null))
    error_message = "logs.format must be JSON or Text, and the levels work only with JSON."
  }

  validation {
    condition     = contains(["TRACE", "DEBUG", "INFO", "WARN", "ERROR", "FATAL"], coalesce(var.logs.app_level, "INFO")) && contains(["DEBUG", "INFO", "WARN"], coalesce(var.logs.system_level, "INFO"))
    error_message = "logs.app_level must be TRACE, DEBUG, INFO, WARN, ERROR or FATAL, and logs.system_level DEBUG, INFO or WARN."
  }
}

variable "alarms" {
  description = "CloudWatch alarms, off by default: set create = true. Keys: errors, throttles, duration (80 percent of timeout), and with the feature that they watch: async_dropped, delivery_failures, recursion_stopped, iterator_age, concurrency, provisioned_spillover and url_errors. disabled skips single keys, thresholds changes them."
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

variable "alerts" {
  description = "Label to a message about durable runs, to an SNS topic that allows events.amazonaws.com. events: FAILED and TIMED_OUT by default, and RUNNING, SUCCEEDED, STOPPED, PAUSING and PAUSED. enabled = false pauses it. Needs durable."
  type = map(object({
    sns_topic_arn = string
    events        = optional(set(string), ["FAILED", "TIMED_OUT"])
    enabled       = optional(bool, true)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for label in keys(var.alerts) : can(regex("^[a-z][a-z0-9-]{0,16}$", label))])
    error_message = "alerts labels start with a lowercase letter and have at most 17 lowercase letters, digits and -."
  }

  validation {
    condition     = alltrue([for alert in values(var.alerts) : can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}$", alert.sns_topic_arn))])
    error_message = "alerts sns_topic_arn must be the ARN of a standard SNS topic."
  }

  validation {
    condition     = alltrue([for alert in values(var.alerts) : length(alert.events) > 0 && length(setsubtract(alert.events, ["RUNNING", "SUCCEEDED", "STOPPED", "FAILED", "TIMED_OUT", "PAUSING", "PAUSED"])) == 0])
    error_message = "alerts events must be at least one of RUNNING, SUCCEEDED, STOPPED, FAILED, TIMED_OUT, PAUSING and PAUSED."
  }

  validation {
    condition     = length(var.alerts) == 0 || var.durable != null
    error_message = "alerts need durable. Lambda sends no events for other functions, so use alarms."
  }
}
