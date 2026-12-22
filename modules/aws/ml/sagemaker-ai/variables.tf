variable "application" {
  description = "Application name. First part of the rendered name <application>-<environment>-<name>, which names the domain, model, endpoint configuration and endpoint. Letters, digits and hyphens only (SageMaker name characters)."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9-]+$", var.application))
    error_message = "application is \"${var.application}\". Allowed: letters, digits and hyphens (SageMaker name characters)."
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
  description = "Name part of the rendered name <application>-<environment>-<name>. Letters, digits and hyphens only. The rendered name is at most 56 characters, so the model and endpoint configuration names (suffixes -model and -config) stay within the 63-character SageMaker limit."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9-]+$", var.name))
    error_message = "name is \"${var.name}\". Allowed: letters, digits and hyphens (SageMaker name characters)."
  }

  validation {
    condition     = length("${var.application}-${var.environment}-${var.name}") <= 56
    error_message = "The rendered name \"${var.application}-${var.environment}-${var.name}\" has ${length("${var.application}-${var.environment}-${var.name}")} characters. Allowed: at most 56, so the -model and -config suffixes fit the 63-character SageMaker limit. Shorten application or name."
  }
}

variable "tags" {
  description = "Caller tags merged under the four mandatory tags on every resource and passed to the alarm child. At most 46. Provider default_tags count against the same 50-tag AWS limit."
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
  description = "ARN of the customer managed KMS key. It encrypts the domain's EFS home storage and the endpoint's storage volumes. Required. Create the key with security/kms at the root of your stack and pass its arn. Aliases are not accepted."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-)?[0-9a-f-]+$", var.kms_key_arn))
    error_message = "kms_key_arn must be a KMS key ARN or key ID. Aliases and AWS managed keys are not accepted. Got \"${var.kms_key_arn}\"."
  }
}

variable "network" {
  description = "VPC placement. Required: every resource in this module runs in the VPC and the domain is VpcOnly (no internet access path is created). subnet_ids are private subnets in one VPC, at least two AZs recommended. security_group_ids must be non-empty when endpoint.create is true; the endpoint and domain users are admitted by these groups only."
  type = object({
    vpc_id             = string
    subnet_ids         = list(string)
    security_group_ids = optional(list(string), [])
  })
  nullable = false

  validation {
    condition     = can(regex("^vpc-[0-9a-f]{8}([0-9a-f]{9})?$", var.network.vpc_id))
    error_message = "network.vpc_id is \"${var.network.vpc_id}\". Allowed: a VPC ID (vpc-<8 or 17 hex characters>)."
  }

  validation {
    condition     = length(var.network.subnet_ids) >= 1 && length(var.network.subnet_ids) <= 16 && alltrue([for id in var.network.subnet_ids : can(regex("^subnet-[0-9a-f]{8}([0-9a-f]{9})?$", id))])
    error_message = "network.subnet_ids must hold 1 to 16 subnet IDs (subnet-<8 or 17 hex characters>). Got ${jsonencode(var.network.subnet_ids)}."
  }

  validation {
    condition     = alltrue([for id in var.network.security_group_ids : can(regex("^sg-[0-9a-f]{8}([0-9a-f]{9})?$", id))]) && length(var.network.security_group_ids) <= 5
    error_message = "network.security_group_ids must hold at most 5 security group IDs (sg-<8 or 17 hex characters>). Got ${jsonencode(var.network.security_group_ids)}."
  }

  validation {
    condition     = !var.endpoint.create || length(var.network.security_group_ids) >= 1
    error_message = "endpoint.create is true but network.security_group_ids is empty. Allowed: at least one security group ID for the endpoint's VPC configuration."
  }
}

variable "domain" {
  description = "SageMaker AI domain, off by default. create = true creates it. auth_mode is IAM or SSO. execution_role_arn is the default execution role of user profiles, an IAM role created by the caller. The home file system is retained on domain deletion."
  type = object({
    create             = optional(bool, false)
    auth_mode          = optional(string, "IAM")
    execution_role_arn = optional(string, null)
  })
  default  = {}
  nullable = false

  validation {
    condition     = contains(["IAM", "SSO"], var.domain.auth_mode)
    error_message = "domain.auth_mode is \"${var.domain.auth_mode}\". Allowed: IAM or SSO."
  }

  validation {
    condition     = var.domain.execution_role_arn == null || can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/[A-Za-z0-9+=,.@_/-]+$", coalesce(var.domain.execution_role_arn, "null")))
    error_message = "domain.execution_role_arn is \"${coalesce(var.domain.execution_role_arn, "null")}\". Allowed: null or an IAM role ARN."
  }

  validation {
    condition     = !var.domain.create || var.domain.execution_role_arn != null
    error_message = "domain.create is true but domain.execution_role_arn is null. Allowed: an IAM role ARN for the domain's default user execution role."
  }

  validation {
    condition     = var.domain.create || var.endpoint.create
    error_message = "Neither domain.create nor endpoint.create is true, so the module creates nothing. Set one of them to true."
  }
}

variable "endpoint" {
  description = "Real-time inference endpoint, off by default. create = true creates a model, an endpoint configuration and an endpoint. model.image_uri is an ECR image, model.model_data_url is the S3 URI of the model.tar.gz, and model.environment holds non-secret container settings only. execution_role_arn is the IAM role the endpoint assumes, created by the caller. enable_network_isolation (default true) stops the container making outbound calls."
  type = object({
    create                   = optional(bool, false)
    execution_role_arn       = optional(string, null)
    instance_type            = optional(string, "ml.m5.large")
    instance_count           = optional(number, 1)
    enable_network_isolation = optional(bool, true)
    model = optional(object({
      image_uri      = string
      model_data_url = string
      environment    = optional(map(string), {})
    }), null)
  })
  default  = {}
  nullable = false

  validation {
    condition     = !var.endpoint.create || var.endpoint.model != null
    error_message = "endpoint.create is true but endpoint.model is null. Allowed: a model object with image_uri, model_data_url and optional environment."
  }

  validation {
    condition     = !var.endpoint.create || var.endpoint.execution_role_arn != null
    error_message = "endpoint.create is true but endpoint.execution_role_arn is null. Allowed: an IAM role ARN the endpoint assumes."
  }

  validation {
    condition     = var.endpoint.execution_role_arn == null || can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/[A-Za-z0-9+=,.@_/-]+$", coalesce(var.endpoint.execution_role_arn, "null")))
    error_message = "endpoint.execution_role_arn is \"${coalesce(var.endpoint.execution_role_arn, "null")}\". Allowed: null or an IAM role ARN."
  }

  validation {
    condition     = can(regex("^ml\\.[a-z0-9]+\\.[a-z0-9]+$", var.endpoint.instance_type))
    error_message = "endpoint.instance_type is \"${var.endpoint.instance_type}\". Allowed: a SageMaker instance type such as ml.m5.large."
  }

  validation {
    condition     = var.endpoint.instance_count == floor(var.endpoint.instance_count) && var.endpoint.instance_count >= 1 && var.endpoint.instance_count <= 100
    error_message = "endpoint.instance_count is ${var.endpoint.instance_count}. Allowed: a whole number from 1 to 100."
  }

  validation {
    condition     = var.endpoint.model == null || can(regex("^[0-9]{12}\\.dkr\\.ecr\\.[a-z0-9-]+\\.amazonaws\\.com(\\.cn)?/[a-z0-9._/-]+(:[A-Za-z0-9._-]+|@sha256:[0-9a-f]{64})$", try(var.endpoint.model.image_uri, "")))
    error_message = "endpoint.model.image_uri must be an ECR image URI (<account>.dkr.ecr.<region>.amazonaws.com/<repo>:<tag> or @sha256:<digest>). Other registries are not accepted."
  }

  validation {
    condition     = var.endpoint.model == null || can(regex("^s3://[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]/.+\\.tar\\.gz$", try(var.endpoint.model.model_data_url, "")))
    error_message = "endpoint.model.model_data_url must be an S3 URI of a .tar.gz model artifact (s3://<bucket>/<key>.tar.gz)."
  }
}

variable "alarms" {
  description = "CloudWatch alarms on the endpoint, off by default. create = true needs endpoint.create. sns_topic_arn receives notifications. disabled skips keys: endpoint_5xx, endpoint_model_latency. thresholds overrides a key: endpoint_5xx (invocation 5XX errors per 5 minutes, default 0), endpoint_model_latency (microseconds, average, default 60000000 = 60 seconds)."
  type = object({
    create        = optional(bool, false)
    sns_topic_arn = optional(string, null)
    disabled      = optional(set(string), [])
    thresholds    = optional(map(number), {})
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.alarms.sns_topic_arn == null || can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}(\\.fifo)?$", coalesce(var.alarms.sns_topic_arn, "null")))
    error_message = "alarms.sns_topic_arn is \"${coalesce(var.alarms.sns_topic_arn, "null")}\". Allowed: null or an SNS topic ARN."
  }

  validation {
    condition     = alltrue([for key in var.alarms.disabled : contains(["endpoint_5xx", "endpoint_model_latency"], key)])
    error_message = "alarms.disabled has unknown keys ${jsonencode([for key in var.alarms.disabled : key if !contains(["endpoint_5xx", "endpoint_model_latency"], key)])}. Allowed: endpoint_5xx, endpoint_model_latency."
  }

  validation {
    condition     = alltrue([for key in keys(var.alarms.thresholds) : contains(["endpoint_5xx", "endpoint_model_latency"], key)])
    error_message = "alarms.thresholds has unknown keys ${jsonencode([for key in keys(var.alarms.thresholds) : key if !contains(["endpoint_5xx", "endpoint_model_latency"], key)])}. Allowed: endpoint_5xx, endpoint_model_latency."
  }

  validation {
    condition     = alltrue([for threshold in values(var.alarms.thresholds) : threshold > 0])
    error_message = "alarms.thresholds ${jsonencode({ for key, threshold in var.alarms.thresholds : key => threshold if threshold <= 0 })} are not positive. Allowed: a threshold greater than 0."
  }

  validation {
    condition     = !var.alarms.create || var.endpoint.create
    error_message = "alarms.create is true but endpoint.create is false. Alarms watch the endpoint, so create the endpoint or set alarms.create = false."
  }
}
