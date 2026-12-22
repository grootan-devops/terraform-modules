variable "application" {
  description = "Application label; first part of the repository name <application>-<environment>-<name> and the Application tag. Lowercase letters, digits and . _ -, starting and ending with a letter or digit. No /."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9]([a-z0-9._-]*[a-z0-9])?$", var.application))
    error_message = "application must be lowercase letters, digits and . _ -, start and end with a letter or digit, and contain no /. Got \"${var.application}\"."
  }
}

variable "environment" {
  description = "Deployment environment label: dev, staging or prod. A label only; no default depends on it."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "environment must be one of dev, staging or prod. Got \"${var.environment}\"."
  }
}

variable "name" {
  description = "Component name; last part of the repository name <application>-<environment>-<name>. Lowercase letters, digits and . _ -, starting and ending with a letter or digit. No /. The rendered name must be a valid ECR repository name of at most 256 characters. Changing it replaces the repository."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9]([a-z0-9._-]*[a-z0-9])?$", var.name))
    error_message = "name must be lowercase letters, digits and . _ -, start and end with a letter or digit, and contain no /. Got \"${var.name}\"."
  }

  validation {
    condition     = can(regex("^[a-z0-9]+((\\.|_|__|-+)[a-z0-9]+)*(/[a-z0-9]+((\\.|_|__|-+)[a-z0-9]+)*)*$", "${var.application}-${var.environment}-${var.name}")) && length("${var.application}-${var.environment}-${var.name}") >= 2 && length("${var.application}-${var.environment}-${var.name}") <= 256
    error_message = "The repository name \"${var.application}-${var.environment}-${var.name}\" (${length("${var.application}-${var.environment}-${var.name}")} characters) must be 2 to 256 characters and separate lowercase letters and digits only with a single ., a single _, a double __ or one or more -. Names are not truncated: shorten application or name."
  }
}

variable "tags" {
  description = "Additional tags for the repository. At most 46 distinct keys counting the 4 governance tags; keys 1 to 128 characters and not starting with aws:; values at most 256 characters. Application, Environment, Name and ManagedBy are set by the module and win over caller values."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(setunion(keys(var.tags), ["Application", "Environment", "Name", "ManagedBy"])) <= 46
    error_message = "tags has ${length(setunion(keys(var.tags), ["Application", "Environment", "Name", "ManagedBy"]))} distinct keys with the 4 governance tags. Allowed: at most 46 (AWS allows 50 tags per resource; leave room for the stack's default_tags)."
  }

  validation {
    condition     = alltrue([for key, value in var.tags : length(key) >= 1 && length(key) <= 128 && length(value) <= 256 && !startswith(lower(key), "aws:")])
    error_message = "tags keys must be 1 to 128 characters and must not start with aws:; values at most 256 characters. Invalid keys: ${join(", ", [for key, value in var.tags : key if !(length(key) >= 1 && length(key) <= 128 && length(value) <= 256 && !startswith(lower(key), "aws:"))])}."
  }
}

variable "kms_key_arn" {
  description = "ARN (or key ID, where the service accepts only that form) of the customer managed KMS key that encrypts every resource this module creates. Required. Create the key with security/kms at the root of your stack and pass its arn."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-)?[0-9a-f-]+$", var.kms_key_arn)) || can(regex("^[0-9a-f-]{36}$|^mrk-[0-9a-f]{32}$", var.kms_key_arn))
    error_message = "kms_key_arn must be a KMS key ARN or key ID. Aliases and AWS managed keys are not accepted."
  }
}

variable "repository" {
  description = "Repository settings. image_tag_mutability: IMMUTABLE (default) or IMMUTABLE_WITH_EXCLUSION. image_tag_mutability_exclusions: wildcard tag filters that stay mutable, 1 to 5 with IMMUTABLE_WITH_EXCLUSION and none with IMMUTABLE. force_delete: delete the repository even when it holds images (default false)."
  type = object({
    image_tag_mutability            = optional(string, "IMMUTABLE")
    image_tag_mutability_exclusions = optional(list(string), [])
    force_delete                    = optional(bool, false)
  })
  default  = {}
  nullable = false

  validation {
    condition     = contains(["IMMUTABLE", "IMMUTABLE_WITH_EXCLUSION"], var.repository.image_tag_mutability)
    error_message = "repository.image_tag_mutability must be IMMUTABLE or IMMUTABLE_WITH_EXCLUSION; mutable tags are not offered. Got \"${coalesce(var.repository.image_tag_mutability, "null")}\"."
  }

  validation {
    condition     = !contains(["IMMUTABLE", "IMMUTABLE_WITH_EXCLUSION"], var.repository.image_tag_mutability) ? true : var.repository.image_tag_mutability == "IMMUTABLE_WITH_EXCLUSION" ? length(var.repository.image_tag_mutability_exclusions) >= 1 && length(var.repository.image_tag_mutability_exclusions) <= 5 : length(var.repository.image_tag_mutability_exclusions) == 0
    error_message = "repository.image_tag_mutability_exclusions must hold 1 to 5 filters with IMMUTABLE_WITH_EXCLUSION and none with IMMUTABLE. Got ${length(var.repository.image_tag_mutability_exclusions)} with ${coalesce(var.repository.image_tag_mutability, "null")}."
  }

  validation {
    condition     = alltrue([for filter in var.repository.image_tag_mutability_exclusions : try(can(regex("^[0-9a-zA-Z._*-]{1,128}$", filter)) && length(regexall("\\*", filter)) <= 2, false)])
    error_message = "repository.image_tag_mutability_exclusions entries must be 1 to 128 characters of letters, digits and . _ * - with at most 2 *. Invalid: ${join(", ", [for index, filter in var.repository.image_tag_mutability_exclusions : "[${index}] ${filter == null ? "null" : filter}" if !try(can(regex("^[0-9a-zA-Z._*-]{1,128}$", filter)) && length(regexall("\\*", filter)) <= 2, false)])}."
  }

  validation {
    condition     = length(distinct(var.repository.image_tag_mutability_exclusions)) == length(var.repository.image_tag_mutability_exclusions)
    error_message = "repository.image_tag_mutability_exclusions entries must be unique. Repeated: ${join(", ", distinct([for index, filter in var.repository.image_tag_mutability_exclusions : "[${index}] ${filter == null ? "null" : filter}" if index != try(index(var.repository.image_tag_mutability_exclusions, filter), index)]))}."
  }
}

variable "pull_principal_arns" {
  description = "IAM role ARNs or account root ARNs (arn:<partition>:iam::<account>:root) allowed to pull from the repository. The repository policy grants them ecr:BatchGetImage and ecr:GetDownloadUrlForLayer. Each role also needs pull_policy_json in an IAM policy. No *, users, services or sessions. Order does not matter."
  type        = list(string)
  default     = []
  nullable    = false

  validation {
    condition     = alltrue([for arn in var.pull_principal_arns : try(can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/[A-Za-z0-9+=,.@_/-]+$", arn)) || can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:root$", arn)), false)])
    error_message = "pull_principal_arns must hold IAM role ARNs or account root ARNs; *, users, service principals and assumed-role sessions are rejected. Invalid: ${join(", ", [for index, arn in var.pull_principal_arns : "pull_principal_arns[${index}] = ${arn == null ? "null" : arn}" if !try(can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/[A-Za-z0-9+=,.@_/-]+$", arn)) || can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:root$", arn)), false)])}."
  }

  validation {
    condition     = length(distinct(var.pull_principal_arns)) == length(var.pull_principal_arns)
    error_message = "pull_principal_arns must not repeat an ARN. Repeated: ${join(", ", [for index, arn in var.pull_principal_arns : "pull_principal_arns[${index}] = ${arn == null ? "null" : arn}" if index != try(index(var.pull_principal_arns, arn), index)])}."
  }
}

variable "push_principal_arns" {
  description = "IAM role ARNs or account root ARNs (arn:<partition>:iam::<account>:root) allowed to push to the repository. The repository policy grants them the five layer upload and PutImage actions. Each role also needs push_policy_json in an IAM policy. A role that also pulls goes in both lists. No *, users, services or sessions. Order does not matter."
  type        = list(string)
  default     = []
  nullable    = false

  validation {
    condition     = alltrue([for arn in var.push_principal_arns : try(can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/[A-Za-z0-9+=,.@_/-]+$", arn)) || can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:root$", arn)), false)])
    error_message = "push_principal_arns must hold IAM role ARNs or account root ARNs; *, users, service principals and assumed-role sessions are rejected. Invalid: ${join(", ", [for index, arn in var.push_principal_arns : "push_principal_arns[${index}] = ${arn == null ? "null" : arn}" if !try(can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/[A-Za-z0-9+=,.@_/-]+$", arn)) || can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:root$", arn)), false)])}."
  }

  validation {
    condition     = length(distinct(var.push_principal_arns)) == length(var.push_principal_arns)
    error_message = "push_principal_arns must not repeat an ARN. Repeated: ${join(", ", [for index, arn in var.push_principal_arns : "push_principal_arns[${index}] = ${arn == null ? "null" : arn}" if index != try(index(var.push_principal_arns, arn), index)])}."
  }
}

variable "lifecycle_policy" {
  description = "Lifecycle policy. create (default true) switches the policy. rules: null keeps the module default (expire untagged images 14 days after push); a map of stable rule id to rule replaces it. Each rule: priority (unique positive integer), description, tag_status (tagged, untagged, any), tag_prefixes or tag_patterns (exactly one for tagged, neither otherwise), count_type (imageCountMoreThan, sinceImagePushed, sinceImagePulled, sinceImageTransitioned), count_number (positive integer), action (expire or archive; default expire)."
  type = object({
    create = optional(bool, true)
    rules = optional(map(object({
      priority     = number
      description  = optional(string)
      tag_status   = string
      tag_prefixes = optional(list(string), [])
      tag_patterns = optional(list(string), [])
      count_type   = string
      count_number = number
      action       = optional(string, "expire")
    })))
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.lifecycle_policy.create || var.lifecycle_policy.rules == null
    error_message = "lifecycle_policy.rules must be null when lifecycle_policy.create = false; rules without a policy have no effect. Got rules: ${try(join(", ", keys(var.lifecycle_policy.rules)), "")}."
  }

  validation {
    condition     = !var.lifecycle_policy.create || try(length(var.lifecycle_policy.rules) > 0, true)
    error_message = "lifecycle_policy.rules must not be empty when lifecycle_policy.create = true. Leave rules null for the module default, or set create = false for no lifecycle policy."
  }

  validation {
    condition     = var.lifecycle_policy.rules == null ? true : alltrue([for key in keys(var.lifecycle_policy.rules) : can(regex("^[a-z][a-z0-9_]{0,63}$", key))])
    error_message = "lifecycle_policy.rules keys must match ^[a-z][a-z0-9_]{0,63}$. Invalid: ${var.lifecycle_policy.rules == null ? "" : join(", ", [for key in keys(var.lifecycle_policy.rules) : key if !can(regex("^[a-z][a-z0-9_]{0,63}$", key))])}."
  }

  validation {
    condition     = var.lifecycle_policy.rules == null ? true : length(var.lifecycle_policy.rules) <= 50
    error_message = "lifecycle_policy.rules may hold at most 50 rules (ECR quota). Got ${var.lifecycle_policy.rules == null ? 0 : length(var.lifecycle_policy.rules)}."
  }

  validation {
    condition     = var.lifecycle_policy.rules == null ? true : alltrue([for key, rule in var.lifecycle_policy.rules : try(floor(rule.priority) == rule.priority && rule.priority >= 1, false)])
    error_message = "lifecycle_policy.rules priority must be a positive integer. Invalid: ${var.lifecycle_policy.rules == null ? "" : join(", ", [for key, rule in var.lifecycle_policy.rules : "${key} = ${rule.priority == null ? "null" : rule.priority}" if !try(floor(rule.priority) == rule.priority && rule.priority >= 1, false)])}."
  }

  validation {
    condition     = var.lifecycle_policy.rules == null ? true : try(length(distinct([for rule in values(var.lifecycle_policy.rules) : rule.priority])) == length(var.lifecycle_policy.rules), false)
    error_message = "lifecycle_policy.rules priorities must be unique. Got ${var.lifecycle_policy.rules == null ? "" : join(", ", [for key, rule in var.lifecycle_policy.rules : "${key} = ${rule.priority == null ? "null" : rule.priority}"])}."
  }

  validation {
    condition     = var.lifecycle_policy.rules == null ? true : alltrue([for key, rule in var.lifecycle_policy.rules : try(contains(["tagged", "untagged", "any"], rule.tag_status), false)])
    error_message = "lifecycle_policy.rules tag_status must be tagged, untagged or any. Invalid: ${var.lifecycle_policy.rules == null ? "" : join(", ", [for key, rule in var.lifecycle_policy.rules : "${key} = ${rule.tag_status == null ? "null" : rule.tag_status}" if !try(contains(["tagged", "untagged", "any"], rule.tag_status), false)])}."
  }

  validation {
    condition     = var.lifecycle_policy.rules == null ? true : alltrue([for key, rule in var.lifecycle_policy.rules : try(rule.tag_status != "tagged" || (length(rule.tag_prefixes) > 0) != (length(rule.tag_patterns) > 0), false)])
    error_message = "lifecycle_policy.rules with tag_status = tagged need exactly one of tag_prefixes or tag_patterns, not both. Invalid: ${var.lifecycle_policy.rules == null ? "" : join(", ", [for key, rule in var.lifecycle_policy.rules : key if !try(rule.tag_status != "tagged" || (length(rule.tag_prefixes) > 0) != (length(rule.tag_patterns) > 0), false)])}."
  }

  validation {
    condition     = var.lifecycle_policy.rules == null ? true : alltrue([for key, rule in var.lifecycle_policy.rules : try(rule.tag_status == "tagged" || length(rule.tag_prefixes) + length(rule.tag_patterns) == 0, false)])
    error_message = "lifecycle_policy.rules with tag_status = untagged or any must not set tag_prefixes or tag_patterns. Invalid: ${var.lifecycle_policy.rules == null ? "" : join(", ", [for key, rule in var.lifecycle_policy.rules : key if !try(rule.tag_status == "tagged" || length(rule.tag_prefixes) + length(rule.tag_patterns) == 0, false)])}."
  }

  validation {
    condition     = var.lifecycle_policy.rules == null ? true : alltrue([for key, rule in var.lifecycle_policy.rules : try(alltrue([for tag in concat(rule.tag_prefixes, rule.tag_patterns) : length(tag) > 0]) && alltrue([for pattern in rule.tag_patterns : length(regexall("\\*", pattern)) <= 4]), false)])
    error_message = "lifecycle_policy.rules tag_prefixes and tag_patterns entries must be non-empty, and each tag pattern may hold at most 4 *. Invalid: ${var.lifecycle_policy.rules == null ? "" : join(", ", [for key, rule in var.lifecycle_policy.rules : key if !try(alltrue([for tag in concat(rule.tag_prefixes, rule.tag_patterns) : length(tag) > 0]) && alltrue([for pattern in rule.tag_patterns : length(regexall("\\*", pattern)) <= 4]), false)])}."
  }

  validation {
    condition     = var.lifecycle_policy.rules == null ? true : alltrue([for key, rule in var.lifecycle_policy.rules : try(contains(["imageCountMoreThan", "sinceImagePushed", "sinceImagePulled", "sinceImageTransitioned"], rule.count_type), false)])
    error_message = "lifecycle_policy.rules count_type must be imageCountMoreThan, sinceImagePushed, sinceImagePulled or sinceImageTransitioned. Invalid: ${var.lifecycle_policy.rules == null ? "" : join(", ", [for key, rule in var.lifecycle_policy.rules : "${key} = ${rule.count_type == null ? "null" : rule.count_type}" if !try(contains(["imageCountMoreThan", "sinceImagePushed", "sinceImagePulled", "sinceImageTransitioned"], rule.count_type), false)])}."
  }

  validation {
    condition     = var.lifecycle_policy.rules == null ? true : alltrue([for key, rule in var.lifecycle_policy.rules : try(floor(rule.count_number) == rule.count_number && rule.count_number >= 1, false)])
    error_message = "lifecycle_policy.rules count_number must be a positive integer. Invalid: ${var.lifecycle_policy.rules == null ? "" : join(", ", [for key, rule in var.lifecycle_policy.rules : "${key} = ${rule.count_number == null ? "null" : rule.count_number}" if !try(floor(rule.count_number) == rule.count_number && rule.count_number >= 1, false)])}."
  }

  validation {
    condition     = var.lifecycle_policy.rules == null ? true : alltrue([for key, rule in var.lifecycle_policy.rules : try(contains(["expire", "archive"], rule.action), false)])
    error_message = "lifecycle_policy.rules action must be expire or archive. Invalid: ${var.lifecycle_policy.rules == null ? "" : join(", ", [for key, rule in var.lifecycle_policy.rules : "${key} = ${rule.action == null ? "null" : rule.action}" if !try(contains(["expire", "archive"], rule.action), false)])}."
  }

  validation {
    condition     = var.lifecycle_policy.rules == null ? true : alltrue([for key, rule in var.lifecycle_policy.rules : try(rule.count_type != "sinceImageTransitioned" || (rule.action == "expire" && rule.count_number >= 90), false)])
    error_message = "lifecycle_policy.rules with count_type = sinceImageTransitioned must use action = expire and count_number of at least 90 (days in archive before deletion). Invalid: ${var.lifecycle_policy.rules == null ? "" : join(", ", [for key, rule in var.lifecycle_policy.rules : key if !try(rule.count_type != "sinceImageTransitioned" || (rule.action == "expire" && rule.count_number >= 90), false)])}."
  }

  # Rules with count_type = sinceImageTransitioned select archived images; all others select
  # standard images. ECR evaluates the ordering rules below within one storage class.
  validation {
    condition     = var.lifecycle_policy.rules == null ? true : try(alltrue([for class in ["standard", "archive"] : length([for key, rule in var.lifecycle_policy.rules : key if rule.tag_status == "untagged" && (rule.count_type == "sinceImageTransitioned" ? "archive" : "standard") == class]) <= 1]), false)
    error_message = "lifecycle_policy.rules may hold at most one tag_status = untagged rule per storage class (standard, or archive for sinceImageTransitioned). Untagged rules: ${try(join("; ", [for class in ["standard", "archive"] : "${class}: ${join(", ", [for key, rule in var.lifecycle_policy.rules : key if rule.tag_status == "untagged" && (rule.count_type == "sinceImageTransitioned" ? "archive" : "standard") == class])}" if length([for key, rule in var.lifecycle_policy.rules : key if rule.tag_status == "untagged" && (rule.count_type == "sinceImageTransitioned" ? "archive" : "standard") == class]) > 1]), "")}."
  }

  validation {
    condition     = var.lifecycle_policy.rules == null ? true : try(alltrue(flatten([for any_key, any_rule in var.lifecycle_policy.rules : [for key, rule in var.lifecycle_policy.rules : any_rule.priority > rule.priority if rule.tag_status != "any" && (rule.count_type == "sinceImageTransitioned") == (any_rule.count_type == "sinceImageTransitioned")] if any_rule.tag_status == "any"])), false)
    error_message = "lifecycle_policy.rules with tag_status = any must have a higher priority number than every tagged and untagged rule of the same storage class, so ECR evaluates them last. Out of order: ${try(join(", ", flatten([for any_key, any_rule in var.lifecycle_policy.rules : [for key, rule in var.lifecycle_policy.rules : "${any_key} (any, priority ${any_rule.priority}) is not after ${key} (priority ${rule.priority})" if rule.tag_status != "any" && (rule.count_type == "sinceImageTransitioned") == (any_rule.count_type == "sinceImageTransitioned") && any_rule.priority <= rule.priority] if any_rule.tag_status == "any"])), "")}."
  }

  validation {
    condition     = var.lifecycle_policy.rules == null ? true : try(alltrue([for class in ["standard", "archive"] : length(distinct(flatten([for rule in values(var.lifecycle_policy.rules) : concat(rule.tag_prefixes, rule.tag_patterns) if(rule.count_type == "sinceImageTransitioned" ? "archive" : "standard") == class]))) == length(flatten([for rule in values(var.lifecycle_policy.rules) : concat(rule.tag_prefixes, rule.tag_patterns) if(rule.count_type == "sinceImageTransitioned" ? "archive" : "standard") == class]))]), false)
    error_message = "lifecycle_policy.rules must not repeat a tag prefix or tag pattern across rules of the same storage class. Repeated: ${try(join("; ", flatten([for class in ["standard", "archive"] : [for tag in distinct(flatten([for rule in values(var.lifecycle_policy.rules) : concat(rule.tag_prefixes, rule.tag_patterns) if(rule.count_type == "sinceImageTransitioned" ? "archive" : "standard") == class])) : "${class} \"${tag}\" in ${join(", ", [for key, rule in var.lifecycle_policy.rules : key if(rule.count_type == "sinceImageTransitioned" ? "archive" : "standard") == class && contains(concat(rule.tag_prefixes, rule.tag_patterns), tag)])}" if length(flatten([for rule in values(var.lifecycle_policy.rules) : [for item in concat(rule.tag_prefixes, rule.tag_patterns) : item if item == tag] if(rule.count_type == "sinceImageTransitioned" ? "archive" : "standard") == class])) > 1]])), "")}."
  }
}
