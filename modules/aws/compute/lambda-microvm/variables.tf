variable "application" {
  description = "First part of the name <application>-<environment>-<name>. Letters, digits, _ and -. A change makes a new image."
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
  description = "Last part of the name <application>-<environment>-<name>. Letters, digits, _ and -. A change makes a new image."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_-]+$", var.name))
    error_message = "name must be non-empty and have only letters, digits, _ and -. Got \"${var.name}\"."
  }

  validation {
    condition     = length("${var.application}-${var.environment}-${var.name}") <= 64
    error_message = "<application>-<environment>-<name> must be at most 64 characters. Got ${length("${var.application}-${var.environment}-${var.name}")}."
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
  description = "Encryption of the log group: customer_key uses kms_key_arn, aws_key uses the key of AWS. The image itself always uses a key of AWS, because the provider cannot set another one yet."
  type        = string
  default     = "customer_key"
  nullable    = false

  validation {
    condition     = contains(["customer_key", "aws_key"], var.encryption)
    error_message = "encryption must be customer_key or aws_key. Got \"${var.encryption}\"."
  }
}

variable "kms_key_arn" {
  description = "ARN of your KMS key for the log group. Needed only with logs.create and encryption customer_key. Its policy must allow CloudWatch Logs. Create it with security/kms."
  type        = string
  default     = null

  validation {
    condition     = var.kms_key_arn == null ? true : can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-[0-9a-f]{32}|[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12})$", var.kms_key_arn))
    error_message = "kms_key_arn must be the ARN of a KMS key, not an alias. Got \"${coalesce(var.kms_key_arn, "null")}\"."
  }

  validation {
    condition     = var.logs.create ? (var.encryption == "customer_key") == (var.kms_key_arn != null) : var.encryption == "customer_key" || var.kms_key_arn == null
    error_message = "With logs.create, kms_key_arn is needed with encryption customer_key. It must be left out with aws_key."
  }
}

variable "code" {
  description = "Your app: a .zip in S3 with a Dockerfile. A new key builds a new version of the image. A new file under the same key is not noticed. kms_key_arn is the key of the file, when it has a key of yours."
  type = object({
    bucket      = string
    key         = string
    kms_key_arn = optional(string, null)
  })
  nullable = false

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]$", var.code.bucket)) && can(regex("^[^\\s*?]+$", var.code.key)) && length(var.code.key) <= 1024
    error_message = "code needs the name of a bucket, not its ARN, and the key of a .zip without spaces, * and ?. Got \"${var.code.bucket}\" and \"${var.code.key}\"."
  }

  validation {
    condition     = try(var.code.kms_key_arn == null ? true : can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/.+$", var.code.kms_key_arn)), false)
    error_message = "code.kms_key_arn must be null or the ARN of a KMS key, not an alias."
  }
}

variable "description" {
  description = "Text about this version of the image."
  type        = string
  default     = null
}

variable "base_image" {
  description = "Operating system under your app. name is a managed base image of Lambda, version is one of its versions. Null takes the newest version at each build, which has the newest security updates."
  type = object({
    name    = optional(string, "al2023-1")
    version = optional(string, null)
  })
  default  = {}
  nullable = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_-]+$", var.base_image.name)) && try(var.base_image.version == null ? true : can(regex("^[0-9]+(\\.[0-9]+)?$", var.base_image.version)), false)
    error_message = "base_image.name must be the name of a managed base image, such as al2023-1, and version null or a version such as 3."
  }
}

variable "environment_variables" {
  description = "Settings of your app, the same for all MicroVMs of the image. At most 100. Not for secrets: they are in the snapshot. Your app gives each MicroVM its own values with runHookPayload when it starts one."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(var.environment_variables) <= 100 && alltrue([for key, value in var.environment_variables : can(regex("^[^\\s]{1,256}$", key)) && length(value) <= 4096])
    error_message = "environment_variables takes at most 100 entries, with names of 1 to 256 characters without spaces and values up to 4096 characters."
  }
}

variable "all_os_capabilities" {
  description = "Gives the app all Linux capabilities inside its MicroVM, for example to mount file systems or to run containers. Other MicroVMs are not touched."
  type        = bool
  default     = false
  nullable    = false
}

variable "ecr_repository_arns" {
  description = "Private ECR repositories of this account that the Dockerfile uses in FROM. The build role may read only these."
  type        = list(string)
  default     = []
  nullable    = false

  validation {
    condition     = alltrue([for arn in var.ecr_repository_arns : can(regex("^arn:aws[a-z-]*:ecr:[a-z0-9-]+:[0-9]{12}:repository/[a-z0-9/._-]+$", arn))])
    error_message = "ecr_repository_arns must be ARNs of ECR repositories."
  }
}

variable "build_role" {
  description = "Rights while the image is built. The module makes a role that reads only the code, the key of the code, ecr_repository_arns and, with logs.create, writes the logs. managed_policy_arns and inline_policies (name to JSON) add rights. arn uses a role of yours in its place, which Lambda must be allowed to assume."
  type = object({
    arn                 = optional(string, null)
    managed_policy_arns = optional(list(string), [])
    inline_policies     = optional(map(string), {})
  })
  default = null

  validation {
    condition     = var.build_role == null ? true : (var.build_role.arn == null) == (length(var.build_role.managed_policy_arns) + length(var.build_role.inline_policies) > 0) && (var.build_role.arn == null || can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/.+$", var.build_role.arn)))
    error_message = "build_role needs either arn, the ARN of an IAM role, or managed_policy_arns and inline_policies for the role of the module: it changes no role that it did not make."
  }

  validation {
    condition     = alltrue([for arn in var.build_role == null ? [] : var.build_role.managed_policy_arns : can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", arn))])
    error_message = "build_role.managed_policy_arns must be ARNs of IAM policies."
  }

  validation {
    condition     = alltrue([for name, policy in var.build_role == null ? {} : var.build_role.inline_policies : !contains(["build-image", "write-logs"], name) && can(jsondecode(policy).Statement)])
    error_message = "build_role.inline_policies must be JSON policies with a Statement, and the names build-image, write-logs belong to the module."
  }
}

variable "execution_role" {
  description = "Rights of your app while it runs. The module makes a role that can only write its own logs, when logs.create is true. managed_policy_arns and inline_policies (name to JSON) give rights. arn uses a role of yours in its place, which Lambda must be allowed to assume."
  type = object({
    arn                 = optional(string, null)
    managed_policy_arns = optional(list(string), [])
    inline_policies     = optional(map(string), {})
  })
  default = null

  validation {
    condition     = var.execution_role == null ? true : (var.execution_role.arn == null) == (length(var.execution_role.managed_policy_arns) + length(var.execution_role.inline_policies) > 0) && (var.execution_role.arn == null || can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/.+$", var.execution_role.arn)))
    error_message = "execution_role needs either arn, the ARN of an IAM role, or managed_policy_arns and inline_policies for the role of the module: it changes no role that it did not make."
  }

  validation {
    condition     = alltrue([for arn in var.execution_role == null ? [] : var.execution_role.managed_policy_arns : can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", arn))])
    error_message = "execution_role.managed_policy_arns must be ARNs of IAM policies."
  }

  validation {
    condition     = alltrue([for name, policy in var.execution_role == null ? {} : var.execution_role.inline_policies : !contains(["write-logs"], name) && can(jsondecode(policy).Statement)])
    error_message = "execution_role.inline_policies must be JSON policies with a Statement, and the names write-logs belong to the module."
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

variable "network" {
  description = "Way into your VPC, off by default. The module makes a network connector in subnet_ids (at least two zones) with security_group_ids, or uses the one in connector. All outgoing traffic of the MicroVMs then goes through the VPC, so it needs a NAT gateway for the internet. for_build = true also builds the image through it. ipv6 also gives IPv6 addresses. operator_policy_arns are more policies for the role of the connector. Your app must name the connector when it starts a MicroVM, see connector_arn."
  type = object({
    subnet_ids           = optional(list(string), [])
    security_group_ids   = optional(list(string), [])
    ipv6                 = optional(bool, false)
    for_build            = optional(bool, false)
    operator_policy_arns = optional(list(string), [])
    connector            = optional(object({ arn = string }), null)
  })
  default = null

  validation {
    condition     = var.network == null ? true : var.network.connector != null ? length(var.network.subnet_ids) + length(var.network.security_group_ids) + length(var.network.operator_policy_arns) == 0 && !var.network.ipv6 : length(var.network.subnet_ids) >= 2 && length(var.network.security_group_ids) >= 1
    error_message = "network needs at least two subnet_ids and one of security_group_ids, or only connector."
  }

  validation {
    condition     = var.network == null ? true : alltrue(concat([for id in var.network.subnet_ids : can(regex("^subnet-[0-9a-f]{8,17}$", id))], [for id in var.network.security_group_ids : can(regex("^sg-[0-9a-f]{8,17}$", id))]))
    error_message = "network.subnet_ids must be subnet IDs, subnet-..., and security_group_ids security group IDs, sg-..."
  }

  validation {
    condition     = try(var.network.connector, null) == null ? true : can(regex("^arn:aws[a-z-]*:lambda:[a-z0-9-]+:[0-9]{12}:network-connector:[A-Za-z0-9_-]+(:[0-9]+)?$", var.network.connector.arn))
    error_message = "network.connector.arn must be the ARN of a connector, with or without a version at the end."
  }

  validation {
    condition     = var.network == null ? true : alltrue([for arn in var.network.operator_policy_arns : can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", arn))])
    error_message = "network.operator_policy_arns must be ARNs of IAM policies."
  }
}

variable "logs" {
  description = "Logs of the builds and of the MicroVMs, off by default. The module makes the log group /aws/lambda-microvms/<name of the image>, with the encryption of the module, and keeps it for retention_in_days. Without it a failed build gives no details."
  type = object({
    create            = optional(bool, false)
    retention_in_days = optional(number, 3)
  })
  default  = {}
  nullable = false

  validation {
    condition     = contains([0, 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, 3653], var.logs.retention_in_days)
    error_message = "logs.retention_in_days must be a retention of CloudWatch Logs, such as 1, 3, 7, 30, 90 or 365, or 0 for never expire. Got ${var.logs.retention_in_days}."
  }
}
