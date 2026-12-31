variable "application" {
  description = "First part of every name <application>-<environment>-<name>. Lowercase letters, digits and single -. A change makes new repositories."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9]+(-[a-z0-9]+)*$", var.application))
    error_message = "application must be non-empty and have only lowercase letters, digits and single -. Got \"${var.application}\"."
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
  description = "Last part of every name <application>-<environment>-<name>. Lowercase letters, digits and single -."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9]+(-[a-z0-9]+)*$", var.name))
    error_message = "name must be non-empty and have only lowercase letters, digits and single -. Got \"${var.name}\"."
  }

  validation {
    condition     = length("${var.application}-${var.environment}-${var.name}") <= 200
    error_message = "<application>-<environment>-<name> must be at most 200 characters. Got ${length("${var.application}-${var.environment}-${var.name}")}."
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

variable "defaults" {
  description = "Settings of every private repository. An entry in repositories can change each of them. immutable_tags = true: a tag cannot be overwritten, except changeable_tags, such as latest. Old images: delete_untagged_after_days (14), keep_last tagged images, archive_unused_after_days and delete_archived_after_days (90 or more), or your own lifecycle_policy_json. pull_from and push_from are account IDs or ARNs of roles; pull_from_organization_ids are whole organizations; pull_from_lambda_in_accounts lets Lambda functions of these accounts start from the image. force_delete deletes a repository also with images."
  type = object({
    immutable_tags               = optional(bool, true)
    changeable_tags              = optional(list(string), [])
    delete_untagged_after_days   = optional(number, 14)
    keep_last                    = optional(number, null)
    archive_unused_after_days    = optional(number, null)
    delete_archived_after_days   = optional(number, null)
    lifecycle_policy_json        = optional(string, null)
    pull_from                    = optional(list(string), [])
    push_from                    = optional(list(string), [])
    pull_from_organization_ids   = optional(list(string), [])
    pull_from_lambda_in_accounts = optional(list(string), [])
    force_delete                 = optional(bool, false)
  })
  default  = {}
  nullable = false

  validation {
    condition     = length([for key, value in { defaults = var.defaults } : key if !try(value.changeable_tags == null ? true : length(value.changeable_tags) <= 5 && alltrue([for tag in value.changeable_tags : can(regex("^[0-9a-zA-Z._*-]{1,128}$", tag)) && length(regexall("[*]", tag)) <= 2]), false)]) == 0
    error_message = "defaults.changeable_tags takes at most 5 tags of letters, digits, . _ - and at most two * each. Invalid keys: ${join(", ", [for key, value in { defaults = var.defaults } : key if !try(value.changeable_tags == null ? true : length(value.changeable_tags) <= 5 && alltrue([for tag in value.changeable_tags : can(regex("^[0-9a-zA-Z._*-]{1,128}$", tag)) && length(regexall("[*]", tag)) <= 2]), false)])}."
  }

  validation {
    condition     = length([for key, value in { defaults = var.defaults } : key if length([for number in [value.delete_untagged_after_days, value.keep_last, value.archive_unused_after_days] : number if !try(number == null ? true : number >= 1 && floor(number) == number, false)]) > 0]) == 0
    error_message = "defaults.delete_untagged_after_days, keep_last and archive_unused_after_days must be whole numbers of 1 or more. Invalid keys: ${join(", ", [for key, value in { defaults = var.defaults } : key if length([for number in [value.delete_untagged_after_days, value.keep_last, value.archive_unused_after_days] : number if !try(number == null ? true : number >= 1 && floor(number) == number, false)]) > 0])}."
  }

  validation {
    condition     = length([for key, value in { defaults = var.defaults } : key if !try(value.delete_archived_after_days == null ? true : value.delete_archived_after_days >= 90 && floor(value.delete_archived_after_days) == value.delete_archived_after_days, false)]) == 0
    error_message = "defaults.delete_archived_after_days must be a whole number of 90 or more. Invalid keys: ${join(", ", [for key, value in { defaults = var.defaults } : key if !try(value.delete_archived_after_days == null ? true : value.delete_archived_after_days >= 90 && floor(value.delete_archived_after_days) == value.delete_archived_after_days, false)])}."
  }

  validation {
    condition     = length([for key, value in { defaults = var.defaults } : key if value.lifecycle_policy_json == null ? false : !can(jsondecode(value.lifecycle_policy_json).rules)]) == 0
    error_message = "defaults.lifecycle_policy_json must be JSON with rules. Invalid keys: ${join(", ", [for key, value in { defaults = var.defaults } : key if value.lifecycle_policy_json == null ? false : !can(jsondecode(value.lifecycle_policy_json).rules)])}."
  }

  validation {
    condition     = length([for key, value in { defaults = var.defaults } : key if length([for principal in concat(value.pull_from == null ? [] : value.pull_from, value.push_from == null ? [] : value.push_from) : principal if !can(regex("^([0-9]{12}|arn:aws[a-z-]*:iam::[0-9]{12}:(root|role/[A-Za-z0-9+=,.@_/-]+|user/[A-Za-z0-9+=,.@_/-]+))$", principal))]) > 0]) == 0
    error_message = "defaults.pull_from and push_from take account IDs of 12 digits, or ARNs of IAM roles, users or account roots. Invalid keys: ${join(", ", [for key, value in { defaults = var.defaults } : key if length([for principal in concat(value.pull_from == null ? [] : value.pull_from, value.push_from == null ? [] : value.push_from) : principal if !can(regex("^([0-9]{12}|arn:aws[a-z-]*:iam::[0-9]{12}:(root|role/[A-Za-z0-9+=,.@_/-]+|user/[A-Za-z0-9+=,.@_/-]+))$", principal))]) > 0])}."
  }

  validation {
    condition     = length([for key, value in { defaults = var.defaults } : key if !try(value.pull_from_organization_ids == null ? true : alltrue([for id in value.pull_from_organization_ids : can(regex("^o-[a-z0-9]{10,32}$", id))]), false)]) == 0
    error_message = "defaults.pull_from_organization_ids must look like o-abcdefghij. Invalid keys: ${join(", ", [for key, value in { defaults = var.defaults } : key if !try(value.pull_from_organization_ids == null ? true : alltrue([for id in value.pull_from_organization_ids : can(regex("^o-[a-z0-9]{10,32}$", id))]), false)])}."
  }

  validation {
    condition     = length([for key, value in { defaults = var.defaults } : key if !try(value.pull_from_lambda_in_accounts == null ? true : alltrue([for account in value.pull_from_lambda_in_accounts : can(regex("^[0-9]{12}$", account))]), false)]) == 0
    error_message = "defaults.pull_from_lambda_in_accounts takes account IDs of 12 digits. Invalid keys: ${join(", ", [for key, value in { defaults = var.defaults } : key if !try(value.pull_from_lambda_in_accounts == null ? true : alltrue([for account in value.pull_from_lambda_in_accounts : can(regex("^[0-9]{12}$", account))]), false)])}."
  }
}

variable "repositories" {
  description = "Private repositories, by a key such as api or team/worker. Each is named <application>-<environment>-<name>/<key>, or repository_name. Every field of defaults can be set here too; a field that is left out has the value of defaults. A list replaces the list of defaults. kms_key_arn is another key for this repository only."
  type = map(object({
    repository_name              = optional(string, null)
    kms_key_arn                  = optional(string, null)
    tags                         = optional(map(string), {})
    immutable_tags               = optional(bool, null)
    changeable_tags              = optional(list(string), null)
    delete_untagged_after_days   = optional(number, null)
    keep_last                    = optional(number, null)
    archive_unused_after_days    = optional(number, null)
    delete_archived_after_days   = optional(number, null)
    lifecycle_policy_json        = optional(string, null)
    pull_from                    = optional(list(string), null)
    push_from                    = optional(list(string), null)
    pull_from_organization_ids   = optional(list(string), null)
    pull_from_lambda_in_accounts = optional(list(string), null)
    force_delete                 = optional(bool, null)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length([for key, value in var.repositories : key if !can(regex("^[a-z0-9]+((\\.|_|__|-+)[a-z0-9]+)*(/[a-z0-9]+((\\.|_|__|-+)[a-z0-9]+)*)*$", coalesce(value.repository_name, key))) || length(coalesce(value.repository_name, "${var.application}-${var.environment}-${var.name}/${key}")) > 256]) == 0
    error_message = "repositories keys and repository_name must have lowercase letters and digits, with single . _ - or / between them, and the full name at most 256 characters. Invalid keys: ${join(", ", [for key, value in var.repositories : key if !can(regex("^[a-z0-9]+((\\.|_|__|-+)[a-z0-9]+)*(/[a-z0-9]+((\\.|_|__|-+)[a-z0-9]+)*)*$", coalesce(value.repository_name, key))) || length(coalesce(value.repository_name, "${var.application}-${var.environment}-${var.name}/${key}")) > 256])}."
  }

  validation {
    condition     = length(distinct([for key, repository in var.repositories : coalesce(repository.repository_name, "${var.application}-${var.environment}-${var.name}/${key}")])) == length(var.repositories)
    error_message = "repositories have the same name twice."
  }

  validation {
    condition     = length([for key, value in var.repositories : key if value.kms_key_arn == null ? false : var.encryption != "customer_key" || !can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-[0-9a-f]{32}|[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12})$", value.kms_key_arn))]) == 0
    error_message = "repositories[*].kms_key_arn must be the ARN of a KMS key, and works only with encryption customer_key. Invalid keys: ${join(", ", [for key, value in var.repositories : key if value.kms_key_arn == null ? false : var.encryption != "customer_key" || !can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-[0-9a-f]{32}|[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12})$", value.kms_key_arn))])}."
  }

  validation {
    condition     = length([for key, value in var.repositories : key if !try(value.changeable_tags == null ? true : length(value.changeable_tags) <= 5 && alltrue([for tag in value.changeable_tags : can(regex("^[0-9a-zA-Z._*-]{1,128}$", tag)) && length(regexall("[*]", tag)) <= 2]), false)]) == 0
    error_message = "repositories[*].changeable_tags takes at most 5 tags of letters, digits, . _ - and at most two * each. Invalid keys: ${join(", ", [for key, value in var.repositories : key if !try(value.changeable_tags == null ? true : length(value.changeable_tags) <= 5 && alltrue([for tag in value.changeable_tags : can(regex("^[0-9a-zA-Z._*-]{1,128}$", tag)) && length(regexall("[*]", tag)) <= 2]), false)])}."
  }

  validation {
    condition     = length([for key, value in var.repositories : key if length([for number in [value.delete_untagged_after_days, value.keep_last, value.archive_unused_after_days] : number if !try(number == null ? true : number >= 1 && floor(number) == number, false)]) > 0]) == 0
    error_message = "repositories[*].delete_untagged_after_days, keep_last and archive_unused_after_days must be whole numbers of 1 or more. Invalid keys: ${join(", ", [for key, value in var.repositories : key if length([for number in [value.delete_untagged_after_days, value.keep_last, value.archive_unused_after_days] : number if !try(number == null ? true : number >= 1 && floor(number) == number, false)]) > 0])}."
  }

  validation {
    condition     = length([for key, value in var.repositories : key if !try(value.delete_archived_after_days == null ? true : value.delete_archived_after_days >= 90 && floor(value.delete_archived_after_days) == value.delete_archived_after_days, false)]) == 0
    error_message = "repositories[*].delete_archived_after_days must be a whole number of 90 or more. Invalid keys: ${join(", ", [for key, value in var.repositories : key if !try(value.delete_archived_after_days == null ? true : value.delete_archived_after_days >= 90 && floor(value.delete_archived_after_days) == value.delete_archived_after_days, false)])}."
  }

  validation {
    condition     = length([for key, value in var.repositories : key if value.lifecycle_policy_json == null ? false : !can(jsondecode(value.lifecycle_policy_json).rules)]) == 0
    error_message = "repositories[*].lifecycle_policy_json must be JSON with rules. Invalid keys: ${join(", ", [for key, value in var.repositories : key if value.lifecycle_policy_json == null ? false : !can(jsondecode(value.lifecycle_policy_json).rules)])}."
  }

  validation {
    condition     = length([for key, value in var.repositories : key if length([for principal in concat(value.pull_from == null ? [] : value.pull_from, value.push_from == null ? [] : value.push_from) : principal if !can(regex("^([0-9]{12}|arn:aws[a-z-]*:iam::[0-9]{12}:(root|role/[A-Za-z0-9+=,.@_/-]+|user/[A-Za-z0-9+=,.@_/-]+))$", principal))]) > 0]) == 0
    error_message = "repositories[*].pull_from and push_from take account IDs of 12 digits, or ARNs of IAM roles, users or account roots. Invalid keys: ${join(", ", [for key, value in var.repositories : key if length([for principal in concat(value.pull_from == null ? [] : value.pull_from, value.push_from == null ? [] : value.push_from) : principal if !can(regex("^([0-9]{12}|arn:aws[a-z-]*:iam::[0-9]{12}:(root|role/[A-Za-z0-9+=,.@_/-]+|user/[A-Za-z0-9+=,.@_/-]+))$", principal))]) > 0])}."
  }

  validation {
    condition     = length([for key, value in var.repositories : key if !try(value.pull_from_organization_ids == null ? true : alltrue([for id in value.pull_from_organization_ids : can(regex("^o-[a-z0-9]{10,32}$", id))]), false)]) == 0
    error_message = "repositories[*].pull_from_organization_ids must look like o-abcdefghij. Invalid keys: ${join(", ", [for key, value in var.repositories : key if !try(value.pull_from_organization_ids == null ? true : alltrue([for id in value.pull_from_organization_ids : can(regex("^o-[a-z0-9]{10,32}$", id))]), false)])}."
  }

  validation {
    condition     = length([for key, value in var.repositories : key if !try(value.pull_from_lambda_in_accounts == null ? true : alltrue([for account in value.pull_from_lambda_in_accounts : can(regex("^[0-9]{12}$", account))]), false)]) == 0
    error_message = "repositories[*].pull_from_lambda_in_accounts takes account IDs of 12 digits. Invalid keys: ${join(", ", [for key, value in var.repositories : key if !try(value.pull_from_lambda_in_accounts == null ? true : alltrue([for account in value.pull_from_lambda_in_accounts : can(regex("^[0-9]{12}$", account))]), false)])}."
  }
}

variable "public_defaults" {
  description = "Settings of every public repository. An entry in public_repositories can change each of them. description, about and usage (Markdown), architectures, operating_systems and logo_base64 are shown in the Amazon ECR Public Gallery. push_from are account IDs or ARNs that may push."
  type = object({
    description       = optional(string, null)
    about             = optional(string, null)
    usage             = optional(string, null)
    architectures     = optional(set(string), [])
    operating_systems = optional(set(string), [])
    logo_base64       = optional(string, null)
    push_from         = optional(list(string), [])
    force_delete      = optional(bool, false)
  })
  default  = {}
  nullable = false

  validation {
    condition     = length([for key, value in { defaults = var.public_defaults } : key if !try(value.architectures == null ? true : length(setsubtract(value.architectures, ["ARM", "ARM 64", "x86", "x86-64"])) == 0, false) || !try(value.operating_systems == null ? true : length(setsubtract(value.operating_systems, ["Linux", "Windows"])) == 0, false)]) == 0
    error_message = "public_defaults.architectures can be ARM, ARM 64, x86 and x86-64, and operating_systems Linux and Windows. Invalid keys: ${join(", ", [for key, value in { defaults = var.public_defaults } : key if !try(value.architectures == null ? true : length(setsubtract(value.architectures, ["ARM", "ARM 64", "x86", "x86-64"])) == 0, false) || !try(value.operating_systems == null ? true : length(setsubtract(value.operating_systems, ["Linux", "Windows"])) == 0, false)])}."
  }

  validation {
    condition     = length([for key, value in { defaults = var.public_defaults } : key if length(value.description == null ? "" : value.description) > 1024 || length(value.about == null ? "" : value.about) > 25600 || length(value.usage == null ? "" : value.usage) > 25600]) == 0
    error_message = "public_defaults.description can have 1024 characters, about and usage 25600. Invalid keys: ${join(", ", [for key, value in { defaults = var.public_defaults } : key if length(value.description == null ? "" : value.description) > 1024 || length(value.about == null ? "" : value.about) > 25600 || length(value.usage == null ? "" : value.usage) > 25600])}."
  }

  validation {
    condition     = length([for key, value in { defaults = var.public_defaults } : key if length([for principal in value.push_from == null ? [] : value.push_from : principal if !can(regex("^([0-9]{12}|arn:aws[a-z-]*:iam::[0-9]{12}:(root|role/[A-Za-z0-9+=,.@_/-]+|user/[A-Za-z0-9+=,.@_/-]+))$", principal))]) > 0]) == 0
    error_message = "public_defaults.push_from takes account IDs of 12 digits, or ARNs of IAM roles, users or account roots. Invalid keys: ${join(", ", [for key, value in { defaults = var.public_defaults } : key if length([for principal in value.push_from == null ? [] : value.push_from : principal if !can(regex("^([0-9]{12}|arn:aws[a-z-]*:iam::[0-9]{12}:(root|role/[A-Za-z0-9+=,.@_/-]+|user/[A-Za-z0-9+=,.@_/-]+))$", principal))]) > 0])}."
  }
}

variable "public_repositories" {
  description = "Public repositories, by a key. EVERYBODY ON THE INTERNET CAN PULL THEIR IMAGES. Each is named <application>-<name>-<key>, or repository_name. Every field of public_defaults can be set here too. AWS keeps them in us-east-1."
  type = map(object({
    repository_name   = optional(string, null)
    tags              = optional(map(string), {})
    description       = optional(string, null)
    about             = optional(string, null)
    usage             = optional(string, null)
    architectures     = optional(set(string), null)
    operating_systems = optional(set(string), null)
    logo_base64       = optional(string, null)
    push_from         = optional(list(string), null)
    force_delete      = optional(bool, null)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length([for key, value in var.public_repositories : key if !can(regex("^[a-z0-9]+([._/-][a-z0-9]+)*$", coalesce(value.repository_name, key))) || length(coalesce(value.repository_name, "${var.application}-${var.name}-${key}")) > 205]) == 0
    error_message = "public_repositories keys and repository_name must have lowercase letters and digits, with single . _ - or / between them, and the full name at most 205 characters. Invalid keys: ${join(", ", [for key, value in var.public_repositories : key if !can(regex("^[a-z0-9]+([._/-][a-z0-9]+)*$", coalesce(value.repository_name, key))) || length(coalesce(value.repository_name, "${var.application}-${var.name}-${key}")) > 205])}."
  }

  validation {
    condition     = length([for key, value in var.public_repositories : key if !try(value.architectures == null ? true : length(setsubtract(value.architectures, ["ARM", "ARM 64", "x86", "x86-64"])) == 0, false) || !try(value.operating_systems == null ? true : length(setsubtract(value.operating_systems, ["Linux", "Windows"])) == 0, false)]) == 0
    error_message = "public_repositories[*].architectures can be ARM, ARM 64, x86 and x86-64, and operating_systems Linux and Windows. Invalid keys: ${join(", ", [for key, value in var.public_repositories : key if !try(value.architectures == null ? true : length(setsubtract(value.architectures, ["ARM", "ARM 64", "x86", "x86-64"])) == 0, false) || !try(value.operating_systems == null ? true : length(setsubtract(value.operating_systems, ["Linux", "Windows"])) == 0, false)])}."
  }

  validation {
    condition     = length([for key, value in var.public_repositories : key if length(value.description == null ? "" : value.description) > 1024 || length(value.about == null ? "" : value.about) > 25600 || length(value.usage == null ? "" : value.usage) > 25600]) == 0
    error_message = "public_repositories[*].description can have 1024 characters, about and usage 25600. Invalid keys: ${join(", ", [for key, value in var.public_repositories : key if length(value.description == null ? "" : value.description) > 1024 || length(value.about == null ? "" : value.about) > 25600 || length(value.usage == null ? "" : value.usage) > 25600])}."
  }

  validation {
    condition     = length([for key, value in var.public_repositories : key if length([for principal in value.push_from == null ? [] : value.push_from : principal if !can(regex("^([0-9]{12}|arn:aws[a-z-]*:iam::[0-9]{12}:(root|role/[A-Za-z0-9+=,.@_/-]+|user/[A-Za-z0-9+=,.@_/-]+))$", principal))]) > 0]) == 0
    error_message = "public_repositories[*].push_from takes account IDs of 12 digits, or ARNs of IAM roles, users or account roots. Invalid keys: ${join(", ", [for key, value in var.public_repositories : key if length([for principal in value.push_from == null ? [] : value.push_from : principal if !can(regex("^([0-9]{12}|arn:aws[a-z-]*:iam::[0-9]{12}:(root|role/[A-Za-z0-9+=,.@_/-]+|user/[A-Za-z0-9+=,.@_/-]+))$", principal))]) > 0])}."
  }
}

variable "pull_through_cache" {
  description = "Copies of images of other registries, by the prefix that you pull with, such as docker-hub. upstream is docker-hub, ecr-public, github, gitlab, kubernetes, quay or chainguard, or the address of a registry (*.azurecr.io, *.dkr.ecr.*.amazonaws.com). secret_arn is a secret with a name that starts with ecr-pullthroughcache/ and with the key of AWS (encryption = aws_key), because ECR cannot read a secret with your own key. docker-hub, github, gitlab, chainguard and Azure need it. role_arn is for the registry of another account. upstream_prefix limits it to a part of the other registry."
  type = map(object({
    upstream        = string
    secret_arn      = optional(string, null)
    role_arn        = optional(string, null)
    upstream_prefix = optional(string, null)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length([for key, value in var.pull_through_cache : key if !can(regex("^(ROOT|[a-z0-9]+([._/-][a-z0-9]+)*)$", key)) || length(key) < 2 || length(key) > 30]) == 0
    error_message = "pull_through_cache keys must be 2 to 30 lowercase letters and digits, with single . _ - or / between them, or ROOT. Invalid keys: ${join(", ", [for key, value in var.pull_through_cache : key if !can(regex("^(ROOT|[a-z0-9]+([._/-][a-z0-9]+)*)$", key)) || length(key) < 2 || length(key) > 30])}."
  }

  validation {
    condition     = length([for key, value in var.pull_through_cache : key if !contains(["docker-hub", "ecr-public", "github", "gitlab", "kubernetes", "quay", "chainguard"], value.upstream) && !can(regex("^([a-z0-9]+(-[a-z0-9]+)*[.]azurecr[.]io|[0-9]{12}[.]dkr[.]ecr[.][a-z0-9-]+[.]amazonaws[.]com([.]cn)?)$", value.upstream))]) == 0
    error_message = "pull_through_cache[*].upstream must be docker-hub, ecr-public, github, gitlab, kubernetes, quay or chainguard, or the address of an Azure or ECR registry. Invalid keys: ${join(", ", [for key, value in var.pull_through_cache : key if !contains(["docker-hub", "ecr-public", "github", "gitlab", "kubernetes", "quay", "chainguard"], value.upstream) && !can(regex("^([a-z0-9]+(-[a-z0-9]+)*[.]azurecr[.]io|[0-9]{12}[.]dkr[.]ecr[.][a-z0-9-]+[.]amazonaws[.]com([.]cn)?)$", value.upstream))])}."
  }

  validation {
    condition     = length([for key, value in var.pull_through_cache : key if contains(["docker-hub", "github", "gitlab", "chainguard"], value.upstream) && value.secret_arn == null || endswith(value.upstream, ".azurecr.io") && value.secret_arn == null]) == 0
    error_message = "pull_through_cache[*].secret_arn is needed for docker-hub, github, gitlab, chainguard and Azure. Invalid keys: ${join(", ", [for key, value in var.pull_through_cache : key if contains(["docker-hub", "github", "gitlab", "chainguard"], value.upstream) && value.secret_arn == null || endswith(value.upstream, ".azurecr.io") && value.secret_arn == null])}."
  }

  validation {
    condition     = length([for key, value in var.pull_through_cache : key if value.secret_arn == null ? false : !can(regex("^arn:aws[a-z-]*:secretsmanager:[a-z0-9-]+:[0-9]{12}:secret:ecr-pullthroughcache/.+$", value.secret_arn))]) == 0
    error_message = "pull_through_cache[*].secret_arn must be the ARN of a secret with a name that starts with ecr-pullthroughcache/. AWS takes no other. Invalid keys: ${join(", ", [for key, value in var.pull_through_cache : key if value.secret_arn == null ? false : !can(regex("^arn:aws[a-z-]*:secretsmanager:[a-z0-9-]+:[0-9]{12}:secret:ecr-pullthroughcache/.+$", value.secret_arn))])}."
  }

  validation {
    condition     = length([for key, value in var.pull_through_cache : key if value.role_arn == null ? false : !can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/.+$", value.role_arn)) || !strcontains(value.upstream, ".dkr.ecr.")]) == 0
    error_message = "pull_through_cache[*].role_arn must be the ARN of an IAM role, and works only with an ECR registry. Invalid keys: ${join(", ", [for key, value in var.pull_through_cache : key if value.role_arn == null ? false : !can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/.+$", value.role_arn)) || !strcontains(value.upstream, ".dkr.ecr.")])}."
  }
}

variable "encryption" {
  description = "Encryption of the private repositories: customer_key uses kms_key_arn, aws_key uses the key of AWS. ECR always encrypts. Set once: a change needs a new repository, and AWS refuses to delete one with images."
  type        = string
  default     = "customer_key"
  nullable    = false

  validation {
    condition     = contains(["customer_key", "aws_key"], var.encryption)
    error_message = "encryption must be customer_key or aws_key. Got \"${var.encryption}\"."
  }
}

variable "kms_key_arn" {
  description = "ARN of your KMS key for the private repositories. Needed with encryption customer_key. Create it with security/kms."
  type        = string
  default     = null

  validation {
    condition     = var.kms_key_arn == null ? true : can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-[0-9a-f]{32}|[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12})$", var.kms_key_arn))
    error_message = "kms_key_arn must be the ARN of a KMS key, not an alias. Got \"${coalesce(var.kms_key_arn, "null")}\"."
  }

  validation {
    condition     = !(length(var.repositories) > 0) || (var.encryption == "customer_key") == (var.kms_key_arn != null)
    error_message = "kms_key_arn is needed with encryption customer_key, and must be left out with aws_key."
  }
}

variable "alerts" {
  description = "Messages to an SNS topic about the private repositories of this call, by a label, off by default. events: image_pushed, image_deleted, scan_finished and critical_findings, which needs basic scanning. enabled = false pauses it. The topic and its key must allow events.amazonaws.com."
  type = map(object({
    sns_topic_arn = string
    events        = optional(set(string), ["critical_findings"])
    enabled       = optional(bool, true)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length([for key, value in var.alerts : key if !can(regex("^[a-z][a-z0-9-]*$", key)) || length("${var.application}-${var.environment}-${var.name}-ecr-${key}") > 64]) == 0
    error_message = "alerts keys must start with a lowercase letter and have only lowercase letters, digits and -, and <application>-<environment>-<name>-ecr-<key> at most 64 characters. Invalid keys: ${join(", ", [for key, value in var.alerts : key if !can(regex("^[a-z][a-z0-9-]*$", key)) || length("${var.application}-${var.environment}-${var.name}-ecr-${key}") > 64])}."
  }

  validation {
    condition     = length([for key, value in var.alerts : key if !can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}$", value.sns_topic_arn))]) == 0
    error_message = "alerts[*].sns_topic_arn must be the ARN of a standard SNS topic. EventBridge cannot send to a FIFO topic. Invalid keys: ${join(", ", [for key, value in var.alerts : key if !can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}$", value.sns_topic_arn))])}."
  }

  validation {
    condition     = length([for key, value in var.alerts : key if length(value.events) == 0 || length(setsubtract(value.events, ["image_pushed", "image_deleted", "scan_finished", "critical_findings"])) > 0]) == 0
    error_message = "alerts[*].events must be image_pushed, image_deleted, scan_finished or critical_findings. Invalid keys: ${join(", ", [for key, value in var.alerts : key if length(value.events) == 0 || length(setsubtract(value.events, ["image_pushed", "image_deleted", "scan_finished", "critical_findings"])) > 0])}."
  }

  validation {
    condition     = length(var.alerts) == 0 || length(var.repositories) > 0
    error_message = "alerts need a repository in repositories."
  }
}
