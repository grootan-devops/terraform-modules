variable "application" {
  description = "First part of the name <application>-<environment>-<name>. Lowercase letters, digits and -."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]*$", var.application))
    error_message = "application must start with a lowercase letter and have only lowercase letters, digits and -. Got \"${var.application}\"."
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
  description = "Last part of the name <application>-<environment>-<name>. Lowercase letters, digits and -. All three together have at most 60 characters."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9-]*[a-z0-9]$", var.name))
    error_message = "name must end with a lowercase letter or digit and have only lowercase letters, digits and -. Got \"${var.name}\"."
  }

  validation {
    condition     = length("${var.application}-${var.environment}-${var.name}") <= 60
    error_message = "The name <application>-<environment>-<name> must be at most 60 characters, because it is also part of other names. Got ${length("${var.application}-${var.environment}-${var.name}")}."
  }
}

variable "tags" {
  description = "Additional tags. At most 46. The governance tags Application, Environment, Name and ManagedBy always win."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(var.tags) <= 46
    error_message = "tags allows at most 46 entries (AWS takes 50 tags and the 4 governance tags use the rest). Got ${length(var.tags)}."
  }

  validation {
    condition     = alltrue([for key, value in var.tags : can(regex("^[a-zA-Z0-9 +=._:/@-]{1,128}$", key)) && try(length(value) <= 256, false)])
    error_message = "tags keys must be 1 to 128 letters, digits, spaces and + = . _ : / @ -, and values at most 256 characters. Invalid keys: ${join(", ", [for key, value in var.tags : key if !(can(regex("^[a-zA-Z0-9 +=._:/@-]{1,128}$", key)) && try(length(value) <= 256, false))])}."
  }

  validation {
    condition     = alltrue([for key in keys(var.tags) : !startswith(lower(key), "aws:")])
    error_message = "tags keys must not start with aws: in any case (reserved by AWS). Invalid: ${join(", ", [for key in keys(var.tags) : key if startswith(lower(key), "aws:")])}."
  }
}

variable "encryption" {
  description = "Encryption of the log group of user_pool_logs: customer_key uses kms_key_arn, aws_key uses a key that AWS owns. The users themselves are always encrypted with a key that AWS owns, because the provider cannot set another one."
  type        = string
  default     = "customer_key"
  nullable    = false

  validation {
    condition     = contains(["customer_key", "aws_key"], var.encryption)
    error_message = "encryption must be customer_key or aws_key. Got \"${var.encryption}\"."
  }
}

variable "kms_key_arn" {
  description = "ARN of your symmetric KMS key, in the same account and Region. Needed for user_pool_logs with customer_key, and for the trigger custom_email_sender, whose codes it encrypts. Create it with security/kms."
  type        = string
  default     = null

  validation {
    condition     = var.kms_key_arn == null || can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/([0-9a-f-]{36}|mrk-[0-9a-f]{32})$", var.kms_key_arn))
    error_message = "kms_key_arn must be a KMS key ARN. Key IDs and aliases are not accepted. Got \"${coalesce(var.kms_key_arn, "null")}\"."
  }

  validation {
    condition     = var.kms_key_arn == null ? !local.uses_customer_key : var.encryption == "customer_key"
    error_message = "kms_key_arn is needed for user_pool_logs with encryption customer_key and for the trigger custom_email_sender, and not allowed with aws_key. Got encryption \"${var.encryption}\" and kms_key_arn \"${coalesce(var.kms_key_arn, "null")}\"."
  }
}

variable "plan" {
  description = "Feature plan of Cognito: essentials (default), free for the first 10,000 active users a month, or plus, which costs money from the first user. threat_protection, the log type sign_ins and accept_ip_address_of_the_app of a client work only with plus. You can change it at any time."
  type        = string
  default     = "essentials"
  nullable    = false

  validation {
    condition     = contains(["essentials", "plus"], var.plan)
    error_message = "plan must be essentials or plus. Got \"${var.plan}\"."
  }
}

variable "deletion_protection" {
  description = "AWS refuses to delete the user pool while this is true. Deleting it loses all users for good. Set false and apply before a destroy."
  type        = bool
  default     = true
  nullable    = false
}

variable "self_sign_up" {
  description = "true lets anybody on the internet register an account. With false (default) only an administrator creates users."
  type        = bool
  default     = false
  nullable    = false
}

variable "sign_in" {
  description = "How users prove who they are. Everybody signs in with the email address. first_factors: password, email_otp (a code by email, needs email) and passkey. mfa, a second factor: optional (default, a user may turn it on), required for everybody, or off. mfa_methods: authenticator_app and email (needs email). passkey sets the domain of the passkeys and if the device must check the user. remember_devices: off, ask or always; a remembered device can skip MFA."
  type = object({
    first_factors    = optional(set(string), ["password"])
    mfa              = optional(string, "optional")
    mfa_methods      = optional(set(string), ["authenticator_app"])
    remember_devices = optional(string, "off")
    passkey = optional(object({
      domain            = optional(string, null)
      user_verification = optional(string, "required")
    }), {})
  })
  default  = {}
  nullable = false
  validation {
    condition     = contains(var.sign_in.first_factors, "password") && length(setsubtract(var.sign_in.first_factors, ["password", "email_otp", "passkey"])) == 0
    error_message = "sign_in.first_factors must have password, and may have email_otp and passkey. AWS always needs password. Got: ${join(", ", var.sign_in.first_factors)}."
  }

  validation {
    condition     = contains(["required", "optional", "off"], var.sign_in.mfa)
    error_message = "sign_in.mfa must be required, optional or off. Got \"${var.sign_in.mfa}\"."
  }

  validation {
    condition     = var.sign_in.mfa != "required" || length(var.sign_in.first_factors) == 1
    error_message = "sign_in.first_factors allows only password while sign_in.mfa is required: AWS does not combine codes and passkeys with required MFA. Set mfa to optional or off. Got: ${join(", ", var.sign_in.first_factors)}."
  }

  validation {
    condition     = length(var.sign_in.mfa_methods) > 0 && length(setsubtract(var.sign_in.mfa_methods, ["authenticator_app", "email"])) == 0
    error_message = "sign_in.mfa_methods must have authenticator_app, email or both. Got: ${join(", ", var.sign_in.mfa_methods)}."
  }

  validation {
    condition     = var.email != null || !(contains(var.sign_in.first_factors, "email_otp") || (var.sign_in.mfa != "off" && contains(var.sign_in.mfa_methods, "email")))
    error_message = "sign_in uses codes by email, which AWS sends only through your own SES identity. Set email, or remove email_otp and email from first_factors and mfa_methods."
  }

  validation {
    condition     = contains(["off", "ask", "always"], var.sign_in.remember_devices)
    error_message = "sign_in.remember_devices must be off, ask or always. Got \"${var.sign_in.remember_devices}\"."
  }

  validation {
    condition     = contains(["required", "preferred"], var.sign_in.passkey.user_verification)
    error_message = "sign_in.passkey.user_verification must be required or preferred. Got \"${var.sign_in.passkey.user_verification}\"."
  }

  validation {
    condition     = var.sign_in.passkey.domain == null || can(regex("^[a-z0-9-]+(\\.[a-z0-9-]+)+$", var.sign_in.passkey.domain))
    error_message = "sign_in.passkey.domain must be a domain name such as example.com, without https://. Got \"${coalesce(var.sign_in.passkey.domain, "null")}\"."
  }
}

variable "password_policy" {
  description = "Rules for passwords. minimum_length is 6 to 99. history_size is the number of old passwords that a user cannot use again, 0 to 24. temporary_password_days is how long the password of an invitation works, 1 to 365."
  type = object({
    minimum_length          = optional(number, 12)
    require_lowercase       = optional(bool, true)
    require_uppercase       = optional(bool, true)
    require_numbers         = optional(bool, true)
    require_symbols         = optional(bool, true)
    history_size            = optional(number, 5)
    temporary_password_days = optional(number, 7)
  })
  default  = {}
  nullable = false
  validation {
    condition     = contains(range(6, 100), var.password_policy.minimum_length)
    error_message = "password_policy.minimum_length must be a whole number from 6 to 99. Got ${var.password_policy.minimum_length}."
  }

  validation {
    condition     = contains(range(0, 25), var.password_policy.history_size)
    error_message = "password_policy.history_size must be a whole number from 0 to 24. Got ${var.password_policy.history_size}."
  }

  validation {
    condition     = contains(range(1, 366), var.password_policy.temporary_password_days)
    error_message = "password_policy.temporary_password_days must be a whole number from 1 to 365. Got ${var.password_policy.temporary_password_days}."
  }
}

variable "email" {
  description = "Your own SES identity as the sender. null (default) uses the sender of Cognito, which allows only a few emails a day and is meant for tests. from is the sender address, with or without a name. The identity must be verified, see the README."
  type = object({
    ses_identity_arn  = string
    from              = string
    reply_to          = optional(string, null)
    configuration_set = optional(string, null)
  })
  default = null
  validation {
    condition     = var.email == null || can(regex("^arn:aws[a-z-]*:ses:([a-z0-9-]+|\\*):[0-9]{12}:identity/.+$", var.email.ses_identity_arn))
    error_message = "email.ses_identity_arn must be the ARN of an SES identity. Got \"${try(var.email.ses_identity_arn, "null")}\"."
  }

  validation {
    condition     = var.email == null || can(regex("@", var.email.from))
    error_message = "email.from must have an email address, such as login@example.com or Shop <login@example.com>. Got \"${try(var.email.from, "null")}\"."
  }
}

variable "messages" {
  description = "Subject and text of the emails. invitation goes to a user that an administrator creates and needs {username} and {####}. verification has the code for a new address or password. sign_in has the code of email_otp and MFA by email. The last two need {####}."
  type = object({
    invitation = optional(object({
      subject = optional(string, "Your account is ready")
      text    = optional(string, "Your user name is {username} and your temporary password is {####}")
    }), {})
    verification = optional(object({
      subject = optional(string, "Your verification code")
      text    = optional(string, "Your verification code is {####}")
    }), {})
    sign_in = optional(object({
      subject = optional(string, "Your sign-in code")
      text    = optional(string, "Your sign-in code is {####}")
    }), {})
  })
  default  = {}
  nullable = false
  validation {
    condition     = alltrue([for message in values(var.messages) : length(message.subject) >= 1 && length(message.subject) <= 140 && length(message.text) <= 20000 && strcontains(message.text, "{####}")])
    error_message = "messages need a subject of 1 to 140 characters and a text of at most 20000 characters with {####}. Invalid: ${join(", ", [for key, message in var.messages : key if !(length(message.subject) >= 1 && length(message.subject) <= 140 && length(message.text) <= 20000 && strcontains(message.text, "{####}"))])}."
  }

  validation {
    condition     = strcontains(var.messages.invitation.text, "{username}")
    error_message = "messages.invitation.text must have {username}."
  }
}

variable "required_attributes" {
  description = "Standard attributes that every user must have, in addition to email, such as given_name. Cannot be changed later without a new user pool."
  type        = set(string)
  default     = []
  nullable    = false
  validation {
    condition     = length(setsubtract(var.required_attributes, ["address", "birthdate", "family_name", "gender", "given_name", "locale", "middle_name", "name", "nickname", "phone_number", "picture", "preferred_username", "profile", "website", "zoneinfo"])) == 0
    error_message = "required_attributes has unknown names: ${join(", ", setsubtract(var.required_attributes, ["address", "birthdate", "family_name", "gender", "given_name", "locale", "middle_name", "name", "nickname", "phone_number", "picture", "preferred_username", "profile", "website", "zoneinfo"]))}. Allowed: address, birthdate, family_name, gender, given_name, locale, middle_name, name, nickname, phone_number, picture, preferred_username, profile, website, zoneinfo."
  }
}

variable "custom_attributes" {
  description = "Your own attributes by name, without custom:. type is String, Number, Boolean or DateTime. min and max are the length of a String or the value of a Number. mutable = false allows a value only when the user is created. You can add more later, but AWS never changes or removes one."
  type = map(object({
    type    = optional(string, "String")
    mutable = optional(bool, true)
    min     = optional(number, null)
    max     = optional(number, null)
  }))
  default  = {}
  nullable = false
  validation {
    condition     = length(var.custom_attributes) <= 50
    error_message = "custom_attributes allows at most 50 entries. Got ${length(var.custom_attributes)}."
  }

  validation {
    condition     = length([for key, item in var.custom_attributes : key if !try(can(regex("^[A-Za-z0-9_-]{1,20}$", key)) && contains(["String", "Number", "Boolean", "DateTime"], item.type), false)]) == 0
    error_message = "custom_attributes names must be 1 to 20 letters, digits, _ and -, and type must be String, Number, Boolean or DateTime. Invalid keys: ${join(", ", [for key, item in var.custom_attributes : key if !try(can(regex("^[A-Za-z0-9_-]{1,20}$", key)) && contains(["String", "Number", "Boolean", "DateTime"], item.type), false)])}."
  }

  validation {
    condition     = length([for key, item in var.custom_attributes : key if !try((contains(["String", "Number"], item.type) || (item.min == null && item.max == null)) && (item.type != "String" || (coalesce(item.min, 0) >= 0 && coalesce(item.max, 2048) <= 2048)) && (item.min == null || item.max == null || item.min <= item.max), false)]) == 0
    error_message = "custom_attributes min and max are only for String (0 to 2048) and Number, and min must not be above max. Invalid keys: ${join(", ", [for key, item in var.custom_attributes : key if !try((contains(["String", "Number"], item.type) || (item.min == null && item.max == null)) && (item.type != "String" || (coalesce(item.min, 0) >= 0 && coalesce(item.max, 2048) <= 2048)) && (item.min == null || item.max == null || item.min <= item.max), false)])}."
  }
}

variable "lambda_triggers" {
  description = "Your Lambda functions that Cognito calls, by the name of the trigger, such as pre_sign_up. The module lets Cognito call each one. event_version is only for pre_token_generation: V2_0 (default) changes ID and access tokens of users, V3_0 also tokens of machine clients."
  type = map(object({
    lambda_arn    = string
    event_version = optional(string, null)
  }))
  default  = {}
  nullable = false
  validation {
    condition     = length(setsubtract(keys(var.lambda_triggers), ["create_auth_challenge", "custom_email_sender", "custom_message", "define_auth_challenge", "post_authentication", "post_confirmation", "pre_authentication", "pre_sign_up", "pre_token_generation", "user_migration", "verify_auth_challenge_response"])) == 0
    error_message = "lambda_triggers has unknown triggers: ${join(", ", setsubtract(keys(var.lambda_triggers), ["create_auth_challenge", "custom_email_sender", "custom_message", "define_auth_challenge", "post_authentication", "post_confirmation", "pre_authentication", "pre_sign_up", "pre_token_generation", "user_migration", "verify_auth_challenge_response"]))}. Allowed: ${join(", ", ["create_auth_challenge", "custom_email_sender", "custom_message", "define_auth_challenge", "post_authentication", "post_confirmation", "pre_authentication", "pre_sign_up", "pre_token_generation", "user_migration", "verify_auth_challenge_response"])}."
  }

  validation {
    condition     = length([for key, item in var.lambda_triggers : key if !try(can(regex("^arn:aws[a-z-]*:lambda:[a-z0-9-]+:[0-9]{12}:function:[A-Za-z0-9_-]{1,64}(:[A-Za-z0-9_-]+)?$", item.lambda_arn)), false)]) == 0
    error_message = "lambda_triggers[*].lambda_arn must be the ARN of a Lambda function, with or without an alias. Invalid keys: ${join(", ", [for key, item in var.lambda_triggers : key if !try(can(regex("^arn:aws[a-z-]*:lambda:[a-z0-9-]+:[0-9]{12}:function:[A-Za-z0-9_-]{1,64}(:[A-Za-z0-9_-]+)?$", item.lambda_arn)), false)])}."
  }

  validation {
    condition     = length([for key, item in var.lambda_triggers : key if !try(item.event_version == null || (key == "pre_token_generation" && contains(["V2_0", "V3_0"], item.event_version)), false)]) == 0
    error_message = "lambda_triggers[*].event_version is only for pre_token_generation and must be V2_0 or V3_0. Invalid keys: ${join(", ", [for key, item in var.lambda_triggers : key if !try(item.event_version == null || (key == "pre_token_generation" && contains(["V2_0", "V3_0"], item.event_version)), false)])}."
  }
}

variable "identity_providers" {
  description = "Other places where users can sign in, by label. type is google, facebook, amazon, apple, oidc or saml. With oidc and saml the label is also the name in Cognito. All but saml need client_id and client_secret, the ARN of a secret of yours: json_key is the key in its JSON, and version_id an optional version. For apple the secret is the private key. attribute_mapping is Cognito attribute to claim, and must have email. email_domains sends users of these domains to this provider."
  type = map(object({
    type              = string
    client_id         = optional(string, null)
    scopes            = optional(list(string), null)
    attribute_mapping = optional(map(string), null)
    email_domains     = optional(list(string), [])
    client_secret = optional(object({
      arn        = string
      json_key   = optional(string, "client_secret")
      version_id = optional(string, null)
    }), null)
    apple = optional(object({
      team_id = string
      key_id  = string
    }), null)
    oidc = optional(object({
      issuer         = string
      request_method = optional(string, "GET")
      authorize_url  = optional(string, null)
      token_url      = optional(string, null)
      attributes_url = optional(string, null)
      jwks_url       = optional(string, null)
    }), null)
    saml = optional(object({
      metadata_url       = optional(string, null)
      metadata_xml       = optional(string, null)
      sign_requests      = optional(bool, true)
      encrypted_answers  = optional(bool, false)
      sign_out           = optional(bool, false)
      start_from_company = optional(bool, false)
    }), null)
  }))
  default  = {}
  nullable = false
  validation {
    condition     = length([for key, item in var.identity_providers : key if !try(can(regex("^[A-Za-z0-9][A-Za-z0-9-]{2,31}$", key)) && lower(key) != "cognito", false)]) == 0
    error_message = "identity_providers keys must be 3 to 32 letters, digits and -, start with a letter or digit, and must not be cognito. Invalid keys: ${join(", ", [for key, item in var.identity_providers : key if !try(can(regex("^[A-Za-z0-9][A-Za-z0-9-]{2,31}$", key)) && lower(key) != "cognito", false)])}."
  }

  validation {
    condition     = length([for key, item in var.identity_providers : key if !try(contains(["google", "facebook", "amazon", "apple", "oidc", "saml"], item.type), false)]) == 0
    error_message = "identity_providers[*].type must be google, facebook, amazon, apple, oidc or saml. Invalid keys: ${join(", ", [for key, item in var.identity_providers : key if !try(contains(["google", "facebook", "amazon", "apple", "oidc", "saml"], item.type), false)])}."
  }

  validation {
    condition     = alltrue([for type in ["google", "facebook", "amazon", "apple"] : length([for item in values(var.identity_providers) : item if item.type == type]) <= 1])
    error_message = "identity_providers allows google, facebook, amazon and apple at most once each, because AWS fixes their names."
  }

  validation {
    condition     = length([for key, item in var.identity_providers : key if !try(item.type == "saml" ? item.client_id == null && item.client_secret == null && item.scopes == null : item.client_id != null && item.client_secret != null, false)]) == 0
    error_message = "identity_providers need client_id and client_secret, except saml, which takes neither of them and no scopes. Invalid keys: ${join(", ", [for key, item in var.identity_providers : key if !try(item.type == "saml" ? item.client_id == null && item.client_secret == null && item.scopes == null : item.client_id != null && item.client_secret != null, false)])}."
  }

  validation {
    condition     = length([for key, item in var.identity_providers : key if !try(item.client_secret == null || (can(regex("^arn:aws[a-z-]*:secretsmanager:[a-z0-9-]+:[0-9]{12}:secret:[A-Za-z0-9/_+=.@-]+$", item.client_secret.arn)) && can(regex("^[A-Za-z0-9_.-]+$", item.client_secret.json_key)) && (item.client_secret.version_id == null || can(regex("^[A-Za-z0-9-]{32,64}$", item.client_secret.version_id)))), false)]) == 0
    error_message = "identity_providers[*].client_secret needs arn, the full ARN of a secret, json_key of letters, digits, _ . and -, and a version_id of 32 to 64 characters or none. Invalid keys: ${join(", ", [for key, item in var.identity_providers : key if !try(item.client_secret == null || (can(regex("^arn:aws[a-z-]*:secretsmanager:[a-z0-9-]+:[0-9]{12}:secret:[A-Za-z0-9/_+=.@-]+$", item.client_secret.arn)) && can(regex("^[A-Za-z0-9_.-]+$", item.client_secret.json_key)) && (item.client_secret.version_id == null || can(regex("^[A-Za-z0-9-]{32,64}$", item.client_secret.version_id)))), false)])}."
  }

  validation {
    condition     = length([for key, item in var.identity_providers : key if !try((item.apple != null) == (item.type == "apple") && (item.oidc != null) == (item.type == "oidc") && (item.saml != null) == (item.type == "saml"), false)]) == 0
    error_message = "identity_providers need the block apple, oidc or saml exactly when it is their type. Invalid keys: ${join(", ", [for key, item in var.identity_providers : key if !try((item.apple != null) == (item.type == "apple") && (item.oidc != null) == (item.type == "oidc") && (item.saml != null) == (item.type == "saml"), false)])}."
  }

  validation {
    condition     = length([for key, item in var.identity_providers : key if !try(item.oidc == null || (alltrue([for url in [item.oidc.issuer, item.oidc.authorize_url, item.oidc.token_url, item.oidc.attributes_url, item.oidc.jwks_url] : url == null || startswith(coalesce(url, "https://"), "https://")]) && contains(["GET", "POST"], item.oidc.request_method) && contains([0, 4], length([for url in [item.oidc.authorize_url, item.oidc.token_url, item.oidc.attributes_url, item.oidc.jwks_url] : url if url != null]))), false)]) == 0
    error_message = "identity_providers[*].oidc needs https:// addresses, request_method GET or POST, and either all four of authorize_url, token_url, attributes_url and jwks_url or none, when AWS finds them through the issuer. Invalid keys: ${join(", ", [for key, item in var.identity_providers : key if !try(item.oidc == null || (alltrue([for url in [item.oidc.issuer, item.oidc.authorize_url, item.oidc.token_url, item.oidc.attributes_url, item.oidc.jwks_url] : url == null || startswith(coalesce(url, "https://"), "https://")]) && contains(["GET", "POST"], item.oidc.request_method) && contains([0, 4], length([for url in [item.oidc.authorize_url, item.oidc.token_url, item.oidc.attributes_url, item.oidc.jwks_url] : url if url != null]))), false)])}."
  }

  validation {
    condition     = length([for key, item in var.identity_providers : key if !try(item.saml == null || ((item.saml.metadata_url != null) != (item.saml.metadata_xml != null) && startswith(coalesce(item.saml.metadata_url, "https://"), "https://")), false)]) == 0
    error_message = "identity_providers[*].saml needs exactly one of metadata_url, with https://, and metadata_xml. Invalid keys: ${join(", ", [for key, item in var.identity_providers : key if !try(item.saml == null || ((item.saml.metadata_url != null) != (item.saml.metadata_xml != null) && startswith(coalesce(item.saml.metadata_url, "https://"), "https://")), false)])}."
  }

  validation {
    condition     = length([for key, item in var.identity_providers : key if !try(item.attribute_mapping == null || contains(keys(item.attribute_mapping), "email"), false)]) == 0
    error_message = "identity_providers[*].attribute_mapping must have email, because every user needs one. Invalid keys: ${join(", ", [for key, item in var.identity_providers : key if !try(item.attribute_mapping == null || contains(keys(item.attribute_mapping), "email"), false)])}."
  }

  validation {
    condition     = length(distinct(flatten(values(var.identity_providers)[*].email_domains))) == length(flatten(values(var.identity_providers)[*].email_domains)) && alltrue([for domain in flatten(values(var.identity_providers)[*].email_domains) : can(regex("^[a-z0-9-]+(\\.[a-z0-9-]+)+$", domain))])
    error_message = "identity_providers[*].email_domains must be domain names such as example.com, each only once. Got: ${join(", ", flatten(values(var.identity_providers)[*].email_domains))}."
  }
}

variable "apis" {
  description = "Your own APIs, by label, with their scopes: scope name to description. The label is the identifier, unless identifier is set, such as https://orders.example.com. Clients ask for <identifier>/<scope>, and the API checks it in the access token."
  type = map(object({
    identifier = optional(string, null)
    scopes     = map(string)
  }))
  default  = {}
  nullable = false
  validation {
    condition     = length([for key, item in var.apis : key if !try(can(regex("^[A-Za-z0-9][A-Za-z0-9_-]{0,63}$", key)) && (item.identifier == null || can(regex("^[!#-\\[\\]-~]{1,256}$", item.identifier))), false)]) == 0
    error_message = "apis keys must be 1 to 64 letters, digits, _ and -, and identifier 1 to 256 characters without spaces, quotes and backslashes. Invalid keys: ${join(", ", [for key, item in var.apis : key if !try(can(regex("^[A-Za-z0-9][A-Za-z0-9_-]{0,63}$", key)) && (item.identifier == null || can(regex("^[!#-\\[\\]-~]{1,256}$", item.identifier))), false)])}."
  }

  validation {
    condition     = length([for key, item in var.apis : key if !try(length(item.scopes) >= 1 && length(item.scopes) <= 100 && alltrue([for scope, description in item.scopes : can(regex("^[!#-.0-\\[\\]-~]{1,256}$", scope)) && length(description) >= 1 && length(description) <= 256]), false)]) == 0
    error_message = "apis[*].scopes need 1 to 100 entries, with names without spaces, / and quotes and a description of 1 to 256 characters. Invalid keys: ${join(", ", [for key, item in var.apis : key if !try(length(item.scopes) >= 1 && length(item.scopes) <= 100 && alltrue([for scope, description in item.scopes : can(regex("^[!#-.0-\\[\\]-~]{1,256}$", scope)) && length(description) >= 1 && length(description) <= 256]), false)])}."
  }

  validation {
    condition     = length(distinct([for key, item in var.apis : coalesce(item.identifier, key)])) == length(var.apis)
    error_message = "apis must have different identifiers. Got: ${join(", ", [for key, item in var.apis : coalesce(item.identifier, key)])}."
  }
}

variable "clients" {
  description = "Apps that use this user pool, by label. type is user for an app where people sign in, or machine for a program without a person, which needs secret and scopes of apis. secret = true makes a client with a secret, for apps on a server only; it stays in Cognito and never in the Terraform state. A change of secret or type makes a new client with a new ID. callback_urls turn on the sign-in page. branding is the look of that page. See the README for each field."
  type = map(object({
    type                         = optional(string, "user")
    secret                       = optional(bool, false)
    callback_urls                = optional(list(string), [])
    logout_urls                  = optional(list(string), [])
    scopes                       = optional(set(string), null)
    cognito_users                = optional(bool, true)
    identity_providers           = optional(set(string), [])
    auth_flows                   = optional(set(string), ["ALLOW_USER_AUTH", "ALLOW_USER_SRP_AUTH"])
    access_token_minutes         = optional(number, 60)
    id_token_minutes             = optional(number, 60)
    refresh_token_days           = optional(number, 30)
    rotate_refresh_token         = optional(bool, true)
    rotation_grace_seconds       = optional(number, 10)
    sign_in_minutes              = optional(number, 3)
    read_attributes              = optional(set(string), null)
    write_attributes             = optional(set(string), null)
    accept_ip_address_of_the_app = optional(bool, false)
    branding = optional(object({
      settings_json = optional(string, null)
      images = optional(map(object({
        category   = string
        color_mode = optional(string, "DYNAMIC")
        extension  = string
        base64     = string
      })), {})
    }), {})
  }))
  default  = {}
  nullable = false
  validation {
    condition     = length([for key, item in var.clients : key if !try(can(regex("^[a-z][a-z0-9-]{0,29}$", key)) && contains(["user", "machine"], item.type), false)]) == 0
    error_message = "clients keys must be 1 to 30 lowercase letters, digits and - and start with a letter, and type must be user or machine. Invalid keys: ${join(", ", [for key, item in var.clients : key if !try(can(regex("^[a-z][a-z0-9-]{0,29}$", key)) && contains(["user", "machine"], item.type), false)])}."
  }

  validation {
    condition     = length([for key, item in var.clients : key if !try(item.type == "user" || (item.secret && length(coalesce(item.scopes, [])) > 0 && length(setsubtract(coalesce(item.scopes, []), local.api_scopes)) == 0 && length(item.callback_urls) + length(item.logout_urls) + length(item.identity_providers) == 0), false)]) == 0
    error_message = "clients of type machine need secret = true and scopes that are all in apis, and take no callback_urls, logout_urls or identity_providers. Invalid keys: ${join(", ", [for key, item in var.clients : key if !try(item.type == "user" || (item.secret && length(coalesce(item.scopes, [])) > 0 && length(setsubtract(coalesce(item.scopes, []), local.api_scopes)) == 0 && length(item.callback_urls) + length(item.logout_urls) + length(item.identity_providers) == 0), false)])}."
  }

  validation {
    condition     = length([for key, item in var.clients : key if !try(item.type == "machine" || length(setsubtract(coalesce(item.scopes, []), concat(local.user_scopes, local.api_scopes))) == 0, false)]) == 0
    error_message = "clients[*].scopes must be openid, email, profile, phone, aws.cognito.signin.user.admin or <identifier>/<scope> of apis. Invalid keys: ${join(", ", [for key, item in var.clients : key if !try(item.type == "machine" || length(setsubtract(coalesce(item.scopes, []), concat(local.user_scopes, local.api_scopes))) == 0, false)])}."
  }

  validation {
    condition     = length([for key, item in var.clients : key if !try(alltrue([for url in concat(item.callback_urls, item.logout_urls) : can(regex("^[a-zA-Z][a-zA-Z0-9+.-]*://[^#\\s]+$", url)) && (!startswith(url, "http://") || can(regex("^http://(localhost|127\\.0\\.0\\.1|\\[::1\\])([:/]|$)", url)))]) && length(item.callback_urls) <= 100 && length(item.logout_urls) <= 100, false)]) == 0
    error_message = "clients[*].callback_urls and logout_urls must be full addresses with https:// or the scheme of a mobile app, without #. http:// works only for localhost. At most 100 each. Invalid keys: ${join(", ", [for key, item in var.clients : key if !try(alltrue([for url in concat(item.callback_urls, item.logout_urls) : can(regex("^[a-zA-Z][a-zA-Z0-9+.-]*://[^#\\s]+$", url)) && (!startswith(url, "http://") || can(regex("^http://(localhost|127\\.0\\.0\\.1|\\[::1\\])([:/]|$)", url)))]) && length(item.callback_urls) <= 100 && length(item.logout_urls) <= 100, false)])}."
  }

  validation {
    condition     = length([for key, item in var.clients : key if !try(length(item.callback_urls) > 0 || (length(item.logout_urls) == 0 && (item.type == "machine" || item.scopes == null) && length(item.identity_providers) == 0), false)]) == 0
    error_message = "clients[*].logout_urls, scopes and identity_providers need callback_urls, because they work only with the sign-in page. Invalid keys: ${join(", ", [for key, item in var.clients : key if !try(length(item.callback_urls) > 0 || (length(item.logout_urls) == 0 && (item.type == "machine" || item.scopes == null) && length(item.identity_providers) == 0), false)])}."
  }

  validation {
    condition     = length([for key, item in var.clients : key if !try(item.cognito_users || length(item.identity_providers) > 0, false)]) == 0
    error_message = "clients with cognito_users = false need at least one of identity_providers. Invalid keys: ${join(", ", [for key, item in var.clients : key if !try(item.cognito_users || length(item.identity_providers) > 0, false)])}."
  }

  validation {
    condition     = length([for key, item in var.clients : key if !try(length(setsubtract(item.identity_providers, keys(var.identity_providers))) == 0, false)]) == 0
    error_message = "clients[*].identity_providers must be keys of identity_providers (${join(", ", keys(var.identity_providers))}). Invalid keys: ${join(", ", [for key, item in var.clients : key if !try(length(setsubtract(item.identity_providers, keys(var.identity_providers))) == 0, false)])}."
  }

  validation {
    condition     = length([for key, item in var.clients : key if !try(length(item.auth_flows) > 0 && length(setsubtract(item.auth_flows, ["ALLOW_USER_AUTH", "ALLOW_USER_SRP_AUTH", "ALLOW_CUSTOM_AUTH"])) == 0, false)]) == 0
    error_message = "clients[*].auth_flows must have at least one of ALLOW_USER_AUTH, ALLOW_USER_SRP_AUTH and ALLOW_CUSTOM_AUTH. Flows that only send the plain password are not offered for security, see the README. The module adds ALLOW_REFRESH_TOKEN_AUTH when rotate_refresh_token is false. Invalid keys: ${join(", ", [for key, item in var.clients : key if !try(length(item.auth_flows) > 0 && length(setsubtract(item.auth_flows, ["ALLOW_USER_AUTH", "ALLOW_USER_SRP_AUTH", "ALLOW_CUSTOM_AUTH"])) == 0, false)])}."
  }

  validation {
    condition     = length([for key, item in var.clients : key if !try(floor(item.access_token_minutes) == item.access_token_minutes && item.access_token_minutes >= 5 && item.access_token_minutes <= 1440 && floor(item.id_token_minutes) == item.id_token_minutes && item.id_token_minutes >= 5 && item.id_token_minutes <= 1440 && floor(item.refresh_token_days) == item.refresh_token_days && item.refresh_token_days >= 1 && item.refresh_token_days <= 3650 && contains(range(3, 16), item.sign_in_minutes) && contains(range(0, 61), item.rotation_grace_seconds), false)]) == 0
    error_message = "clients need whole numbers: access_token_minutes and id_token_minutes 5 to 1440, refresh_token_days 1 to 3650, sign_in_minutes 3 to 15, rotation_grace_seconds 0 to 60. Invalid keys: ${join(", ", [for key, item in var.clients : key if !try(floor(item.access_token_minutes) == item.access_token_minutes && item.access_token_minutes >= 5 && item.access_token_minutes <= 1440 && floor(item.id_token_minutes) == item.id_token_minutes && item.id_token_minutes >= 5 && item.id_token_minutes <= 1440 && floor(item.refresh_token_days) == item.refresh_token_days && item.refresh_token_days >= 1 && item.refresh_token_days <= 3650 && contains(range(3, 16), item.sign_in_minutes) && contains(range(0, 61), item.rotation_grace_seconds), false)])}."
  }

  validation {
    condition     = length([for key, item in var.clients : key if !try(!item.accept_ip_address_of_the_app || (item.secret && var.plan == "plus"), false)]) == 0
    error_message = "clients[*].accept_ip_address_of_the_app needs secret = true and the paid plan plus. Invalid keys: ${join(", ", [for key, item in var.clients : key if !try(!item.accept_ip_address_of_the_app || (item.secret && var.plan == "plus"), false)])}."
  }

  validation {
    condition     = length([for key, item in var.clients : key if !try(length(item.branding.images) <= 40 && (item.branding.settings_json == null || can(keys(jsondecode(item.branding.settings_json)))) && alltrue([for image in values(item.branding.images) : contains(["LIGHT", "DARK", "DYNAMIC"], image.color_mode) && contains(["ICO", "JPEG", "PNG", "SVG", "WEBP"], image.extension) && contains(local.image_categories, image.category)]), false)]) == 0
    error_message = "clients[*].branding needs settings_json as a JSON object, and at most 40 images with color_mode LIGHT, DARK or DYNAMIC, extension ICO, JPEG, PNG, SVG or WEBP, and one of these categories: ${join(", ", local.image_categories)}. Invalid keys: ${join(", ", [for key, item in var.clients : key if !try(length(item.branding.images) <= 40 && (item.branding.settings_json == null || can(keys(jsondecode(item.branding.settings_json)))) && alltrue([for image in values(item.branding.images) : contains(["LIGHT", "DARK", "DYNAMIC"], image.color_mode) && contains(["ICO", "JPEG", "PNG", "SVG", "WEBP"], image.extension) && contains(local.image_categories, image.category)]), false)])}."
  }

  validation {
    condition     = var.domain == null || length([for client in values(var.clients) : client if length(client.callback_urls) > 0]) <= 20
    error_message = "clients with callback_urls are limited to 20 with a domain, because AWS allows 20 looks of the sign-in page for each user pool. Got ${length([for client in values(var.clients) : client if length(client.callback_urls) > 0])}."
  }
}

variable "domain" {
  description = "Address of the sign-in page and the OAuth endpoints. null (default) creates none. prefix gives https://<prefix>.auth.<region>.amazoncognito.com and must be free in the whole Region. custom is your own domain, with an ACM certificate in us-east-1. Both together are possible."
  type = object({
    prefix = optional(string, null)
    custom = optional(object({
      name            = string
      certificate_arn = string
    }), null)
  })
  default = null
  validation {
    condition     = var.domain == null || try(var.domain.prefix != null || var.domain.custom != null, false)
    error_message = "domain needs prefix, custom or both."
  }

  validation {
    condition     = try(var.domain.prefix, null) == null || (can(regex("^[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?$", var.domain.prefix)) && !can(regex("aws|amazon|cognito", var.domain.prefix)))
    error_message = "domain.prefix must be 1 to 63 lowercase letters, digits and -, without aws, amazon or cognito. Got \"${try(coalesce(var.domain.prefix, "null"), "null")}\"."
  }

  validation {
    condition     = try(var.domain.custom, null) == null || (can(regex("^([a-z0-9]([a-z0-9-]*[a-z0-9])?\\.){2,}[a-z]{2,}$", var.domain.custom.name)) && length(try(var.domain.custom.name, "")) <= 63)
    error_message = "domain.custom.name must be a subdomain such as auth.example.com, with at most 63 characters. Got \"${try(var.domain.custom.name, "null")}\"."
  }

  validation {
    condition     = try(var.domain.custom, null) == null || can(regex("^arn:aws[a-z-]*:acm:us-east-1:[0-9]{12}:certificate/.+$", var.domain.custom.certificate_arn))
    error_message = "domain.custom.certificate_arn must be an ACM certificate in us-east-1, because the page is served by CloudFront. Got \"${try(var.domain.custom.certificate_arn, "null")}\"."
  }
}

variable "groups" {
  description = "Groups by name. The name is in the tokens of the users, so that your app can check it. precedence decides which group wins, the lowest number first. role gives the group its own AWS rights through identity_pool: inline_policies is policy name to JSON."
  type = map(object({
    description = optional(string, null)
    precedence  = optional(number, null)
    role = optional(object({
      inline_policies          = optional(map(string), {})
      managed_policy_arns      = optional(list(string), [])
      permissions_boundary_arn = optional(string, null)
    }), null)
  }))
  default  = {}
  nullable = false
  validation {
    condition     = length([for key, item in var.groups : key if !try(can(regex("^[A-Za-z0-9_+=,.@-]{1,128}$", key)) && length(coalesce(item.description, "-")) <= 2048 && (item.precedence == null || (floor(coalesce(item.precedence, 0)) == coalesce(item.precedence, 0) && coalesce(item.precedence, 0) >= 0)), false)]) == 0
    error_message = "groups names must be 1 to 128 letters, digits and _ + = , . @ -, description at most 2048 characters and precedence a whole number from 0. Invalid keys: ${join(", ", [for key, item in var.groups : key if !try(can(regex("^[A-Za-z0-9_+=,.@-]{1,128}$", key)) && length(coalesce(item.description, "-")) <= 2048 && (item.precedence == null || (floor(coalesce(item.precedence, 0)) == coalesce(item.precedence, 0) && coalesce(item.precedence, 0) >= 0)), false)])}."
  }

  validation {
    condition     = var.identity_pool != null || alltrue([for item in values(var.groups) : item.role == null])
    error_message = "groups[*].role needs identity_pool, which gives out the AWS rights."
  }

  validation {
    condition     = length([for key, item in var.groups : key if !try(item.role == null || (alltrue([for name, json in item.role.inline_policies : can(regex("^[A-Za-z0-9_+=,.@-]{1,128}$", name)) && can(keys(jsondecode(json)))]) && alltrue([for arn in concat(item.role.managed_policy_arns, compact([item.role.permissions_boundary_arn])) : can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", arn))])), false)]) == 0
    error_message = "groups[*].role needs inline_policies as policy name to a JSON object, and IAM policy ARNs in managed_policy_arns and permissions_boundary_arn. Invalid keys: ${join(", ", [for key, item in var.groups : key if !try(item.role == null || (alltrue([for name, json in item.role.inline_policies : can(regex("^[A-Za-z0-9_+=,.@-]{1,128}$", name)) && can(keys(jsondecode(json)))]) && alltrue([for arn in concat(item.role.managed_policy_arns, compact([item.role.permissions_boundary_arn])) : can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", arn))])), false)])}."
  }
}

variable "users" {
  description = "A few fixed users, such as the first administrators, by your own label. Cognito sends each one an email with a temporary password, which Terraform never sees. attributes are more attributes, with custom: for your own. invitation = false sends no email: these users sign in with email_otp of sign_in, or an administrator sets their password. It counts only when the user is made. Names and addresses are in the Terraform state. A new email makes a new user."
  type = map(object({
    email      = string
    groups     = optional(set(string), [])
    attributes = optional(map(string), {})
    enabled    = optional(bool, true)
    invitation = optional(bool, true)
  }))
  default  = {}
  nullable = false
  validation {
    condition     = length([for key, item in var.users : key if !try(can(regex("^[a-z0-9._%+-]+@[a-z0-9.-]+\\.[a-z]{2,}$", item.email)), false)]) == 0
    error_message = "users[*].email must be an email address in lowercase. Invalid keys: ${join(", ", [for key, item in var.users : key if !try(can(regex("^[a-z0-9._%+-]+@[a-z0-9.-]+\\.[a-z]{2,}$", item.email)), false)])}."
  }

  validation {
    condition     = length(distinct(values(var.users)[*].email)) == length(var.users)
    error_message = "users must have different email addresses."
  }

  validation {
    condition     = length([for key, item in var.users : key if !try(length(setsubtract(item.groups, keys(var.groups))) == 0, false)]) == 0
    error_message = "users[*].groups must be keys of groups (${join(", ", keys(var.groups))}). Invalid keys: ${join(", ", [for key, item in var.users : key if !try(length(setsubtract(item.groups, keys(var.groups))) == 0, false)])}."
  }

  validation {
    condition     = length([for key, item in var.users : key if !try(length(setintersection(keys(item.attributes), ["email", "email_verified", "sub"])) == 0 && length(setsubtract(var.required_attributes, keys(item.attributes))) == 0, false)]) == 0
    error_message = "users[*].attributes must have all of required_attributes, and not email, email_verified or sub. Invalid keys: ${join(", ", [for key, item in var.users : key if !try(length(setintersection(keys(item.attributes), ["email", "email_verified", "sub"])) == 0 && length(setsubtract(var.required_attributes, keys(item.attributes))) == 0, false)])}."
  }
}

variable "threat_protection" {
  description = "Checks each sign-in for stolen passwords and strange places. null (default) is off. Needs the paid plan plus. mode is enforced, or audit, which only counts. The answers to a low, medium and high risk are allow, mfa_if_set_up, mfa_required or block. notify_users sends an email about a risky sign-in and needs email. emails has your own subject, text and html for it: allowed, second_factor and blocked say what happened to the sign-in, and AWS writes the ones that you leave out. blocked_ip_ranges can never sign in, and trusted_ip_ranges are not checked."
  type = object({
    mode                   = optional(string, "enforced")
    custom_auth_mode       = optional(string, "audit")
    block_stolen_passwords = optional(bool, true)
    low_risk               = optional(string, "allow")
    medium_risk            = optional(string, "mfa_if_set_up")
    high_risk              = optional(string, "block")
    notify_users           = optional(bool, false)
    blocked_ip_ranges      = optional(set(string), [])
    trusted_ip_ranges      = optional(set(string), [])
    emails = optional(object({
      allowed       = optional(object({ subject = string, text = string, html = string }), null)
      second_factor = optional(object({ subject = string, text = string, html = string }), null)
      blocked       = optional(object({ subject = string, text = string, html = string }), null)
    }), {})
  })
  default = null
  validation {
    condition     = var.threat_protection == null || var.plan == "plus"
    error_message = "threat_protection needs the paid plan plus. Got plan \"${var.plan}\"."
  }

  validation {
    condition     = var.threat_protection == null || try(contains(["enforced", "audit"], var.threat_protection.mode) && contains(["enforced", "audit"], var.threat_protection.custom_auth_mode), false)
    error_message = "threat_protection.mode and custom_auth_mode must be enforced or audit."
  }

  validation {
    condition     = var.threat_protection == null || try(alltrue([for action in [var.threat_protection.low_risk, var.threat_protection.medium_risk, var.threat_protection.high_risk] : contains(["allow", "mfa_if_set_up", "mfa_required", "block"], action)]), false)
    error_message = "threat_protection low_risk, medium_risk and high_risk must be allow, mfa_if_set_up, mfa_required or block."
  }

  validation {
    condition     = try(!var.threat_protection.notify_users, true) || var.email != null
    error_message = "threat_protection.notify_users needs email, because AWS sends these messages only through your own SES identity."
  }

  validation {
    condition     = var.threat_protection == null || try(alltrue([for range in setunion(var.threat_protection.blocked_ip_ranges, var.threat_protection.trusted_ip_ranges) : can(cidrhost(range, 0))]) && length(var.threat_protection.blocked_ip_ranges) <= 200 && length(var.threat_protection.trusted_ip_ranges) <= 200, false)
    error_message = "threat_protection.blocked_ip_ranges and trusted_ip_ranges must be ranges such as 192.0.2.0/24, at most 200 each."
  }

  validation {
    condition     = var.threat_protection == null ? true : length([for mail in [var.threat_protection.emails.allowed, var.threat_protection.emails.second_factor, var.threat_protection.emails.blocked] : mail if mail != null]) == 0 || var.threat_protection.notify_users
    error_message = "threat_protection.emails needs notify_users = true. Without it nobody gets them."
  }

  validation {
    condition     = var.threat_protection == null ? true : try(alltrue([for mail in [for mail in [var.threat_protection.emails.allowed, var.threat_protection.emails.second_factor, var.threat_protection.emails.blocked] : mail if mail != null] : length(mail.subject) >= 1 && length(mail.subject) <= 140 && length(mail.text) >= 6 && length(mail.text) <= 20000 && length(mail.html) >= 6 && length(mail.html) <= 20000]), false)
    error_message = "threat_protection.emails need a subject of 1 to 140 characters, and text and html of 6 to 20000."
  }

  validation {
    condition     = var.threat_protection == null ? true : var.domain != null || !anytrue([for mail in [for mail in [var.threat_protection.emails.allowed, var.threat_protection.emails.second_factor, var.threat_protection.emails.blocked] : mail if mail != null] : try(strcontains("${mail.text}${mail.html}", "{one-click-link-"), false)])
    error_message = "threat_protection.emails with {one-click-link-valid} or {one-click-link-invalid} needs domain, where these links lead."
  }
}

variable "identity_pool" {
  description = "Gives signed-in users temporary AWS credentials, for apps that call AWS services directly. null (default) creates none. clients are the labels of clients that may use it. signed_in_role is the role of all users, without rights by default. guest_role also lets people in who did not sign in: this is public. principal_tags is tag name to claim, for policies with aws:PrincipalTag."
  type = object({
    clients = set(string)
    signed_in_role = optional(object({
      inline_policies          = optional(map(string), {})
      managed_policy_arns      = optional(list(string), [])
      permissions_boundary_arn = optional(string, null)
    }), {})
    guest_role = optional(object({
      inline_policies          = optional(map(string), {})
      managed_policy_arns      = optional(list(string), [])
      permissions_boundary_arn = optional(string, null)
    }), null)
    principal_tags = optional(map(string), {})
  })
  default = null
  validation {
    condition     = var.identity_pool == null || try(length(var.identity_pool.clients) > 0 && alltrue([for client in var.identity_pool.clients : var.clients[client].type == "user"]), false)
    error_message = "identity_pool.clients must have at least one key of clients, and only clients of type user."
  }

  validation {
    condition     = var.identity_pool == null || try(alltrue([for name, json in var.identity_pool.signed_in_role.inline_policies : can(regex("^[A-Za-z0-9_+=,.@-]{1,128}$", name)) && can(keys(jsondecode(json)))]) && alltrue([for arn in concat(var.identity_pool.signed_in_role.managed_policy_arns, compact([var.identity_pool.signed_in_role.permissions_boundary_arn])) : can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", arn))]), false)
    error_message = "identity_pool.signed_in_role needs inline_policies as policy name to a JSON object, and IAM policy ARNs in managed_policy_arns and permissions_boundary_arn."
  }

  validation {
    condition     = try(var.identity_pool.guest_role, null) == null || try(alltrue([for name, json in var.identity_pool.guest_role.inline_policies : can(regex("^[A-Za-z0-9_+=,.@-]{1,128}$", name)) && can(keys(jsondecode(json)))]) && alltrue([for arn in concat(var.identity_pool.guest_role.managed_policy_arns, compact([var.identity_pool.guest_role.permissions_boundary_arn])) : can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", arn))]), false)
    error_message = "identity_pool.guest_role needs inline_policies as policy name to a JSON object, and IAM policy ARNs in managed_policy_arns and permissions_boundary_arn."
  }

  validation {
    condition     = length(try(var.identity_pool.principal_tags, {})) <= 50 && alltrue([for tag, claim in try(var.identity_pool.principal_tags, {}) : length(tag) >= 1 && length(tag) <= 128 && length(claim) >= 1 && length(claim) <= 256])
    error_message = "identity_pool.principal_tags allows at most 50 entries, with tag names of 1 to 128 and claims of 1 to 256 characters."
  }
}

variable "aws_service_clients" {
  description = "App clients that an AWS service made in this user pool, such as Amazon OpenSearch Service, by your own label. The module takes over the one client whose name starts with name_prefix. It must exist, so add the entry in a second apply. refresh_token_days is 1 to 3650, and the value of the service when left out. Removing the entry leaves the client as it is."
  type = map(object({
    name_prefix          = string
    cognito_users        = optional(bool, true)
    identity_providers   = optional(set(string), [])
    access_token_minutes = optional(number, 60)
    id_token_minutes     = optional(number, 60)
    refresh_token_days   = optional(number, null)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length([for key, item in var.aws_service_clients : key if !try(item.refresh_token_days == null ? true : floor(item.refresh_token_days) == item.refresh_token_days && item.refresh_token_days >= 1 && item.refresh_token_days <= 3650, false)]) == 0
    error_message = "aws_service_clients[*].refresh_token_days must be a whole number from 1 to 3650. Invalid keys: ${join(", ", [for key, item in var.aws_service_clients : key if !try(item.refresh_token_days == null ? true : floor(item.refresh_token_days) == item.refresh_token_days && item.refresh_token_days >= 1 && item.refresh_token_days <= 3650, false)])}."
  }

  validation {
    condition     = length([for key, item in var.aws_service_clients : key if !try(length(item.name_prefix) > 0 && floor(item.access_token_minutes) == item.access_token_minutes && item.access_token_minutes >= 5 && item.access_token_minutes <= 1440 && floor(item.id_token_minutes) == item.id_token_minutes && item.id_token_minutes >= 5 && item.id_token_minutes <= 1440, false)]) == 0
    error_message = "aws_service_clients need name_prefix, and access_token_minutes and id_token_minutes from 5 to 1440. Invalid keys: ${join(", ", [for key, item in var.aws_service_clients : key if !try(length(item.name_prefix) > 0 && floor(item.access_token_minutes) == item.access_token_minutes && item.access_token_minutes >= 5 && item.access_token_minutes <= 1440 && floor(item.id_token_minutes) == item.id_token_minutes && item.id_token_minutes >= 5 && item.id_token_minutes <= 1440, false)])}."
  }

  validation {
    condition     = length([for key, item in var.aws_service_clients : key if !try((item.cognito_users || length(item.identity_providers) > 0) && length(setsubtract(item.identity_providers, keys(var.identity_providers))) == 0, false)]) == 0
    error_message = "aws_service_clients need cognito_users or identity_providers, which must be keys of identity_providers. Invalid keys: ${join(", ", [for key, item in var.aws_service_clients : key if !try((item.cognito_users || length(item.identity_providers) > 0) && length(setsubtract(item.identity_providers, keys(var.identity_providers))) == 0, false)])}."
  }
}

variable "user_pool_logs" {
  description = "Logs to CloudWatch Logs, off by default: set create = true. types: message_errors for emails that could not be sent, and sign_ins for each sign-in with its risk, which needs threat_protection. retention_in_days is 3. sign_ins_destination, as { arn }, sends sign_ins to a bucket or a Firehose stream of yours in place of CloudWatch. AWS sends message_errors only to CloudWatch."
  type = object({
    create               = optional(bool, false)
    types                = optional(set(string), ["message_errors"])
    retention_in_days    = optional(number, 3)
    sign_ins_destination = optional(object({ arn = string }), null)
  })
  default  = {}
  nullable = false
  validation {
    condition     = length(var.user_pool_logs.types) > 0 && length(setsubtract(var.user_pool_logs.types, ["message_errors", "sign_ins"])) == 0
    error_message = "user_pool_logs.types must have message_errors, sign_ins or both. Got: ${join(", ", var.user_pool_logs.types)}. To turn all logs off, set create = false."
  }

  validation {
    condition     = !var.user_pool_logs.create || !contains(var.user_pool_logs.types, "sign_ins") || var.threat_protection != null
    error_message = "user_pool_logs type sign_ins needs threat_protection, which needs the paid plan plus."
  }

  validation {
    condition     = var.user_pool_logs.sign_ins_destination == null || (var.user_pool_logs.create && contains(var.user_pool_logs.types, "sign_ins"))
    error_message = "user_pool_logs.sign_ins_destination needs create = true and sign_ins in types."
  }

  validation {
    condition     = var.user_pool_logs.sign_ins_destination == null ? true : can(regex("^arn:aws[a-z-]*:(s3:::[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]|firehose:[a-z0-9-]+:[0-9]{12}:deliverystream/[A-Za-z0-9_.-]+)$", var.user_pool_logs.sign_ins_destination.arn))
    error_message = "user_pool_logs.sign_ins_destination.arn must be the ARN of an S3 bucket, without a folder, or of a Firehose stream. Got \"${try(coalesce(var.user_pool_logs.sign_ins_destination.arn, "null"), "null")}\"."
  }

  validation {
    condition     = contains([0, 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, 3653], var.user_pool_logs.retention_in_days)
    error_message = "user_pool_logs.retention_in_days must be 0 (never expire), 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288 or 3653. Got ${var.user_pool_logs.retention_in_days}."
  }
}

variable "alarms" {
  description = "CloudWatch alarms, off by default. Keys are sign_in_throttles, sign_up_throttles, token_refresh_throttles and, with identity_providers, federation_throttles. With threat_protection also stolen_passwords and account_takeover. sign_ups and sign_in_success_percent exist only with an entry in thresholds. disabled skips single keys."
  type = object({
    create        = optional(bool, false)
    sns_topic_arn = optional(string, null)
    disabled      = optional(set(string), [])
    thresholds    = optional(map(number), {})
  })
  default  = {}
  nullable = false
  validation {
    condition     = length(setsubtract(setunion(keys(var.alarms.thresholds), var.alarms.disabled), keys(local.possible_alarms))) == 0
    error_message = "alarms.thresholds and alarms.disabled have unknown keys: ${join(", ", setsubtract(setunion(keys(var.alarms.thresholds), var.alarms.disabled), keys(local.possible_alarms)))}. Allowed: ${join(", ", keys(local.possible_alarms))}."
  }

  validation {
    condition     = alltrue([for threshold in values(var.alarms.thresholds) : try(threshold >= 0, false)])
    error_message = "alarms.thresholds must be 0 or more. Invalid keys: ${join(", ", [for key, threshold in var.alarms.thresholds : key if !try(threshold >= 0, false)])}."
  }

  validation {
    condition     = var.alarms.sns_topic_arn == null || can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}$", var.alarms.sns_topic_arn))
    error_message = "alarms.sns_topic_arn must be the ARN of a standard SNS topic. Got \"${coalesce(var.alarms.sns_topic_arn, "null")}\"."
  }
}

variable "alerts" {
  description = "Messages about changes to this user pool, by label, to an SNS topic. None by default. events: deleted, settings_changed, providers_changed and clients_changed. They come from CloudTrail, so the account needs a trail. enabled = false pauses it. The topic must allow events.amazonaws.com."
  type = map(object({
    sns_topic_arn = string
    events        = optional(set(string), ["deleted", "settings_changed", "providers_changed", "clients_changed"])
    enabled       = optional(bool, true)
  }))
  default  = {}
  nullable = false
  validation {
    condition     = length([for key, item in var.alerts : key if !try(can(regex("^[a-z][a-z0-9_-]*$", key)) && length("${var.application}-${var.environment}-${var.name}-cognito-${key}") <= 64, false)]) == 0
    error_message = "alerts keys must start with a lowercase letter and have only lowercase letters, digits, _ and -, and <application>-<environment>-<name>-cognito-<key> must be at most 64 characters. Invalid keys: ${join(", ", [for key, item in var.alerts : key if !try(can(regex("^[a-z][a-z0-9_-]*$", key)) && length("${var.application}-${var.environment}-${var.name}-cognito-${key}") <= 64, false)])}."
  }

  validation {
    condition     = length([for key, item in var.alerts : key if !try(can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}$", item.sns_topic_arn)), false)]) == 0
    error_message = "alerts[*].sns_topic_arn must be the ARN of a standard SNS topic. EventBridge cannot send to a FIFO topic. Invalid keys: ${join(", ", [for key, item in var.alerts : key if !try(can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}$", item.sns_topic_arn)), false)])}."
  }

  validation {
    condition     = length([for key, item in var.alerts : key if !try(length(item.events) > 0 && length(setsubtract(item.events, ["deleted", "settings_changed", "providers_changed", "clients_changed"])) == 0, false)]) == 0
    error_message = "alerts[*].events must have at least one of deleted, settings_changed, providers_changed and clients_changed. Invalid keys: ${join(", ", [for key, item in var.alerts : key if !try(length(item.events) > 0 && length(setsubtract(item.events, ["deleted", "settings_changed", "providers_changed", "clients_changed"])) == 0, false)])}."
  }
}
