variable "application" {
  description = "Application label. First part of every rendered name and the Application tag. Lowercase letters, digits and hyphens, 1 to 32 characters."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9]([a-z0-9-]{0,30}[a-z0-9])?$", var.application))
    error_message = "application \"${var.application}\" must be 1 to 32 lowercase letters, digits or hyphens, and must not start or end with a hyphen."
  }
}

variable "environment" {
  description = "Environment label: dev, staging or prod. A label only; no default or setting depends on it."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "environment \"${var.environment}\" is not allowed. Allowed values: dev, staging, prod."
  }
}

variable "name" {
  description = "Name of this sharing configuration. Last part of the rendered name <application>-<environment>-<name>, the prefix of every share name. Lowercase letters, digits and hyphens, 1 to 64 characters."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9]([a-z0-9-]{0,62}[a-z0-9])?$", var.name))
    error_message = "name \"${var.name}\" must be 1 to 64 lowercase letters, digits or hyphens, and must not start or end with a hyphen."
  }
}

variable "tags" {
  description = "Caller tags for every resource share. Merged first; a share's own tags come next, and the mandatory Application, Environment, Name and ManagedBy tags win."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(setunion(keys(var.tags), ["Application", "Environment", "Name", "ManagedBy"])) <= 46
    error_message = "tags has ${length(var.tags)} keys. With the four mandatory tags the module may set at most 46 tags, so at most 42 additional keys are allowed."
  }
}

variable "shares" {
  description = "Resource shares in this (owning) account, keyed by share key. Each share is named <application>-<environment>-<name>-<key>. resource_arns are ARNs of resources this account owns; principals are 12-digit account IDs, an Organizations organization ARN or OU ARNs. allow_external_principals defaults to false. permission_arns empty means RAM attaches the default permission per resource type. Values in resource_arns and principals must be known at plan time (they are for_each keys)."
  type = map(object({
    allow_external_principals                    = optional(bool, false)
    permission_arns                              = optional(list(string), [])
    retain_sharing_on_account_leave_organization = optional(bool, false)
    resource_arns                                = set(string)
    principals                                   = set(string)
    tags                                         = optional(map(string), {})
  }))
  default  = {}
  nullable = false

  # V1. Share key and rendered share name length.
  validation {
    condition = alltrue([
      for key in keys(var.shares) :
      can(regex("^[A-Za-z0-9._-]{1,128}$", key)) && length("${var.application}-${var.environment}-${var.name}-${key}") <= 128
    ])
    error_message = "shares keys [${join(", ", [for key in keys(var.shares) : key if !(can(regex("^[A-Za-z0-9._-]{1,128}$", key)) && length("${var.application}-${var.environment}-${var.name}-${key}") <= 128)])}] must be letters, digits, periods, underscores or hyphens, and the share name <application>-<environment>-<name>-<key> must be at most 128 characters."
  }

  # V2. Resource ARNs: at least one, each an ARN, none an IAM ARN.
  validation {
    condition = alltrue([
      for key, share in var.shares :
      length(share.resource_arns) > 0 && alltrue([
        for arn in share.resource_arns :
        can(regex("^arn:aws[a-z-]*:[a-z0-9-]+:[a-z0-9-]*:[0-9]{0,12}:.+$", arn)) && !can(regex("^arn:aws[a-z-]*:iam:", arn))
      ])
    ])
    error_message = "shares [${join(", ", [for key, share in var.shares : key if !(length(share.resource_arns) > 0 && alltrue([for arn in share.resource_arns : can(regex("^arn:aws[a-z-]*:[a-z0-9-]+:[a-z0-9-]*:[0-9]{0,12}:.+$", arn)) && !can(regex("^arn:aws[a-z-]*:iam:", arn))]))])}] need a non-empty resource_arns set of resource ARNs (arn:<partition>:<service>:<region>:<account>:<resource>). IAM ARNs are not shareable through this module. Given: ${jsonencode({ for key, share in var.shares : key => share.resource_arns })}."
  }

  # V3. Principals: at least one, each an account ID, an organization ARN or an OU ARN.
  validation {
    condition = alltrue([
      for key, share in var.shares :
      length(share.principals) > 0 && alltrue([
        for principal in share.principals :
        can(regex("^[0-9]{12}$", principal)) ||
        can(regex("^arn:aws[a-z-]*:organizations::[0-9]{12}:organization/o-[a-z0-9]{10,32}$", principal)) ||
        can(regex("^arn:aws[a-z-]*:organizations::[0-9]{12}:ou/o-[a-z0-9]{10,32}/ou-[a-z0-9]{4,32}-[a-z0-9]{8,32}$", principal))
      ])
    ])
    error_message = "shares [${join(", ", [for key, share in var.shares : key if !(length(share.principals) > 0 && alltrue([for principal in share.principals : can(regex("^[0-9]{12}$", principal)) || can(regex("^arn:aws[a-z-]*:organizations::[0-9]{12}:organization/o-[a-z0-9]{10,32}$", principal)) || can(regex("^arn:aws[a-z-]*:organizations::[0-9]{12}:ou/o-[a-z0-9]{10,32}/ou-[a-z0-9]{4,32}-[a-z0-9]{8,32}$", principal))]))])}] need a non-empty principals set. Allowed principals: a 12-digit account ID, an organization ARN (arn:<partition>:organizations::<account>:organization/o-<id>) or an OU ARN (arn:<partition>:organizations::<account>:ou/o-<id>/ou-<root>-<id>). IAM roles, IAM users and service principals are not accepted. Given: ${jsonencode({ for key, share in var.shares : key => share.principals })}."
  }

  # V4. RAM permission ARNs: AWS managed or customer managed.
  validation {
    condition = alltrue(flatten([
      for key, share in var.shares : [
        for arn in share.permission_arns :
        can(regex("^arn:aws[a-z-]*:ram::aws:permission/.+$", arn)) || can(regex("^arn:aws[a-z-]*:ram:[a-z0-9-]+:[0-9]{12}:permission/.+$", arn))
      ]
    ]))
    error_message = "shares [${join(", ", [for key, share in var.shares : key if !alltrue([for arn in share.permission_arns : can(regex("^arn:aws[a-z-]*:ram::aws:permission/.+$", arn)) || can(regex("^arn:aws[a-z-]*:ram:[a-z0-9-]+:[0-9]{12}:permission/.+$", arn))])])}] have permission_arns that are not RAM permission ARNs. Allowed: arn:<partition>:ram::aws:permission/<name> (AWS managed) or arn:<partition>:ram:<region>:<account>:permission/<name> (customer managed)."
  }

  # Tag count per share: module tags, the share's tags and the four mandatory tags.
  validation {
    condition = alltrue([
      for key, share in var.shares :
      length(setunion(keys(var.tags), keys(share.tags), ["Application", "Environment", "Name", "ManagedBy"])) <= 46
    ])
    error_message = "shares [${join(", ", [for key, share in var.shares : key if length(setunion(keys(var.tags), keys(share.tags), ["Application", "Environment", "Name", "ManagedBy"])) > 46])}] would carry more than 46 tags (tags, the share's tags and the four mandatory tags together)."
  }
}

variable "organization" {
  description = "Account-wide RAM setting. enable_sharing = true turns on RAM sharing with AWS Organizations; it must be applied from the organization's management account. Default false."
  type = object({
    enable_sharing = optional(bool, false)
  })
  default  = {}
  nullable = false
}

variable "invitations" {
  description = "Resource share invitations to accept in this (receiving) account, keyed by a stable key. Needed only for shares from outside the organization, or when organization sharing is off."
  type = map(object({
    share_arn = string
  }))
  default  = {}
  nullable = false

  # V6.
  validation {
    condition     = alltrue([for key, invitation in var.invitations : can(regex("^arn:aws[a-z-]*:ram:[a-z0-9-]+:[0-9]{12}:resource-share/.+$", invitation.share_arn))])
    error_message = "invitations [${join(", ", [for key, invitation in var.invitations : "${key}=${invitation.share_arn}" if !can(regex("^arn:aws[a-z-]*:ram:[a-z0-9-]+:[0-9]{12}:resource-share/.+$", invitation.share_arn))])}] need share_arn to be a RAM resource share ARN (arn:<partition>:ram:<region>:<account>:resource-share/<id>)."
  }
}
