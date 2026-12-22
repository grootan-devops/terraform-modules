variable "application" {
  description = "Application name. First part of every resource name <application>-<environment>-<name>, and the Application tag. Letters, digits, hyphens and underscores."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_-]+$", var.application))
    error_message = "application is \"${var.application}\". Allowed: one or more letters, digits, hyphens or underscores."
  }
}

variable "environment" {
  description = "Environment label: dev, staging or prod. A label only; no default depends on it."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "environment is \"${var.environment}\". Allowed values: dev, staging, prod."
  }
}

variable "name" {
  description = "Name part. Crawlers, jobs and connections are named <application>-<environment>-<name>-<key>, and the security configuration <application>-<environment>-<name>-security. Letters, digits, hyphens and underscores; the rendered name is at most 100 characters so the suffixes fit the 255-character Glue limit."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_-]+$", var.name))
    error_message = "name is \"${var.name}\". Allowed: one or more letters, digits, hyphens or underscores."
  }

  validation {
    condition     = length("${var.application}-${var.environment}-${var.name}") <= 100
    error_message = "The rendered name \"${var.application}-${var.environment}-${var.name}\" has ${length("${var.application}-${var.environment}-${var.name}")} characters. Allowed: at most 100. Shorten name or application."
  }
}

variable "tags" {
  description = "Caller tags merged under the four mandatory tags on crawlers, jobs and connections. At most 46. Provider default_tags count against the same 50-tag AWS limit."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(var.tags) <= 46
    error_message = "tags has ${length(var.tags)} entries. Allowed: at most 46 (AWS allows 50 per resource and the module adds 4)."
  }

  validation {
    condition     = alltrue([for key in keys(var.tags) : !startswith(lower(key), "aws:")])
    error_message = "tags keys ${jsonencode([for key in keys(var.tags) : key if startswith(lower(key), "aws:")])} use the reserved aws: prefix. Allowed: keys that do not start with aws: in any casing."
  }
}

variable "kms_key_arn" {
  description = "ARN or key ID of the customer managed KMS key. It encrypts the Data Catalog (SSE-KMS and connection passwords), crawler and job CloudWatch logs and S3 writes. Required. Create the key with security/kms at the root of your stack and pass its arn. Aliases are not accepted."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-)?[0-9a-f-]+$", var.kms_key_arn)) || can(regex("^[0-9a-f-]{36}$|^mrk-[0-9a-f]{32}$", var.kms_key_arn))
    error_message = "kms_key_arn must be a KMS key ARN or key ID. Aliases and AWS managed keys are not accepted."
  }
}

variable "service_role_arn" {
  description = "ARN of the IAM role that crawlers and jobs assume. Required. The caller creates it; it must trust glue.amazonaws.com and carry the policy described in the README. The module creates no role."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/[A-Za-z0-9+=,.@_/-]+$", var.service_role_arn))
    error_message = "service_role_arn is \"${var.service_role_arn}\". Allowed: an IAM role ARN arn:<partition>:iam::<12-digit account>:role/<path and name>."
  }
}

variable "catalog_databases" {
  description = "Data Catalog databases keyed by database name. Key: lowercase letters, digits and underscores, at most 255 characters (Glue rule). Each value: optional description, location_uri (S3 URI) and parameters."
  type = map(object({
    description  = optional(string)
    location_uri = optional(string)
    parameters   = optional(map(string), {})
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in keys(var.catalog_databases) : can(regex("^[a-z0-9_]{1,255}$", key))])
    error_message = "catalog_databases keys ${jsonencode([for key in keys(var.catalog_databases) : key if !can(regex("^[a-z0-9_]{1,255}$", key))])} are invalid. Allowed: lowercase letters, digits and underscores, 1 to 255 characters."
  }

  validation {
    condition     = alltrue([for database in values(var.catalog_databases) : database.location_uri == null || can(regex("^s3://[a-z0-9][a-z0-9.-]{1,61}[a-z0-9](/.*)?$", database.location_uri))])
    error_message = "A catalog_databases location_uri is not an S3 URI. Allowed: s3://<bucket>[/prefix]."
  }
}

variable "crawlers" {
  description = "Glue crawlers keyed by a short name (crawler name <application>-<environment>-<name>-<key>). Each crawler reads S3 targets into database_name. schedule is an optional cron expression. delete_behavior, update_behavior and recrawl_behavior take the Glue enum values."
  type = map(object({
    database_name = string
    s3_targets = list(object({
      path        = string
      exclusions  = optional(list(string), [])
      sample_size = optional(number)
    }))
    schedule         = optional(string)
    table_prefix     = optional(string)
    delete_behavior  = optional(string, "DEPRECATE_IN_DATABASE")
    update_behavior  = optional(string, "UPDATE_IN_DATABASE")
    recrawl_behavior = optional(string, "CRAWL_EVERYTHING")
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in keys(var.crawlers) : can(regex("^[a-z0-9-]{1,64}$", key))])
    error_message = "crawlers keys ${jsonencode([for key in keys(var.crawlers) : key if !can(regex("^[a-z0-9-]{1,64}$", key))])} are invalid. Allowed: lowercase letters, digits and hyphens, 1 to 64 characters."
  }

  validation {
    condition     = alltrue([for crawler in values(var.crawlers) : can(regex("^[a-z0-9_]{1,255}$", crawler.database_name))])
    error_message = "A crawlers database_name is invalid. Allowed: lowercase letters, digits and underscores, 1 to 255 characters."
  }

  validation {
    condition     = alltrue([for crawler in values(var.crawlers) : length(crawler.s3_targets) >= 1 && alltrue([for target in crawler.s3_targets : can(regex("^s3://[a-z0-9][a-z0-9.-]{1,61}[a-z0-9](/.*)?$", target.path))])])
    error_message = "Each crawler needs at least one s3_targets entry, and each path must be an s3:// URI."
  }

  validation {
    condition     = alltrue([for crawler in values(var.crawlers) : contains(["DELETE_FROM_DATABASE", "DEPRECATE_IN_DATABASE", "LOG"], crawler.delete_behavior)])
    error_message = "A crawlers delete_behavior is invalid. Allowed: DELETE_FROM_DATABASE, DEPRECATE_IN_DATABASE or LOG."
  }

  validation {
    condition     = alltrue([for crawler in values(var.crawlers) : contains(["UPDATE_IN_DATABASE", "LOG"], crawler.update_behavior)])
    error_message = "A crawlers update_behavior is invalid. Allowed: UPDATE_IN_DATABASE or LOG."
  }

  validation {
    condition     = alltrue([for crawler in values(var.crawlers) : contains(["CRAWL_EVERYTHING", "CRAWL_NEW_FOLDERS_ONLY"], crawler.recrawl_behavior)])
    error_message = "A crawlers recrawl_behavior is invalid. Allowed: CRAWL_EVERYTHING or CRAWL_NEW_FOLDERS_ONLY."
  }
}

variable "jobs" {
  description = "Glue jobs keyed by a short name (job name <application>-<environment>-<name>-<key>). command_name glueetl (batch) or gluestreaming. worker_type is a Glue worker type. execution_class FLEX is for glueetl only. default_arguments are plain job arguments: secret-like keys are rejected, because secrets belong in Secrets Manager. connections are keys of the connections input."
  type = map(object({
    script_location     = string
    command_name        = optional(string, "glueetl")
    glue_version        = optional(string, "5.0")
    worker_type         = optional(string, "G.1X")
    number_of_workers   = optional(number, 2)
    timeout_minutes     = optional(number, 60)
    max_retries         = optional(number, 0)
    max_concurrent_runs = optional(number, 1)
    execution_class     = optional(string, "STANDARD")
    default_arguments   = optional(map(string), {})
    connections         = optional(list(string), [])
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in keys(var.jobs) : can(regex("^[a-z0-9-]{1,64}$", key))])
    error_message = "jobs keys ${jsonencode([for key in keys(var.jobs) : key if !can(regex("^[a-z0-9-]{1,64}$", key))])} are invalid. Allowed: lowercase letters, digits and hyphens, 1 to 64 characters."
  }

  validation {
    condition     = alltrue([for job in values(var.jobs) : can(regex("^s3://[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]/.+$", job.script_location))])
    error_message = "A jobs script_location is not an s3:// object URI. Allowed: s3://<bucket>/<key>."
  }

  validation {
    condition     = alltrue([for job in values(var.jobs) : contains(["glueetl", "gluestreaming"], job.command_name)])
    error_message = "A jobs command_name is invalid. Allowed: glueetl or gluestreaming."
  }

  validation {
    condition     = alltrue([for job in values(var.jobs) : contains(["G.025X", "G.1X", "G.2X", "G.4X", "G.8X", "G.12X", "G.16X", "Z.2X"], job.worker_type)])
    error_message = "A jobs worker_type is invalid. Allowed: G.025X, G.1X, G.2X, G.4X, G.8X, G.12X, G.16X or Z.2X."
  }

  validation {
    condition     = alltrue([for job in values(var.jobs) : job.number_of_workers >= 2 && floor(job.number_of_workers) == job.number_of_workers])
    error_message = "A jobs number_of_workers is invalid. Allowed: a whole number of 2 or more."
  }

  validation {
    condition     = alltrue([for job in values(var.jobs) : job.timeout_minutes >= 1 && job.timeout_minutes <= 2880 && floor(job.timeout_minutes) == job.timeout_minutes])
    error_message = "A jobs timeout_minutes is invalid. Allowed: a whole number from 1 to 2880."
  }

  validation {
    condition     = alltrue([for job in values(var.jobs) : job.max_retries >= 0 && job.max_retries <= 10 && floor(job.max_retries) == job.max_retries])
    error_message = "A jobs max_retries is invalid. Allowed: a whole number from 0 to 10."
  }

  validation {
    condition     = alltrue([for job in values(var.jobs) : job.max_concurrent_runs >= 1 && floor(job.max_concurrent_runs) == job.max_concurrent_runs])
    error_message = "A jobs max_concurrent_runs is invalid. Allowed: a whole number of 1 or more."
  }

  validation {
    condition     = alltrue([for job in values(var.jobs) : contains(["STANDARD", "FLEX"], job.execution_class)])
    error_message = "A jobs execution_class is invalid. Allowed: STANDARD or FLEX."
  }

  validation {
    condition     = alltrue([for job in values(var.jobs) : job.execution_class == "STANDARD" || job.command_name == "glueetl"])
    error_message = "A jobs execution_class is FLEX on a gluestreaming job. Allowed: FLEX only with command_name glueetl."
  }

  validation {
    condition     = alltrue([for job in values(var.jobs) : alltrue([for argument in keys(job.default_arguments) : !can(regex("(?i)password|secret|token", argument))])])
    error_message = "A jobs default_arguments key looks like a secret (password, secret or token). Allowed: plain arguments only; store credentials in Secrets Manager and reference the ARN."
  }
}

variable "connections" {
  description = "JDBC connections keyed by a short name (connection name <application>-<environment>-<name>-<key>). jdbc_url must start with jdbc:. secret_arn is a Secrets Manager secret ARN that holds the user name and password; the module passes only the ARN (SECRET_ID). subnet_id, security_group_ids and availability_zone describe the VPC placement when the database is private."
  type = map(object({
    jdbc_url           = string
    secret_arn         = string
    description        = optional(string)
    enforce_ssl        = optional(bool, true)
    subnet_id          = optional(string)
    security_group_ids = optional(list(string), [])
    availability_zone  = optional(string)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in keys(var.connections) : can(regex("^[a-z0-9-]{1,64}$", key))])
    error_message = "connections keys ${jsonencode([for key in keys(var.connections) : key if !can(regex("^[a-z0-9-]{1,64}$", key))])} are invalid. Allowed: lowercase letters, digits and hyphens, 1 to 64 characters."
  }

  validation {
    condition     = alltrue([for connection in values(var.connections) : can(regex("^jdbc:[a-z0-9]+://[^\\s]+$", connection.jdbc_url))])
    error_message = "A connections jdbc_url is invalid. Allowed: a JDBC URL that starts with jdbc:<engine>://."
  }

  validation {
    condition     = alltrue([for connection in values(var.connections) : can(regex("^arn:aws[a-z-]*:secretsmanager:[a-z0-9-]+:[0-9]{12}:secret:.+$", connection.secret_arn))])
    error_message = "A connections secret_arn is invalid. Allowed: a Secrets Manager secret ARN. Do not pass a user name or password."
  }

  validation {
    condition     = alltrue([for connection in values(var.connections) : connection.subnet_id != null || length(connection.security_group_ids) == 0])
    error_message = "A connections security_group_ids is set without subnet_id. Allowed: security groups only with a subnet_id."
  }
}
