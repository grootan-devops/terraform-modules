variable "application" {
  description = "Application name. The rendered name is <application>-<environment>-<name>."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]{0,30}[a-z0-9]$", var.application))
    error_message = "application must be 2 to 32 characters: lowercase letters, digits and hyphens, not starting or ending with a hyphen. Got \"${var.application}\"."
  }
}

variable "environment" {
  description = "Environment label: dev, staging or prod. A label only; no default or check depends on it."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "environment must be one of dev, staging or prod. Got \"${var.environment}\"."
  }
}

variable "name" {
  description = "Name of this peering connection within the application and environment. The rendered name is <application>-<environment>-<name>."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]{0,30}[a-z0-9]$", var.name))
    error_message = "name must be 2 to 32 characters: lowercase letters, digits and hyphens, not starting or ending with a hyphen. Got \"${var.name}\"."
  }
}

variable "tags" {
  description = "Caller tags. Merged before the governance tags, so the governance tags win on a key collision."
  type        = map(string)
  default     = {}
  nullable    = false
}

variable "requester" {
  description = "Requester VPC, in the Region of the stack's default provider. cidr_block is the VPC's IPv4 CIDR, used for the overlap check at plan time."
  type = object({
    vpc_id     = string
    cidr_block = string
  })
  nullable = false

  validation {
    condition     = can(regex("^vpc-[0-9a-f]{8,17}$", var.requester.vpc_id))
    error_message = "requester.vpc_id must be a VPC ID (vpc- followed by 8 or 17 lowercase hex characters). Got \"${var.requester.vpc_id}\"."
  }

  validation {
    condition     = can(cidrnetmask(var.requester.cidr_block)) && cidrsubnet(var.requester.cidr_block, 0, 0) == var.requester.cidr_block
    error_message = "requester.cidr_block must be an IPv4 CIDR in canonical form (for example 10.0.0.0/16). Got \"${var.requester.cidr_block}\"."
  }
}

variable "accepter" {
  description = "Accepter VPC. region is the accepter VPC's Region. account_id is the accepter VPC's AWS account; null (the default) means the requester's own account. The aws.accepter provider must be configured with credentials for that account and for that Region (preconditions check both)."
  type = object({
    vpc_id     = string
    cidr_block = string
    region     = string
    account_id = optional(string)
  })
  nullable = false

  validation {
    condition     = can(regex("^vpc-[0-9a-f]{8,17}$", var.accepter.vpc_id))
    error_message = "accepter.vpc_id must be a VPC ID (vpc- followed by 8 or 17 lowercase hex characters). Got \"${var.accepter.vpc_id}\"."
  }

  validation {
    condition     = var.accepter.vpc_id != var.requester.vpc_id
    error_message = "accepter.vpc_id must differ from requester.vpc_id: a VPC cannot peer with itself. Both are \"${var.accepter.vpc_id}\"."
  }

  validation {
    condition     = var.accepter.account_id == null || can(regex("^[0-9]{12}$", var.accepter.account_id))
    error_message = "accepter.account_id must be a 12-digit AWS account ID, or null for the requester's account. Got \"${coalesce(var.accepter.account_id, "null")}\"."
  }

  validation {
    condition     = can(cidrnetmask(var.accepter.cidr_block)) && cidrsubnet(var.accepter.cidr_block, 0, 0) == var.accepter.cidr_block
    error_message = "accepter.cidr_block must be an IPv4 CIDR in canonical form (for example 10.1.0.0/16). Got \"${var.accepter.cidr_block}\"."
  }

  validation {
    condition     = can(regex("^[a-z]{2}(-[a-z]+)+-[0-9]+$", var.accepter.region))
    error_message = "accepter.region must be an AWS Region code such as us-east-1. Got \"${var.accepter.region}\"."
  }
}

variable "dns_resolution" {
  description = "Private DNS resolution across the peering, per side. requester = true lets the accepter VPC resolve the requester VPC's public DNS hostnames to private IPs; accepter = true is the reverse. Each side is set by its own account (requester through the default provider, accepter through aws.accepter), same or cross-Region. Both VPCs need DNS hostnames and DNS resolution enabled. Off by default."
  type = object({
    requester = optional(bool, false)
    accepter  = optional(bool, false)
  })
  default  = {}
  nullable = false
}

variable "routes" {
  description = "Routes that send traffic over the peering, keyed by a stable name. side = requester adds the route to a table in the requester VPC (destination inside the accepter CIDR); side = accepter adds it to a table in the accepter VPC (destination inside the requester CIDR)."
  type = map(object({
    side                   = string
    route_table_id         = string
    destination_cidr_block = string
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for r in values(var.routes) : contains(["requester", "accepter"], r.side)])
    error_message = "routes.*.side must be \"requester\" or \"accepter\"."
  }

  validation {
    condition     = alltrue([for r in values(var.routes) : can(regex("^rtb-[0-9a-f]{8,17}$", r.route_table_id))])
    error_message = "routes.*.route_table_id must be a route table ID (rtb-...)."
  }

  validation {
    condition     = alltrue([for r in values(var.routes) : can(cidrnetmask(r.destination_cidr_block)) && cidrsubnet(r.destination_cidr_block, 0, 0) == r.destination_cidr_block])
    error_message = "routes.*.destination_cidr_block must be an IPv4 CIDR in canonical form."
  }
}
