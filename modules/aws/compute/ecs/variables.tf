variable "application" {
  description = "Application name. First part of every rendered name and the Application tag. Letters, digits, hyphens and underscores."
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
  description = "Name part. The cluster is <application>-<environment>-<name>; services are <cluster>-<service key>. Letters, digits, hyphens and underscores. Validated, not truncated."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_-]+$", var.name))
    error_message = "name is \"${var.name}\". Allowed: one or more letters, digits, hyphens or underscores."
  }

  validation {
    condition     = length("${var.application}-${var.environment}-${var.name}") <= 200
    error_message = "The rendered cluster name has ${length("${var.application}-${var.environment}-${var.name}")} characters. Allowed: at most 200, so a service name with its key fits in 255. Shorten application or name."
  }
}

variable "tags" {
  description = "Caller tags merged under the four mandatory tags. At most 46. Provider default_tags count against the same 50-tag AWS limit."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(var.tags) <= 46
    error_message = "tags has ${length(var.tags)} entries. Allowed: at most 46."
  }

  validation {
    condition     = alltrue([for key in keys(var.tags) : !startswith(lower(key), "aws:")])
    error_message = "tags keys use the reserved aws: prefix. Allowed: keys that do not start with aws: in any casing."
  }
}

variable "kms_key_arn" {
  description = "ARN or key ID of the customer managed KMS key. Required. It encrypts the cluster's ECS Exec session logs and key ID, Fargate ephemeral storage (managed storage) and the module's CloudWatch log groups. Create the key with security/kms at the root of your stack and pass its arn. Aliases, AWS managed keys and multi-Region keys are not accepted."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/[0-9a-f-]+$", var.kms_key_arn)) || can(regex("^[0-9a-f-]{36}$", var.kms_key_arn))
    error_message = "kms_key_arn must be a single-Region KMS key ARN or key ID. Aliases, multi-Region (mrk-) keys and AWS managed keys are not accepted."
  }
}

variable "cluster" {
  description = "Cluster settings. container_insights is enabled, enhanced or disabled."
  type = object({
    container_insights = optional(string, "enabled")
  })
  default  = {}
  nullable = false

  validation {
    condition     = contains(["enabled", "enhanced", "disabled"], var.cluster.container_insights)
    error_message = "cluster.container_insights is \"${var.cluster.container_insights}\". Allowed values: enabled, enhanced, disabled."
  }
}

variable "logging" {
  description = "Log groups created with the cluster: /ecs/<rendered name>/exec for Exec sessions and /ecs/<rendered name>/<service key> for containers. Encrypted with kms_key_arn."
  type = object({
    retention_in_days = optional(number, 14)
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.logging.retention_in_days >= 1 && var.logging.retention_in_days <= 3653
    error_message = "logging.retention_in_days is ${var.logging.retention_in_days}. Allowed: 1 to 3653."
  }
}

variable "capacity" {
  description = "Fargate capacity providers on the cluster and the default strategy. A service with no capacity_provider_strategy copies default_strategy."
  type = object({
    fargate      = optional(bool, true)
    fargate_spot = optional(bool, false)
    default_strategy = optional(list(object({
      provider = string
      weight   = optional(number, 1)
      base     = optional(number, 0)
    })), [{ provider = "FARGATE", weight = 1, base = 0 }])
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.capacity.fargate || var.capacity.fargate_spot
    error_message = "capacity needs at least one of fargate or fargate_spot set to true."
  }

  validation {
    condition     = length(var.capacity.default_strategy) > 0 && alltrue([for item in var.capacity.default_strategy : (item.provider == "FARGATE" && var.capacity.fargate) || (item.provider == "FARGATE_SPOT" && var.capacity.fargate_spot)])
    error_message = "capacity.default_strategy must be non-empty, and each provider must be enabled in capacity (FARGATE needs fargate = true, FARGATE_SPOT needs fargate_spot = true)."
  }

  validation {
    condition     = alltrue([for item in var.capacity.default_strategy : item.weight >= 0 && item.weight <= 1000 && item.base >= 0 && item.base <= 100000])
    error_message = "capacity.default_strategy weight must be 0 to 1000 and base 0 to 100000."
  }

  validation {
    condition     = length(var.capacity.default_strategy) == 0 || sum([for item in var.capacity.default_strategy : item.weight]) > 0
    error_message = "capacity.default_strategy weights must not all be zero."
  }
}

variable "services" {
  description = "ECS services keyed by a short key (lowercase letters and digits, starting with a letter). Each service owns its task definition, service, task and execution roles, security group and container log group. Fargate only, awsvpc networking, circuit breaker with rollback. An empty map creates the cluster only."
  type = map(object({
    task = object({
      cpu                   = optional(number, 256)
      memory                = optional(number, 512)
      architecture          = optional(string, "X86_64")
      ephemeral_storage_gib = optional(number, 21)
      containers = map(object({
        image                    = string
        essential                = optional(bool, true)
        command                  = optional(list(string), [])
        ports                    = optional(list(number), [])
        environment              = optional(map(string), {})
        secrets                  = optional(map(string), {})
        readonly_root_filesystem = optional(bool, true)
      }))
    })
    desired_count = optional(number, 2)
    network = object({
      vpc_id     = string
      subnet_ids = list(string)
      ingress = optional(list(object({
        port                         = number
        protocol                     = optional(string, "tcp")
        cidr_ipv4                    = optional(string, null)
        referenced_security_group_id = optional(string, null)
        description                  = optional(string, null)
      })), [])
      egress = optional(list(object({
        port                         = number
        protocol                     = optional(string, "tcp")
        cidr_ipv4                    = optional(string, null)
        referenced_security_group_id = optional(string, null)
        description                  = optional(string, null)
      })), [])
    })
    capacity_provider_strategy = optional(list(object({
      provider = string
      weight   = optional(number, 1)
      base     = optional(number, 0)
    })), null)
    platform_version = optional(string, "LATEST")
    load_balancers = optional(list(object({
      target_group_arn = string
      container_name   = string
      container_port   = number
    })), [])
    health_check_grace_period_seconds = optional(number, null)
    exec                              = optional(bool, false)
    secret_kms_key_arns               = optional(list(string), [])
    role = optional(object({
      inline_policy_json = optional(string, null)
    }), {})
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in keys(var.services) : can(regex("^[a-z][a-z0-9]{0,31}$", key))])
    error_message = "A services key is invalid. Allowed: lowercase letters and digits, starting with a letter, at most 32 characters."
  }

  validation {
    condition     = alltrue([for service in values(var.services) : contains([256, 512, 1024, 2048, 4096, 8192, 16384], service.task.cpu)])
    error_message = "services task cpu must be one of 256, 512, 1024, 2048, 4096, 8192 or 16384 (Fargate sizes)."
  }

  validation {
    condition = alltrue([for service in values(var.services) : contains(lookup({
      "256"   = [512, 1024, 2048]
      "512"   = [1024, 2048, 3072, 4096]
      "1024"  = [2048, 3072, 4096, 5120, 6144, 7168, 8192]
      "2048"  = [4096, 5120, 6144, 7168, 8192, 9216, 10240, 11264, 12288, 13312, 14336, 15360, 16384]
      "4096"  = [8192, 9216, 10240, 11264, 12288, 13312, 14336, 15360, 16384, 17408, 18432, 19456, 20480, 21504, 22528, 23552, 24576, 25600, 26624, 27648, 28672, 29696, 30720]
      "8192"  = [16384, 20480, 24576, 28672, 32768, 36864, 40960, 45056, 49152, 53248, 57344, 61440]
      "16384" = [32768, 40960, 49152, 57344, 65536, 73728, 81920, 90112, 98304, 106496, 114688, 122880]
    }, tostring(service.task.cpu), []), service.task.memory)])
    error_message = "services task memory is not valid for its cpu. Allowed pairs follow the Fargate task size table: for example 256 CPU with 512, 1024 or 2048 MiB, and 1024 CPU with 2048 to 8192 MiB in 1024 MiB steps."
  }

  validation {
    condition     = alltrue([for service in values(var.services) : service.task.ephemeral_storage_gib >= 21 && service.task.ephemeral_storage_gib <= 200])
    error_message = "services task ephemeral_storage_gib must be 21 to 200."
  }

  validation {
    condition     = alltrue([for service in values(var.services) : contains(["X86_64", "ARM64"], service.task.architecture)])
    error_message = "services task architecture must be X86_64 or ARM64."
  }

  validation {
    condition     = alltrue([for service in values(var.services) : length(service.task.containers) > 0 && anytrue([for container in values(service.task.containers) : container.essential])])
    error_message = "Each service needs at least one container, and at least one container must be essential."
  }

  validation {
    condition     = alltrue([for service in values(var.services) : alltrue([for name, container in service.task.containers : can(regex("^[a-zA-Z0-9][a-zA-Z0-9_-]{0,254}$", name)) && container.image != "" && length(container.image) <= 255 && alltrue([for port in container.ports : port >= 1 && port <= 65535])])])
    error_message = "Container names are letters, digits, hyphens and underscores; images are non-empty and at most 255 characters; ports are 1 to 65535."
  }

  validation {
    condition     = alltrue([for service in values(var.services) : alltrue([for name, container in service.task.containers : alltrue([for env_name in keys(container.environment) : can(regex("^[A-Za-z_][A-Za-z0-9_]{0,127}$", env_name))]) && alltrue([for env_name, arn in container.secrets : can(regex("^[A-Za-z_][A-Za-z0-9_]{0,127}$", env_name)) && (can(regex("^arn:aws[a-z-]*:secretsmanager:[a-z0-9-]+:[0-9]{12}:secret:.+$", arn)) || can(regex("^arn:aws[a-z-]*:ssm:[a-z0-9-]+:[0-9]{12}:parameter/.+$", arn)))])])])
    error_message = "Container environment names must be valid variable names. Container secrets map a variable name to a Secrets Manager secret ARN or SSM parameter ARN. Plain secret values are not accepted in environment."
  }

  validation {
    condition     = alltrue([for service in values(var.services) : !service.exec || alltrue([for container in values(service.task.containers) : container.readonly_root_filesystem == false])])
    error_message = "A service with exec = true needs readonly_root_filesystem = false on every container. ECS Exec does not run on a read-only root filesystem. Set exec = false or readonly_root_filesystem = false."
  }

  validation {
    condition     = alltrue([for service in values(var.services) : service.desired_count >= 0 && service.desired_count <= 1000 && service.desired_count == floor(service.desired_count)])
    error_message = "services desired_count must be a whole number from 0 to 1000."
  }

  validation {
    condition     = alltrue([for service in values(var.services) : length(service.network.subnet_ids) > 0 && alltrue([for id in service.network.subnet_ids : can(regex("^subnet-[0-9a-f]{8}([0-9a-f]{9})?$", id))]) && can(regex("^vpc-[0-9a-f]{8}([0-9a-f]{9})?$", service.network.vpc_id))])
    error_message = "services network needs a VPC ID (vpc-<hex>) and a non-empty list of subnet IDs (subnet-<hex>)."
  }

  validation {
    condition = alltrue([for service in values(var.services) : alltrue([
      for rule in concat(service.network.ingress, service.network.egress) : rule.port >= 1 && rule.port <= 65535 && contains(["tcp", "udp"], rule.protocol) && (rule.cidr_ipv4 == null) != (rule.referenced_security_group_id == null)
    ])])
    error_message = "services network rules need a port from 1 to 65535, protocol tcp or udp, and exactly one of cidr_ipv4 or referenced_security_group_id."
  }

  validation {
    condition = alltrue([for service in values(var.services) : alltrue([
      for rule in concat(service.network.ingress, service.network.egress) : rule.cidr_ipv4 == null || can(regex("^([0-9]{1,3}\\.){3}[0-9]{1,3}/([0-9]|[1-2][0-9]|3[0-2])$", rule.cidr_ipv4))
    ])])
    error_message = "services network cidr_ipv4 must be an IPv4 CIDR block."
  }

  validation {
    condition = alltrue([for service in values(var.services) : alltrue([
      for lb in service.load_balancers : can(regex("^arn:aws[a-z-]*:elasticloadbalancing:[a-z0-9-]+:[0-9]{12}:targetgroup/.+$", lb.target_group_arn)) && try(contains(service.task.containers[lb.container_name].ports, lb.container_port), false)
    ])])
    error_message = "services load_balancers need a target group ARN, and a container_name and container_port that match a container in the same service and one of its ports."
  }

  validation {
    condition     = alltrue([for service in values(var.services) : service.capacity_provider_strategy == null || length(service.capacity_provider_strategy) > 0])
    error_message = "services capacity_provider_strategy must be null (copy the cluster default) or a non-empty list."
  }

  validation {
    condition = alltrue([for service in values(var.services) : service.capacity_provider_strategy == null || alltrue([
      for item in service.capacity_provider_strategy : (item.provider == "FARGATE" && var.capacity.fargate) || (item.provider == "FARGATE_SPOT" && var.capacity.fargate_spot)
    ])])
    error_message = "services capacity_provider_strategy providers must be enabled in capacity (FARGATE or FARGATE_SPOT)."
  }

  validation {
    condition     = alltrue([for service in values(var.services) : contains(["LATEST"], service.platform_version) || can(regex("^1\\.[0-9]\\.[0-9]+$", service.platform_version))])
    error_message = "services platform_version must be LATEST or a Fargate platform version such as 1.4.0."
  }

  validation {
    condition     = alltrue([for service in values(var.services) : service.health_check_grace_period_seconds == null || (length(service.load_balancers) > 0 && service.health_check_grace_period_seconds >= 0 && service.health_check_grace_period_seconds <= 2147483647)])
    error_message = "services health_check_grace_period_seconds needs at least one load balancer, and must be 0 or more."
  }

  validation {
    condition     = alltrue([for service in values(var.services) : alltrue([for arn in service.secret_kms_key_arns : can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/[0-9a-f-]+$", arn))])])
    error_message = "services secret_kms_key_arns must be single-Region KMS key ARNs."
  }

  validation {
    condition     = alltrue([for service in values(var.services) : service.role.inline_policy_json == null || can(jsondecode(service.role.inline_policy_json))])
    error_message = "services role.inline_policy_json must be valid JSON."
  }
}

variable "alarms" {
  description = "Per-service CPU and memory alarms, off by default. Keys are <service key>_cpu_utilization and <service key>_memory_utilization. Thresholds default to 85 percent. disabled skips single keys."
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
    error_message = "alarms.sns_topic_arn must be null or an SNS topic ARN."
  }

  validation {
    condition     = alltrue([for key in var.alarms.disabled : contains(flatten([for service in keys(var.services) : ["${service}_cpu_utilization", "${service}_memory_utilization"]]), key)])
    error_message = "alarms.disabled has a key that is not an alarm of any service. Allowed: <service key>_cpu_utilization and <service key>_memory_utilization."
  }

  validation {
    condition     = alltrue([for key, value in var.alarms.thresholds : contains(flatten([for service in keys(var.services) : ["${service}_cpu_utilization", "${service}_memory_utilization"]]), key) && value > 0 && value <= 100])
    error_message = "alarms.thresholds has an unknown key, or a value outside 1 to 100. Allowed keys: <service key>_cpu_utilization and <service key>_memory_utilization."
  }
}
