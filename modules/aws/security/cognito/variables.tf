variable "application" {
  description = "Application name. First part of the user pool name <application>-<environment>-<name> and the Application tag. Letters, digits, hyphens and underscores."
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
  description = "Name part. The user pool is named <application>-<environment>-<name>. Letters, digits, hyphens and underscores. The rendered name is validated, not truncated: at most 128 characters."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_-]+$", var.name))
    error_message = "name is \"${var.name}\". Allowed: one or more letters, digits, hyphens or underscores."
  }

  validation {
    condition     = length("${var.application}-${var.environment}-${var.name}") <= 128
    error_message = "The rendered user pool name has ${length("${var.application}-${var.environment}-${var.name}")} characters. Allowed: at most 128. Shorten application or name."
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
  description = "ARN or key ID of the customer managed KMS key. Encrypts the module's CloudWatch log group, and the custom email sender payloads when lambda_triggers.custom_email_sender is set. Required. Create the key with security/kms at the root of your stack and pass its arn. The user pool's own data is encrypted by Cognito and is not a KMS input. Aliases are not accepted."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-)?[0-9a-f-]+$", var.kms_key_arn)) || can(regex("^[0-9a-f-]{36}$|^mrk-[0-9a-f]{32}$", var.kms_key_arn))
    error_message = "kms_key_arn must be a KMS key ARN or key ID. Aliases and AWS managed keys are not accepted."
  }
}

variable "user_pool" {
  description = "User pool settings. Sign-in is by email address only. See the README for each field, its default and the cross-field rules."
  type = object({
    tier                         = optional(string, "ESSENTIALS")
    mfa_configuration            = optional(string, "ON")
    advanced_security_mode       = optional(string, "OFF")
    deletion_protection          = optional(string, "ACTIVE")
    allow_admin_create_user_only = optional(bool, true)
    allowed_first_auth_factors   = optional(list(string), ["PASSWORD", "EMAIL_OTP"])
    read_attributes              = optional(list(string), null)
    write_attributes             = optional(list(string), null)
    password_policy = optional(object({
      minimum_length                   = optional(number, 12)
      require_lowercase                = optional(bool, true)
      require_uppercase                = optional(bool, true)
      require_numbers                  = optional(bool, true)
      require_symbols                  = optional(bool, true)
      temporary_password_validity_days = optional(number, 7)
    }), {})
    invite_email = optional(object({
      subject = optional(string, "Your account is ready")
      message = optional(string, "Your username is {username} and temporary password is {####}.")
    }), {})
    email_verification = optional(object({
      subject = optional(string, "Verify your email address")
      message = optional(string, "Your verification code is {####}.")
    }), {})
  })
  default  = {}
  nullable = false

  validation {
    condition     = contains(["LITE", "ESSENTIALS", "PLUS"], var.user_pool.tier)
    error_message = "user_pool.tier is \"${var.user_pool.tier}\". Allowed values: LITE, ESSENTIALS, PLUS."
  }

  validation {
    condition     = contains(["OFF", "ON", "OPTIONAL"], var.user_pool.mfa_configuration)
    error_message = "user_pool.mfa_configuration is \"${var.user_pool.mfa_configuration}\". Allowed values: OFF, ON, OPTIONAL."
  }

  validation {
    condition     = contains(["OFF", "AUDIT", "ENFORCED"], var.user_pool.advanced_security_mode)
    error_message = "user_pool.advanced_security_mode is \"${var.user_pool.advanced_security_mode}\". Allowed values: OFF, AUDIT, ENFORCED."
  }

  validation {
    condition     = var.user_pool.advanced_security_mode == "OFF" || var.user_pool.tier == "PLUS"
    error_message = "user_pool.advanced_security_mode is \"${var.user_pool.advanced_security_mode}\" and user_pool.tier is \"${var.user_pool.tier}\". Allowed: advanced security modes other than OFF need tier PLUS."
  }

  validation {
    condition     = contains(["ACTIVE", "INACTIVE"], var.user_pool.deletion_protection)
    error_message = "user_pool.deletion_protection is \"${var.user_pool.deletion_protection}\". Allowed values: ACTIVE, INACTIVE."
  }

  validation {
    condition     = alltrue([for factor in var.user_pool.allowed_first_auth_factors : contains(["PASSWORD", "EMAIL_OTP", "SMS_OTP", "WEB_AUTHN"], factor)]) && length(var.user_pool.allowed_first_auth_factors) > 0
    error_message = "user_pool.allowed_first_auth_factors ${jsonencode(var.user_pool.allowed_first_auth_factors)} is invalid. Allowed: a non-empty list of PASSWORD, EMAIL_OTP, SMS_OTP and WEB_AUTHN."
  }

  validation {
    condition     = var.user_pool.password_policy.minimum_length >= 6 && var.user_pool.password_policy.minimum_length <= 99
    error_message = "user_pool.password_policy.minimum_length is ${var.user_pool.password_policy.minimum_length}. Allowed: 6 to 99."
  }

  validation {
    condition     = var.user_pool.password_policy.temporary_password_validity_days >= 0 && var.user_pool.password_policy.temporary_password_validity_days <= 365
    error_message = "user_pool.password_policy.temporary_password_validity_days is ${var.user_pool.password_policy.temporary_password_validity_days}. Allowed: 0 to 365."
  }

  validation {
    condition     = can(regex("\\{####\\}", var.user_pool.email_verification.message)) && can(regex("\\{####\\}", var.user_pool.invite_email.message))
    error_message = "user_pool.email_verification.message and user_pool.invite_email.message must contain {####}. invite_email.message must also contain {username}."
  }

  validation {
    condition     = can(regex("\\{username\\}", var.user_pool.invite_email.message))
    error_message = "user_pool.invite_email.message must contain {username}."
  }
}

variable "email" {
  description = "Email sending. COGNITO_DEFAULT uses Cognito's sender (limited daily quota). DEVELOPER sends through the SES identity in ses_arn."
  type = object({
    sending_account        = optional(string, "COGNITO_DEFAULT")
    ses_arn                = optional(string, null)
    from_email_address     = optional(string, null)
    reply_to_email_address = optional(string, null)
    configuration_set      = optional(string, null)
  })
  default  = {}
  nullable = false

  validation {
    condition     = contains(["COGNITO_DEFAULT", "DEVELOPER"], var.email.sending_account)
    error_message = "email.sending_account is \"${var.email.sending_account}\". Allowed values: COGNITO_DEFAULT, DEVELOPER."
  }

  validation {
    condition     = var.email.sending_account != "DEVELOPER" || var.email.ses_arn != null
    error_message = "email.sending_account is DEVELOPER and email.ses_arn is null. Allowed: DEVELOPER needs an SES identity ARN in email.ses_arn."
  }

  validation {
    condition     = var.email.ses_arn == null || can(regex("^arn:aws[a-z-]*:ses:[a-z0-9-]+:[0-9]{12}:identity/.+$", var.email.ses_arn))
    error_message = "email.ses_arn is \"${coalesce(var.email.ses_arn, "null")}\". Allowed: an SES identity ARN arn:<partition>:ses:<region>:<account>:identity/<domain or address>."
  }
}

variable "lambda_triggers" {
  description = "Lambda triggers, each as a function ARN or null. custom_email_sender replaces Cognito's email sender and is encrypted with kms_key_arn."
  type = object({
    create_auth_challenge          = optional(string, null)
    custom_message                 = optional(string, null)
    define_auth_challenge          = optional(string, null)
    post_authentication            = optional(string, null)
    post_confirmation              = optional(string, null)
    pre_authentication             = optional(string, null)
    pre_sign_up                    = optional(string, null)
    pre_token_generation           = optional(string, null)
    user_migration                 = optional(string, null)
    verify_auth_challenge_response = optional(string, null)
    custom_email_sender = optional(object({
      lambda_arn     = string
      lambda_version = optional(string, "V1_0")
    }), null)
  })
  default  = {}
  nullable = false

  validation {
    condition = alltrue([
      for arn in [
        var.lambda_triggers.create_auth_challenge,
        var.lambda_triggers.custom_message,
        var.lambda_triggers.define_auth_challenge,
        var.lambda_triggers.post_authentication,
        var.lambda_triggers.post_confirmation,
        var.lambda_triggers.pre_authentication,
        var.lambda_triggers.pre_sign_up,
        var.lambda_triggers.pre_token_generation,
        var.lambda_triggers.user_migration,
        var.lambda_triggers.verify_auth_challenge_response,
        try(var.lambda_triggers.custom_email_sender.lambda_arn, null),
      ] : arn == null || can(regex("^arn:aws[a-z-]*:lambda:[a-z0-9-]+:[0-9]{12}:function:[A-Za-z0-9_-]{1,64}(:[A-Za-z0-9_$-]+)?$", arn))
    ])
    error_message = "A lambda_triggers ARN is not a Lambda function ARN. Allowed: arn:<partition>:lambda:<region>:<account>:function:<name>[:<qualifier>], or null."
  }

  validation {
    condition     = var.lambda_triggers.custom_email_sender == null || contains(["V1_0"], var.lambda_triggers.custom_email_sender.lambda_version)
    error_message = "lambda_triggers.custom_email_sender.lambda_version is \"${try(var.lambda_triggers.custom_email_sender.lambda_version, "")}\". Allowed value: V1_0."
  }
}

variable "clients" {
  description = "App clients keyed by a short key (the client name is <application>-<environment>-<name>-<key>). generate_secret stores the secret in state; leave it false for public clients."
  type = map(object({
    generate_secret               = optional(bool, false)
    explicit_auth_flows           = optional(list(string), ["ALLOW_REFRESH_TOKEN_AUTH", "ALLOW_USER_SRP_AUTH"])
    prevent_user_existence_errors = optional(string, "ENABLED")
    access_token_validity_minutes = optional(number, 60)
    id_token_validity_minutes     = optional(number, 60)
    refresh_token_validity_days   = optional(number, 30)
    read_attributes               = optional(list(string), null)
    write_attributes              = optional(list(string), null)
    callback_urls                 = optional(list(string), [])
    logout_urls                   = optional(list(string), [])
    supported_identity_providers  = optional(list(string), ["COGNITO"])
    oauth = optional(object({
      flows  = list(string)
      scopes = list(string)
    }), null)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in keys(var.clients) : can(regex("^[a-z][a-z0-9-]{0,40}$", key))])
    error_message = "A clients key is invalid. Allowed: lowercase letters, digits and hyphens, starting with a letter, at most 41 characters."
  }

  validation {
    condition = alltrue([for client in values(var.clients) : alltrue([
      for flow in client.explicit_auth_flows : contains([
        "ALLOW_ADMIN_USER_PASSWORD_AUTH", "ALLOW_CUSTOM_AUTH", "ALLOW_USER_PASSWORD_AUTH",
        "ALLOW_USER_SRP_AUTH", "ALLOW_REFRESH_TOKEN_AUTH", "ALLOW_USER_AUTH",
      ], flow)
    ])])
    error_message = "A clients explicit_auth_flows value is not allowed. Allowed: ALLOW_ADMIN_USER_PASSWORD_AUTH, ALLOW_CUSTOM_AUTH, ALLOW_USER_PASSWORD_AUTH, ALLOW_USER_SRP_AUTH, ALLOW_REFRESH_TOKEN_AUTH, ALLOW_USER_AUTH."
  }

  validation {
    condition     = alltrue([for client in values(var.clients) : client.access_token_validity_minutes >= 5 && client.access_token_validity_minutes <= 1440 && client.id_token_validity_minutes >= 5 && client.id_token_validity_minutes <= 1440])
    error_message = "clients access_token_validity_minutes and id_token_validity_minutes must be 5 to 1440."
  }

  validation {
    condition     = alltrue([for client in values(var.clients) : client.refresh_token_validity_days >= 1 && client.refresh_token_validity_days <= 3650])
    error_message = "clients refresh_token_validity_days must be 1 to 3650."
  }

  validation {
    condition = alltrue([for client in values(var.clients) : client.oauth == null || (
      length(client.oauth.flows) > 0
      && alltrue([for flow in client.oauth.flows : contains(["code", "implicit", "client_credentials"], flow)])
      && (length(client.oauth.flows) == 1 && contains(client.oauth.flows, "client_credentials") || length(client.callback_urls) > 0)
    )])
    error_message = "clients oauth.flows must be a non-empty subset of code, implicit and client_credentials. code and implicit need callback_urls. client_credentials cannot be combined with other flows."
  }
}

variable "groups" {
  description = "User groups keyed by group name. role_arn is an IAM role the caller creates, referenced here (never created by this module)."
  type = map(object({
    description = optional(string, null)
    precedence  = optional(number, null)
    role_arn    = optional(string, null)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in keys(var.groups) : can(regex("^[A-Za-z0-9_+=,.@-]{1,128}$", key))])
    error_message = "A groups key is invalid. Allowed: 1 to 128 characters of letters, digits and _+=,.@- (group names)."
  }

  validation {
    condition     = alltrue([for group in values(var.groups) : group.role_arn == null || can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/.+$", group.role_arn))])
    error_message = "A groups role_arn is not an IAM role ARN. Allowed: arn:<partition>:iam::<account>:role/<path and name>, or null."
  }
}

variable "domain" {
  description = "Hosted UI domain. A prefix (for example my-app) gives <prefix>.auth.<region>.amazoncognito.com. A custom domain (contains a dot) needs certificate_arn, an ACM certificate in us-east-1 that covers the domain. Null creates no domain."
  type = object({
    name            = string
    certificate_arn = optional(string, null)
  })
  default = null

  validation {
    condition     = var.domain == null || (can(regex("\\.", var.domain.name)) ? length(var.domain.name) <= 63 : can(regex("^[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?$", var.domain.name)))
    error_message = "domain.name is \"${try(var.domain.name, "")}\". Allowed: a prefix of 1 to 63 lowercase letters, digits and hyphens, or a custom domain name containing a dot."
  }

  validation {
    condition     = var.domain == null || (can(regex("\\.", var.domain.name)) ? var.domain.certificate_arn != null : var.domain.certificate_arn == null)
    error_message = "domain: a custom domain needs certificate_arn, and a prefix domain must not set it."
  }

  validation {
    condition     = var.domain == null || var.domain.certificate_arn == null || can(regex("^arn:aws[a-z-]*:acm:us-east-1:[0-9]{12}:certificate/[0-9a-f-]+$", var.domain.certificate_arn))
    error_message = "domain.certificate_arn must be an ACM certificate ARN in us-east-1 (Cognito requires it there)."
  }
}

variable "identity_pools" {
  description = "Identity pools keyed by name (the pool is named <application>-<environment>-<name>-<key>). client_keys link to clients. Role ARNs are referenced, not created."
  type = map(object({
    allow_unauthenticated    = optional(bool, false)
    client_keys              = optional(list(string), [])
    authenticated_role_arn   = optional(string, null)
    unauthenticated_role_arn = optional(string, null)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in keys(var.identity_pools) : can(regex("^[a-z][a-z0-9-]{0,40}$", key))])
    error_message = "An identity_pools key is invalid. Allowed: lowercase letters, digits and hyphens, starting with a letter, at most 41 characters."
  }

  validation {
    condition     = alltrue([for pool in values(var.identity_pools) : alltrue([for key in pool.client_keys : contains(keys(var.clients), key)])])
    error_message = "identity_pools client_keys must each match a key in clients."
  }

  validation {
    condition = alltrue([for pool in values(var.identity_pools) : alltrue([
      for arn in [pool.authenticated_role_arn, pool.unauthenticated_role_arn] : arn == null || can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/.+$", arn))
    ])])
    error_message = "identity_pools role ARNs must be IAM role ARNs or null."
  }

  validation {
    condition     = alltrue([for pool in values(var.identity_pools) : pool.unauthenticated_role_arn == null || pool.allow_unauthenticated])
    error_message = "identity_pools unauthenticated_role_arn is set but allow_unauthenticated is false. Allowed: set allow_unauthenticated = true with an unauthenticated role."
  }
}

variable "custom_schema_attributes" {
  description = "Custom user attributes, added as custom:<name>. Attributes cannot be removed or have their type changed after the pool exists."
  type = list(object({
    name                = string
    attribute_data_type = string
    mutable             = optional(bool, true)
    required            = optional(bool, false)
    min_length          = optional(number, null)
    max_length          = optional(number, null)
  }))
  default  = []
  nullable = false

  validation {
    condition     = alltrue([for attribute in var.custom_schema_attributes : can(regex("^[A-Za-z0-9_-]{1,20}$", attribute.name))])
    error_message = "custom_schema_attributes name must be 1 to 20 letters, digits, hyphens or underscores."
  }

  validation {
    condition     = alltrue([for attribute in var.custom_schema_attributes : contains(["String", "Number", "Boolean", "DateTime"], attribute.attribute_data_type)])
    error_message = "custom_schema_attributes attribute_data_type is invalid. Allowed: String, Number, Boolean, DateTime."
  }

  validation {
    condition     = alltrue([for attribute in var.custom_schema_attributes : attribute.attribute_data_type == "String" || (attribute.min_length == null && attribute.max_length == null)])
    error_message = "custom_schema_attributes min_length and max_length apply to String attributes only."
  }
}

variable "cloudwatch_logs" {
  description = "User pool logs (user notifications and auth events) to a CloudWatch log group named /aws/cognito/<application>-<environment>-<name>, encrypted with kms_key_arn. On by default."
  type = object({
    enabled           = optional(bool, true)
    log_level         = optional(string, "ERROR")
    retention_in_days = optional(number, 30)
  })
  default  = {}
  nullable = false

  validation {
    condition     = contains(["ERROR", "INFO"], var.cloudwatch_logs.log_level)
    error_message = "cloudwatch_logs.log_level is \"${var.cloudwatch_logs.log_level}\". Allowed values: ERROR, INFO."
  }

  validation {
    condition     = var.cloudwatch_logs.retention_in_days >= 1 && var.cloudwatch_logs.retention_in_days <= 3653
    error_message = "cloudwatch_logs.retention_in_days is ${var.cloudwatch_logs.retention_in_days}. Allowed: 1 to 3653 (use a value CloudWatch Logs accepts)."
  }
}
