variable "application" {
  description = "Application label. First part of the rendered name <application>-<environment>-<name>, used in the Name and Application tags. Lowercase letters, digits and single hyphens, starting with a letter."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z][a-z0-9]*(-[a-z0-9]+)*$", var.application))
    error_message = "application is \"${var.application}\". Allowed: lowercase letters, digits and single hyphens, starting with a letter and not ending with a hyphen."
  }
}

variable "environment" {
  description = "Environment label: dev, staging or prod. A label only; no default or setting depends on it."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "environment is \"${var.environment}\". Allowed: dev, staging, prod."
  }
}

variable "name" {
  description = "Workload name. Second part of the rendered name. Same character rules as application."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z][a-z0-9]*(-[a-z0-9]+)*$", var.name))
    error_message = "name is \"${var.name}\". Allowed: lowercase letters, digits and single hyphens, starting with a letter and not ending with a hyphen."
  }
}

variable "network" {
  description = "VPC placement. vpc_id is the VPC that holds every endpoint. subnet_ids (one per Availability Zone, from network/vpc subnet_ids) are used by Interface endpoints and must belong to vpc_id. route_table_ids are used by Gateway endpoints (S3, DynamoDB) to add prefix-list routes; they are read from network/vpc route table outputs."
  type = object({
    vpc_id          = string
    subnet_ids      = optional(list(string), [])
    route_table_ids = optional(list(string), [])
  })
  nullable = false

  validation {
    condition     = can(regex("^vpc-[0-9a-f]{8}([0-9a-f]{9})?$", var.network.vpc_id))
    error_message = "network.vpc_id is \"${var.network.vpc_id}\". Allowed: a VPC ID (vpc-<8 or 17 hex characters>)."
  }

  validation {
    condition     = alltrue([for id in var.network.subnet_ids : can(regex("^subnet-[0-9a-f]{8}([0-9a-f]{9})?$", id))])
    error_message = "network.subnet_ids holds an invalid subnet ID. Allowed: subnet-<8 or 17 hex characters>."
  }

  validation {
    condition     = alltrue([for id in var.network.route_table_ids : can(regex("^rtb-[0-9a-f]{8}([0-9a-f]{9})?$", id))])
    error_message = "network.route_table_ids holds an invalid route table ID. Allowed: rtb-<8 or 17 hex characters>."
  }
}

variable "endpoints" {
  description = "VPC endpoints keyed by a stable label (lowercase letters, digits and hyphens, starting with a letter, up to 31 characters). Each entry: service_name (com.amazonaws.<region>.<service>, or com.amazonaws.vpce.<region>.<service-id> for a PrivateLink endpoint service); type (Interface or Gateway); policy (endpoint policy JSON, required, never a wildcard principal on every resource); private_dns_enabled (Interface only, must be true); security_group_ids (Interface only, at least one); tags (extra tags). Gateway endpoints take service names ending in .s3 or .dynamodb. The label is part of each endpoint's Name tag."
  type = map(object({
    service_name        = string
    type                = string
    policy              = string
    private_dns_enabled = optional(bool, true)
    security_group_ids  = optional(list(string), [])
    tags                = optional(map(string), {})
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in keys(var.endpoints) : can(regex("^[a-z][a-z0-9-]{0,30}$", key))])
    error_message = "An endpoints key is not a valid label. Allowed: lowercase letters, digits and hyphens, starting with a letter, up to 31 characters."
  }

  validation {
    condition     = alltrue([for e in values(var.endpoints) : contains(["Interface", "Gateway"], e.type)])
    error_message = "An endpoints entry has an unsupported type. Allowed: Interface, Gateway (GatewayLoadBalancer is not built by this module)."
  }

  validation {
    condition     = alltrue([for e in values(var.endpoints) : can(regex("^com\\.amazonaws\\.(vpce\\.)?[a-z0-9-]+\\.[a-z0-9.-]+$", e.service_name))])
    error_message = "An endpoints entry has an invalid service_name. Allowed: com.amazonaws.<region>.<service> or com.amazonaws.vpce.<region>.<service-id>."
  }

  validation {
    condition     = alltrue([for e in values(var.endpoints) : e.type != "Gateway" || can(regex("\\.(s3|dynamodb)$", e.service_name))])
    error_message = "A Gateway endpoint must name the s3 or dynamodb service (service_name ends in .s3 or .dynamodb)."
  }

  validation {
    condition     = alltrue([for e in values(var.endpoints) : e.type != "Interface" || e.private_dns_enabled])
    error_message = "An Interface endpoint must set private_dns_enabled = true. Private DNS is how clients reach the endpoint without changing their code."
  }

  validation {
    condition     = alltrue([for e in values(var.endpoints) : e.type != "Interface" || length(e.security_group_ids) > 0])
    error_message = "An Interface endpoint needs at least one security group ID in security_group_ids."
  }

  validation {
    condition     = alltrue([for e in values(var.endpoints) : e.type != "Gateway" || length(e.security_group_ids) == 0])
    error_message = "A Gateway endpoint takes no security groups. Remove security_group_ids from that entry."
  }

  validation {
    condition     = alltrue([for e in values(var.endpoints) : can(jsondecode(e.policy))])
    error_message = "An endpoints entry has a policy that is not valid JSON. Pass the endpoint policy as a JSON document (jsonencode or a file)."
  }
}

variable "tags" {
  description = "Caller tags for every endpoint, merged before the per-endpoint tags and the governance tags (Application, Environment, Name, ManagedBy), which win on collision."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(var.tags) <= 46
    error_message = "tags holds ${length(var.tags)} entries. Allowed: 46 or fewer, leaving headroom for the stack's default_tags (AWS allows 50 per resource)."
  }
}
