variable "application" {
  description = "First part of the name <application>-<environment>-<name>. Lowercase letters, digits and -. An access point of this kind takes no tags, so the labels appear only in the name. A change makes a new access point with a new address."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9]([a-z0-9-]*[a-z0-9])?$", var.application))
    error_message = "application must have only lowercase letters, digits and -, and no - at the start or end. Got \"${var.application}\"."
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
  description = "Last part of the name <application>-<environment>-<name>. Lowercase letters, digits and -. A change makes a new access point with a new address."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9]([a-z0-9-]*[a-z0-9])?$", var.name))
    error_message = "name must have only lowercase letters, digits and -, and no - at the start or end. Got \"${var.name}\"."
  }

  validation {
    condition     = var.access_point_name != null || length("${var.application}-${var.environment}-${var.name}") <= 50
    error_message = "<application>-<environment>-<name> must be at most 50 characters. Got ${length("${var.application}-${var.environment}-${var.name}")}. Set access_point_name."
  }
}

variable "access_point_name" {
  description = "Own name in place of <application>-<environment>-<name>, 3 to 50 characters. Apps never see it: they use the address, which AWS picks. A change makes a new access point with a new address."
  type        = string
  default     = null

  validation {
    condition     = var.access_point_name == null ? true : can(regex("^[a-z0-9][a-z0-9-]{1,48}[a-z0-9]$", var.access_point_name))
    error_message = "access_point_name must have 3 to 50 lowercase letters, digits and -, and no - at the start or end. Got \"${coalesce(var.access_point_name, "null")}\"."
  }
}

variable "buckets" {
  description = "One bucket for each Region, by Region, such as { eu-west-1 = { name = module.bucket.name } }, 2 to 17. account_id: only for a bucket of another account, which must allow this access point in its policy. kms_key_arn: key of the bucket, for reader_policy_json and writer_policy_json. active = false sends no requests there, for a bucket that waits for a failure; it can change at any time. Another Region, name or account_id makes a new access point with a new address."
  type = map(object({
    name        = string
    account_id  = optional(string, null)
    kms_key_arn = optional(string, null)
    active      = optional(bool, true)
  }))
  nullable = false

  validation {
    condition     = length(var.buckets) >= 2 && length(var.buckets) <= 17 && alltrue([for region in keys(var.buckets) : can(regex("^[a-z]{2}(-[a-z]+)+-[0-9]$", region))])
    error_message = "buckets needs 2 to 17 entries, and each key is a Region such as eu-west-1. Got ${jsonencode(keys(var.buckets))}."
  }

  validation {
    condition     = alltrue([for bucket in values(var.buckets) : can(regex("^[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]$", bucket.name))])
    error_message = "buckets[*].name must be the name of a bucket, not an ARN. Got ${jsonencode({ for region, bucket in var.buckets : region => bucket.name })}."
  }

  validation {
    condition     = alltrue([for bucket in values(var.buckets) : bucket.account_id == null ? true : can(regex("^[0-9]{12}$", bucket.account_id))])
    error_message = "buckets[*].account_id must be a 12-digit account ID. Got ${jsonencode({ for region, bucket in var.buckets : region => bucket.account_id })}."
  }

  validation {
    condition     = alltrue([for region, bucket in var.buckets : bucket.kms_key_arn == null ? true : can(regex("^arn:aws[a-z-]*:kms:${region}:[0-9]{12}:key/(mrk-[0-9a-f]{32}|[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12})$", bucket.kms_key_arn))])
    error_message = "buckets[*].kms_key_arn must be the ARN of a KMS key in the Region of the bucket. Got ${jsonencode({ for region, bucket in var.buckets : region => bucket.kms_key_arn })}."
  }

  validation {
    condition     = anytrue([for bucket in values(var.buckets) : bucket.active])
    error_message = "At least one entry of buckets must have active = true, or no bucket answers."
  }
}

variable "failover_region" {
  description = "Region that takes the command to change active: us-west-2 (default), us-east-1, ap-southeast-2, ap-northeast-1 or eu-west-1. Take one that is not in buckets, so that it still works when a Region of yours fails."
  type        = string
  default     = "us-west-2"
  nullable    = false

  validation {
    condition     = contains(["us-east-1", "us-west-2", "ap-southeast-2", "ap-northeast-1", "eu-west-1"], var.failover_region)
    error_message = "failover_region must be us-east-1, us-west-2, ap-southeast-2, ap-northeast-1 or eu-west-1: AWS takes the command only there. Got \"${var.failover_region}\"."
  }
}

variable "allow" {
  description = "Rights in the policy of the access point, by label: principal_arns (roles, users, or arn:aws:iam::<account>:root for a whole account), access (read, write or read_write) and prefix. Needed only for other accounts, which also need the right in each bucket policy. Roles of this account need only reader_policy_json or writer_policy_json."
  type = map(object({
    principal_arns = list(string)
    access         = optional(string, "read")
    prefix         = optional(string, "")
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for label, allow in var.allow : can(regex("^[a-z][a-z0-9-]*$", label)) && contains(["read", "write", "read_write"], allow.access) && !startswith(allow.prefix, "/")])
    error_message = "allow needs labels of lowercase letters, digits and -, an access of read, write or read_write, and a prefix without / at the start. Got ${jsonencode({ for label, allow in var.allow : label => [allow.access, allow.prefix] })}."
  }

  validation {
    condition     = alltrue([for allow in values(var.allow) : length(allow.principal_arns) > 0 && alltrue([for arn in allow.principal_arns : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:(root|role/.+|user/.+)$", arn))])])
    error_message = "allow[*].principal_arns needs ARNs of IAM roles or users, or arn:aws:iam::<account>:root. Got ${jsonencode({ for label, allow in var.allow : label => allow.principal_arns })}."
  }

  validation {
    condition     = length(distinct([for label in keys(var.allow) : replace(label, "-", "")])) == length(var.allow)
    error_message = "allow has labels that differ only in -. Give them different names. Got ${join(", ", keys(var.allow))}."
  }
}

variable "only_from_vpc_ids" {
  description = "Refuse every request that does not come from one of these VPCs through a VPC endpoint of the service com.amazonaws.s3-global.accesspoint. Empty (default) allows the internet, always with IAM rights. It counts only for this access point, not for the buckets."
  type        = list(string)
  default     = []
  nullable    = false

  validation {
    condition     = alltrue([for id in var.only_from_vpc_ids : can(regex("^vpc-[0-9a-f]{8,17}$", id))])
    error_message = "only_from_vpc_ids must be VPC IDs, vpc-... Got ${jsonencode(var.only_from_vpc_ids)}."
  }
}
