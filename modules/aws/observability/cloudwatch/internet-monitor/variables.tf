variable "application" {
  description = "Application label, part of the rendered name application-environment-name and the Application tag. Non-empty; letters, digits and _ + = . @ - only."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_+=.@-]+$", var.application))
    error_message = "application must be non-empty and contain only letters, digits and _ + = . @ -. Got \"${var.application}\"."
  }
}

variable "environment" {
  description = "Environment label: dev, staging or prod. A label only; no default or setting depends on it."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "environment must be one of dev, staging or prod. Got \"${var.environment}\"."
  }
}

variable "name" {
  description = "Component name, part of the rendered name application-environment-name (the monitor name). Non-empty; letters, digits and _ + = . @ - only. The rendered name is at most 255 characters."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_+=.@-]+$", var.name)) && length(var.application) + length(var.environment) + length(var.name) + 2 <= 255
    error_message = "name must be non-empty, contain only letters, digits and _ + = . @ -, and keep the rendered name at most 255 characters. Got \"${var.name}\"."
  }
}

variable "tags" {
  description = "Additional tags. At most 46 entries. Governance tags (Application, Environment, Name, ManagedBy) are merged last and win."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(var.tags) <= 46
    error_message = "tags allows at most 46 entries. Got ${length(var.tags)}."
  }

  validation {
    condition     = alltrue([for key in keys(var.tags) : !startswith(lower(key), "aws:")])
    error_message = "tags keys must not start with aws: in any case."
  }
}

variable "resources" {
  description = "VPC ARNs to monitor, for example arn:aws:ec2:us-east-1:111122223333:vpc/vpc-0abc. Required and non-empty: the monitor covers only listed VPCs, never the whole account."
  type        = set(string)
  nullable    = false

  validation {
    condition     = length(var.resources) >= 1
    error_message = "resources must list at least one VPC ARN. The module never creates an account-wide monitor."
  }

  validation {
    condition     = alltrue([for arn in var.resources : can(regex("^arn:aws[a-z-]*:ec2:[a-z0-9-]+:[0-9]{12}:vpc/vpc-[0-9a-f]+$", arn))])
    error_message = "resources must be VPC ARNs (arn:<partition>:ec2:<region>:<account>:vpc/vpc-...). Invalid: ${join(", ", [for arn in var.resources : arn if !can(regex("^arn:aws[a-z-]*:ec2:[a-z0-9-]+:[0-9]{12}:vpc/vpc-[0-9a-f]+$", arn))])}."
  }
}

variable "traffic_percentage_to_monitor" {
  description = "Percentage of internet traffic to monitor, 1 to 100. null uses the provider default."
  type        = number
  default     = null

  validation {
    condition     = var.traffic_percentage_to_monitor == null ? true : var.traffic_percentage_to_monitor >= 1 && var.traffic_percentage_to_monitor <= 100
    error_message = "traffic_percentage_to_monitor must be between 1 and 100 when set. Got ${coalesce(var.traffic_percentage_to_monitor, -1)}."
  }
}

variable "max_city_networks_to_monitor" {
  description = "Maximum number of city-networks to monitor. null uses the provider default."
  type        = number
  default     = null

  validation {
    condition     = var.max_city_networks_to_monitor == null ? true : var.max_city_networks_to_monitor >= 1
    error_message = "max_city_networks_to_monitor must be at least 1 when set. Got ${coalesce(var.max_city_networks_to_monitor, -1)}."
  }
}

variable "status" {
  description = "Monitor status: ACTIVE or INACTIVE. null leaves the provider default."
  type        = string
  default     = null

  validation {
    condition     = var.status == null ? true : contains(["ACTIVE", "INACTIVE"], var.status)
    error_message = "status must be ACTIVE or INACTIVE when set. Got \"${coalesce(var.status, "null")}\"."
  }
}

variable "internet_measurements_s3" {
  description = "Optional S3 delivery of internet measurement logs. bucket_name is a caller-owned bucket (never created here). bucket_prefix is optional. log_delivery_status is ENABLED or DISABLED. null turns delivery off."
  type = object({
    bucket_name         = string
    bucket_prefix       = optional(string, null)
    log_delivery_status = optional(string, "ENABLED")
  })
  default = null

  validation {
    condition     = var.internet_measurements_s3 == null ? true : can(regex("^[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]$", var.internet_measurements_s3.bucket_name))
    error_message = "internet_measurements_s3.bucket_name must be a valid S3 bucket name."
  }

  validation {
    condition     = var.internet_measurements_s3 == null ? true : contains(["ENABLED", "DISABLED"], var.internet_measurements_s3.log_delivery_status)
    error_message = "internet_measurements_s3.log_delivery_status must be ENABLED or DISABLED."
  }
}
