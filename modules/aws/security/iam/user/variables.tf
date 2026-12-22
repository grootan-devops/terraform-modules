variable "application" {
  description = "First part of the user name <application>-<environment>-<name>."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_+=.@-]+$", var.application))
    error_message = "application must be non-empty and contain only letters, digits and _ + = . @ - (the IAM name character set without the comma, which IAM tag values reject). Got \"${var.application}\"."
  }
}

variable "environment" {
  description = "Environment label: dev, staging or prod. No default depends on it."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "environment must be one of dev, staging or prod. Got \"${var.environment}\"."
  }
}

variable "name" {
  description = "Last part of the user name. A name above the IAM limit is shortened and ends in a hash."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_+=.@-]+$", var.name))
    error_message = "name must be non-empty and contain only letters, digits and _ + = . @ - (the IAM name character set without the comma, which IAM tag values reject). Got \"${var.name}\"."
  }

  validation {
    condition     = length(var.application) + length(var.environment) + length(var.name) + 2 <= 256
    error_message = "The rendered name <application>-<environment>-<name> must be at most 256 characters (the Name tag value limit). Got application=${length(var.application)}, environment=${length(var.environment)}, name=${length(var.name)}, rendered=${length(var.application) + length(var.environment) + length(var.name) + 2}."
  }
}

variable "tags" {
  description = "Additional tags. At most 46. The governance tags Application, Environment, Name and ManagedBy always win."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(var.tags) <= 46
    error_message = "tags allows at most 46 entries (IAM takes 50 tags and the 4 governance tags use the rest). Got ${length(var.tags)}."
  }

  validation {
    condition = alltrue([
      for key, value in var.tags :
      can(regex("^[\\p{L}\\p{Z}\\p{N}_.:/=+@-]{1,128}$", key)) && can(regex("^[\\p{L}\\p{Z}\\p{N}_.:/=+@-]{0,256}$", value))
    ])
    error_message = "tags keys must be 1 to 128 and values 0 to 256 characters of letters, digits, spaces and _ . : / = + @ -. Invalid keys: ${join(", ", [for key, value in var.tags : key if !(can(regex("^[\\p{L}\\p{Z}\\p{N}_.:/=+@-]{1,128}$", key)) && can(regex("^[\\p{L}\\p{Z}\\p{N}_.:/=+@-]{0,256}$", value)))])}."
  }

  validation {
    condition     = alltrue([for key in keys(var.tags) : !startswith(lower(key), "aws:")])
    error_message = "tags keys must not start with aws: in any case (reserved by AWS). Invalid: ${join(", ", [for key in keys(var.tags) : key if startswith(lower(key), "aws:")])}."
  }

  validation {
    condition     = length(distinct([for key in keys(var.tags) : lower(key)])) == length(var.tags)
    error_message = "tags keys must be unique ignoring case (IAM tag keys are not case-sensitive). Got: ${join(", ", keys(var.tags))}."
  }

  validation {
    condition = alltrue([
      for key in keys(var.tags) :
      !contains(["application", "environment", "name", "managedby"], lower(key)) || contains(["Application", "Environment", "Name", "ManagedBy"], key)
    ])
    error_message = "tags keys must not differ only by case from a governance tag (Application, Environment, Name, ManagedBy). Invalid: ${join(", ", [for key in keys(var.tags) : key if contains(["application", "environment", "name", "managedby"], lower(key)) && !contains(["Application", "Environment", "Name", "ManagedBy"], key)])}."
  }
}

variable "path" {
  description = "IAM path of the user. Changing it changes the ARN."
  type        = string
  default     = "/"
  nullable    = false

  validation {
    condition     = length(var.path) <= 512 && can(regex("^/$|^/[!-~]+/$", var.path))
    error_message = "path must be / or start and end with / with printable ASCII between, at most 512 characters. Got \"${var.path}\" (${length(var.path)} characters)."
  }
}

variable "permissions_boundary_arn" {
  description = "Policy ARN that caps what the user can do. Null sets none."
  type        = string
  default     = null

  validation {
    condition     = var.permissions_boundary_arn == null ? true : can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", var.permissions_boundary_arn)) && length(var.permissions_boundary_arn) >= 20 && length(var.permissions_boundary_arn) <= 2048
    error_message = "permissions_boundary_arn must be null or an IAM policy ARN (arn:<partition>:iam::<aws or account>:policy/<path><name>, 20 to 2,048 characters). Got \"${coalesce(var.permissions_boundary_arn, "null")}\"."
  }
}

variable "force_destroy" {
  description = "Destroy the user even if it has access keys, a console password or MFA devices from outside this module. With false, the destroy fails if there are any."
  type        = bool
  default     = false
  nullable    = false
}

variable "groups" {
  description = "Names of the groups the user is in, for example the id output of security/iam/group. Groups that the user was added to elsewhere are left alone."
  type        = set(string)
  default     = []
  nullable    = false

  validation {
    condition     = length(var.groups) <= 10
    error_message = "groups allows at most 10 entries (an IAM quota). Got ${length(var.groups)}."
  }

  validation {
    condition     = alltrue([for group in var.groups : can(regex("^[A-Za-z0-9_+=,.@-]{1,128}$", group))])
    error_message = "groups must be group names of 1 to 128 letters, digits and _ + = , . @ -, not ARNs. Invalid: ${join(", ", [for group in var.groups : coalesce(group, "null") if !can(regex("^[A-Za-z0-9_+=,.@-]{1,128}$", group))])}."
  }
}

variable "inline_policies" {
  description = "Policies written directly on the user (aws_iam_user_policy): policy name to json (a full document) or statements (Sid to effect, actions, resources and conditions)."
  type = map(object({
    json = optional(string, null)
    statements = optional(map(object({
      effect    = optional(string, "Allow")
      actions   = list(string)
      resources = list(string)
      conditions = optional(list(object({
        test     = string
        variable = string
        values   = list(string)
      })), [])
    })), {})
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for policy in values(var.inline_policies) : policy != null])
    error_message = "inline_policies entries must not be null; remove the key instead. Null keys: ${join(", ", [for key, policy in var.inline_policies : key if policy == null])}."
  }

  validation {
    condition     = alltrue([for key, policy in var.inline_policies : can(regex("^[A-Za-z0-9_+=,.@-]{1,128}$", key))])
    error_message = "inline_policies keys must be 1 to 128 letters, digits and _ + = , . @ -. Invalid keys: ${join(", ", [for key, policy in var.inline_policies : key if !(can(regex("^[A-Za-z0-9_+=,.@-]{1,128}$", key)))])}."
  }

  validation {
    condition     = alltrue([for key, policy in var.inline_policies : policy == null || try((policy.json != null) != (length(policy.statements) > 0), false)])
    error_message = "inline_policies entries need exactly one of json and statements. Invalid keys: ${join(", ", [for key, policy in var.inline_policies : key if !(policy == null || try((policy.json != null) != (length(policy.statements) > 0), false))])}."
  }

  validation {
    condition     = alltrue([for key, policy in var.inline_policies : policy == null || try(policy.json == null ? true : can(keys(jsondecode(policy.json))), false)])
    error_message = "inline_policies[*].json must be a policy document: a JSON object. Invalid keys: ${join(", ", [for key, policy in var.inline_policies : key if !(policy == null || try(policy.json == null ? true : can(keys(jsondecode(policy.json))), false))])}."
  }

  validation {
    condition     = alltrue([for key, policy in var.inline_policies : policy == null || try(alltrue([for sid in keys(policy.statements) : can(regex("^[A-Za-z0-9]+$", sid))]), false)])
    error_message = "inline_policies[*].statements keys become the Sid: letters and digits only. Invalid keys: ${join(", ", [for key, policy in var.inline_policies : key if !(policy == null || try(alltrue([for sid in keys(policy.statements) : can(regex("^[A-Za-z0-9]+$", sid))]), false))])}."
  }

  validation {
    condition     = alltrue([for key, policy in var.inline_policies : policy == null || try(alltrue([for statement in values(policy.statements) : contains(["Allow", "Deny"], statement.effect)]), false)])
    error_message = "inline_policies[*].statements[*].effect must be Allow or Deny. Invalid keys: ${join(", ", [for key, policy in var.inline_policies : key if !(policy == null || try(alltrue([for statement in values(policy.statements) : contains(["Allow", "Deny"], statement.effect)]), false))])}."
  }

  validation {
    condition     = alltrue([for key, policy in var.inline_policies : policy == null || try(alltrue([for statement in values(policy.statements) : length(statement.actions) > 0 && alltrue([for action in statement.actions : can(regex(statement.effect == "Deny" ? "^([*]|[a-z0-9-]+:[A-Za-z0-9*]+)$" : "^[a-z0-9-]+:[A-Za-z0-9]+$", action))])]), false)])
    error_message = "inline_policies[*].statements[*].actions need at least one service:Action. Allow takes exact names; only Deny accepts wildcards. Invalid keys: ${join(", ", [for key, policy in var.inline_policies : key if !(policy == null || try(alltrue([for statement in values(policy.statements) : length(statement.actions) > 0 && alltrue([for action in statement.actions : can(regex(statement.effect == "Deny" ? "^([*]|[a-z0-9-]+:[A-Za-z0-9*]+)$" : "^[a-z0-9-]+:[A-Za-z0-9]+$", action))])]), false))])}."
  }

  validation {
    condition     = alltrue([for key, policy in var.inline_policies : policy == null || try(alltrue([for statement in values(policy.statements) : length(statement.resources) > 0 && alltrue([for resource in statement.resources : resource == "*" || can(regex("^arn:aws[a-z-]*:", resource))])]), false)])
    error_message = "inline_policies[*].statements[*].resources need at least one ARN, or * for an action that has no resource type. Invalid keys: ${join(", ", [for key, policy in var.inline_policies : key if !(policy == null || try(alltrue([for statement in values(policy.statements) : length(statement.resources) > 0 && alltrue([for resource in statement.resources : resource == "*" || can(regex("^arn:aws[a-z-]*:", resource))])]), false))])}."
  }

  validation {
    condition     = alltrue([for key, policy in var.inline_policies : policy == null || try(alltrue([for statement in values(policy.statements) : alltrue([for condition in statement.conditions : length(condition.values) > 0]) && length(distinct([for condition in statement.conditions : format("%s %s", condition.test, lower(condition.variable))])) == length(statement.conditions)]), false)])
    error_message = "inline_policies[*].statements[*].conditions need at least one value each, and each test and variable pair may appear once. Invalid keys: ${join(", ", [for key, policy in var.inline_policies : key if !(policy == null || try(alltrue([for statement in values(policy.statements) : alltrue([for condition in statement.conditions : length(condition.values) > 0]) && length(distinct([for condition in statement.conditions : format("%s %s", condition.test, lower(condition.variable))])) == length(statement.conditions)]), false))])}."
  }
}

variable "managed_policy_arns" {
  description = "Existing policies to attach: stable label to policy ARN, AWS managed or your own."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = alltrue([for key in keys(var.managed_policy_arns) : can(regex("^[a-z][a-z0-9_]{0,63}$", key))])
    error_message = "managed_policy_arns keys must match ^[a-z][a-z0-9_]{0,63}$. Invalid: ${join(", ", [for key in keys(var.managed_policy_arns) : key if !can(regex("^[a-z][a-z0-9_]{0,63}$", key))])}."
  }

  validation {
    condition     = alltrue([for key, arn in var.managed_policy_arns : try(can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", arn)) && length(arn) >= 20 && length(arn) <= 2048, false)])
    error_message = "managed_policy_arns values must be IAM policy ARNs (arn:<partition>:iam::<aws or account>:policy/<path><name>, 20 to 2,048 characters). Invalid keys: ${join(", ", [for key, arn in var.managed_policy_arns : key if !try(can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", arn)) && length(arn) >= 20 && length(arn) <= 2048, false)])}."
  }

  validation {
    condition     = length(distinct(values(var.managed_policy_arns))) == length(var.managed_policy_arns)
    error_message = "managed_policy_arns must not list the same ARN under two keys. Duplicated: ${join(", ", distinct([for key, arn in var.managed_policy_arns : arn if length([for other in values(var.managed_policy_arns) : other if other == arn]) > 1]))}."
  }
}

variable "remove_unlisted_inline_policies" {
  description = "Remove inline policies that someone added to the user outside this module (aws_iam_user_policies_exclusive)."
  type        = bool
  default     = true
  nullable    = false
}

variable "remove_unlisted_policy_attachments" {
  description = "Detach policies that someone attached to the user outside this module (aws_iam_user_policy_attachments_exclusive). List policies attached by another stack in keep_policy_arns, or set false."
  type        = bool
  default     = true
  nullable    = false
}

variable "keep_inline_policy_names" {
  description = "Names of inline policies written by another stack or tool that remove_unlisted_inline_policies must leave alone. The policies of this module are always kept."
  type        = set(string)
  default     = []
  nullable    = false

  validation {
    condition     = alltrue([for name in var.keep_inline_policy_names : can(regex("^[A-Za-z0-9_+=,.@-]{1,128}$", name))])
    error_message = "keep_inline_policy_names must be 1 to 128 letters, digits and _ + = , . @ -. Invalid: ${join(", ", [for name in var.keep_inline_policy_names : coalesce(name, "null") if !can(regex("^[A-Za-z0-9_+=,.@-]{1,128}$", name))])}."
  }

  validation {
    condition     = length(var.keep_inline_policy_names) == 0 || var.remove_unlisted_inline_policies
    error_message = "keep_inline_policy_names has no effect when remove_unlisted_inline_policies is false. Got: ${join(", ", [for name in var.keep_inline_policy_names : coalesce(name, "null")])}."
  }
}

variable "keep_policy_arns" {
  description = "ARNs of policies attached by another stack or tool that remove_unlisted_policy_attachments must leave attached. A listed policy that is not attached gets attached. The policies of this module are always kept."
  type        = set(string)
  default     = []
  nullable    = false

  validation {
    condition     = alltrue([for arn in var.keep_policy_arns : can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", arn))])
    error_message = "keep_policy_arns must be IAM policy ARNs. Invalid: ${join(", ", [for arn in var.keep_policy_arns : coalesce(arn, "null") if !can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", arn))])}."
  }

  validation {
    condition     = length(var.keep_policy_arns) == 0 || var.remove_unlisted_policy_attachments
    error_message = "keep_policy_arns has no effect when remove_unlisted_policy_attachments is false. Got: ${join(", ", [for arn in var.keep_policy_arns : coalesce(arn, "null")])}."
  }

  validation {
    condition     = length(setunion(values(var.managed_policy_arns), var.keep_policy_arns)) <= 20
    error_message = "A user takes at most 20 managed policies. managed_policy_arns and keep_policy_arns together have ${length(setunion(values(var.managed_policy_arns), var.keep_policy_arns))}."
  }
}

variable "login_profile" {
  description = "Console password. Null creates none. The provider generates the password and encrypts it with pgp_key, which is keybase:<username> or a base64 public key, so it is never readable in the state. Changing any field creates a new password."
  type = object({
    pgp_key                 = string
    password_length         = optional(number, 20)
    password_reset_required = optional(bool, true)
  })
  default = null

  validation {
    condition     = var.login_profile == null || can(regex("^(keybase:[A-Za-z0-9_]+|[A-Za-z0-9+/=\\s]{100,})$", var.login_profile.pgp_key))
    error_message = "login_profile.pgp_key must be keybase:<username> or a base64 PGP public key without the BEGIN and END lines."
  }

  validation {
    condition     = var.login_profile == null || try(floor(var.login_profile.password_length) == var.login_profile.password_length && var.login_profile.password_length >= 14 && var.login_profile.password_length <= 128, false)
    error_message = "login_profile.password_length must be a whole number from 14 to 128. Got ${try(coalesce(var.login_profile.password_length, 0), 0)}."
  }
}

variable "service_credentials" {
  description = "User name and password, or API key, for one AWS service. Per label: service_name, active, and expires_in_days, which API keys need and passwords do not support. The secret is in the state in plain text. A user takes two per service."
  type = map(object({
    service_name    = string
    active          = optional(bool, true)
    expires_in_days = optional(number, null)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for credential in values(var.service_credentials) : credential != null])
    error_message = "service_credentials entries must not be null; remove the key instead. Null keys: ${join(", ", [for key, credential in var.service_credentials : key if credential == null])}."
  }

  validation {
    condition     = alltrue([for key in keys(var.service_credentials) : can(regex("^[a-z][a-z0-9_-]{0,63}$", key))])
    error_message = "service_credentials keys must start with a lowercase letter and have only lowercase letters, digits, _ and -, at most 64. Invalid keys: ${join(", ", [for key in keys(var.service_credentials) : key if !can(regex("^[a-z][a-z0-9_-]{0,63}$", key))])}."
  }

  validation {
    condition     = alltrue([for key, credential in var.service_credentials : credential == null || try(contains(concat(["aws-external-anthropic.amazonaws.com", "bedrock.amazonaws.com", "cloudwatch.amazonaws.com", "logs.amazonaws.com"], ["cassandra.amazonaws.com", "codecommit.amazonaws.com"]), credential.service_name), false)])
    error_message = "service_credentials[*].service_name must be aws-external-anthropic, bedrock, cloudwatch, logs, cassandra or codecommit, followed by .amazonaws.com. Invalid keys: ${join(", ", [for key, credential in var.service_credentials : key if !(credential == null || try(contains(concat(["aws-external-anthropic.amazonaws.com", "bedrock.amazonaws.com", "cloudwatch.amazonaws.com", "logs.amazonaws.com"], ["cassandra.amazonaws.com", "codecommit.amazonaws.com"]), credential.service_name), false))])}."
  }

  validation {
    condition     = alltrue([for key, credential in var.service_credentials : credential == null || try(contains(["aws-external-anthropic.amazonaws.com", "bedrock.amazonaws.com", "cloudwatch.amazonaws.com", "logs.amazonaws.com"], credential.service_name) ? floor(credential.expires_in_days) == credential.expires_in_days && credential.expires_in_days >= 1 && credential.expires_in_days <= 36600 : credential.expires_in_days == null, false)])
    error_message = "service_credentials[*].expires_in_days must be 1 to 36600 whole days for an API key, so that no key lives forever by accident, and unset for cassandra and codecommit, which do not support it. Invalid keys: ${join(", ", [for key, credential in var.service_credentials : key if !(credential == null || try(contains(["aws-external-anthropic.amazonaws.com", "bedrock.amazonaws.com", "cloudwatch.amazonaws.com", "logs.amazonaws.com"], credential.service_name) ? floor(credential.expires_in_days) == credential.expires_in_days && credential.expires_in_days >= 1 && credential.expires_in_days <= 36600 : credential.expires_in_days == null, false))])}."
  }

  validation {
    condition     = alltrue([for service in distinct([for credential in values(var.service_credentials) : try(credential.service_name, "null")]) : length([for credential in values(var.service_credentials) : credential if try(credential.service_name, "null") == service]) <= 2])
    error_message = "service_credentials allows two entries per service (an IAM quota). Too many for: ${join(", ", [for service in distinct([for credential in values(var.service_credentials) : coalesce(try(credential.service_name, null), "null")]) : service if length([for credential in values(var.service_credentials) : credential if try(credential.service_name, "null") == service]) > 2])}."
  }
}

variable "ssh_public_keys" {
  description = "SSH public keys for AWS CodeCommit. Per label: public_key in ssh-rsa or PEM format, at least 2048 bits, and active. At most five."
  type = map(object({
    public_key = string
    active     = optional(bool, true)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for ssh in values(var.ssh_public_keys) : ssh != null])
    error_message = "ssh_public_keys entries must not be null; remove the key instead. Null keys: ${join(", ", [for key, ssh in var.ssh_public_keys : key if ssh == null])}."
  }

  validation {
    condition     = alltrue([for key in keys(var.ssh_public_keys) : can(regex("^[a-z][a-z0-9_-]{0,63}$", key))])
    error_message = "ssh_public_keys keys must start with a lowercase letter and have only lowercase letters, digits, _ and -, at most 64. Invalid keys: ${join(", ", [for key in keys(var.ssh_public_keys) : key if !can(regex("^[a-z][a-z0-9_-]{0,63}$", key))])}."
  }

  validation {
    condition     = alltrue([for key, ssh in var.ssh_public_keys : ssh == null || try(can(regex("^(ssh-rsa [A-Za-z0-9+/=]{300,}( .*)?|-----BEGIN PUBLIC KEY-----[A-Za-z0-9+/=\\s]+-----END PUBLIC KEY-----)\\s*$", ssh.public_key)), false)])
    error_message = "ssh_public_keys[*].public_key must be an RSA public key: one ssh-rsa line of at least 2048 bits, or a PEM PUBLIC KEY block. Never pass a private key. Invalid keys: ${join(", ", [for key, ssh in var.ssh_public_keys : key if !(ssh == null || try(can(regex("^(ssh-rsa [A-Za-z0-9+/=]{300,}( .*)?|-----BEGIN PUBLIC KEY-----[A-Za-z0-9+/=\\s]+-----END PUBLIC KEY-----)\\s*$", ssh.public_key)), false))])}."
  }

  validation {
    condition     = length(var.ssh_public_keys) <= 5
    error_message = "ssh_public_keys allows at most 5 entries (an IAM quota). Got ${length(var.ssh_public_keys)}."
  }
}

variable "signing_certificates" {
  description = "X.509 certificates that services such as the Amazon EC2 AMI tools check signatures with. Per label: certificate_body in PEM format, without the private key, and active. At most two."
  type = map(object({
    certificate_body = string
    active           = optional(bool, true)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for certificate in values(var.signing_certificates) : certificate != null])
    error_message = "signing_certificates entries must not be null; remove the key instead. Null keys: ${join(", ", [for key, certificate in var.signing_certificates : key if certificate == null])}."
  }

  validation {
    condition     = alltrue([for key in keys(var.signing_certificates) : can(regex("^[a-z][a-z0-9_-]{0,63}$", key))])
    error_message = "signing_certificates keys must start with a lowercase letter and have only lowercase letters, digits, _ and -, at most 64. Invalid keys: ${join(", ", [for key in keys(var.signing_certificates) : key if !can(regex("^[a-z][a-z0-9_-]{0,63}$", key))])}."
  }

  validation {
    condition     = alltrue([for key, certificate in var.signing_certificates : certificate == null || try(can(regex("^\\s*-----BEGIN CERTIFICATE-----[A-Za-z0-9+/=\\s]+-----END CERTIFICATE-----\\s*$", certificate.certificate_body)) && length(certificate.certificate_body) <= 16384, false)])
    error_message = "signing_certificates[*].certificate_body must be one PEM CERTIFICATE block of at most 16,384 characters. Never pass a private key. Invalid keys: ${join(", ", [for key, certificate in var.signing_certificates : key if !(certificate == null || try(can(regex("^\\s*-----BEGIN CERTIFICATE-----[A-Za-z0-9+/=\\s]+-----END CERTIFICATE-----\\s*$", certificate.certificate_body)) && length(certificate.certificate_body) <= 16384, false))])}."
  }

  validation {
    condition     = length(var.signing_certificates) <= 2
    error_message = "signing_certificates allows at most 2 entries (an IAM quota). Got ${length(var.signing_certificates)}."
  }
}
