locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  custom_email_sender = contains(keys(var.lambda_triggers), "custom_email_sender")
  uses_customer_key   = local.custom_email_sender || (length(local.log_group_types) > 0 && var.encryption == "customer_key")

  mfa_modes = { required = "ON", optional = "OPTIONAL", off = "OFF" }
  email_mfa = var.sign_in.mfa != "off" && contains(var.sign_in.mfa_methods, "email")

  first_factors = {
    password  = "PASSWORD"
    email_otp = "EMAIL_OTP"
    passkey   = "WEB_AUTHN"
  }

  risk_actions = {
    allow         = "NO_ACTION"
    mfa_if_set_up = "MFA_IF_CONFIGURED"
    mfa_required  = "MFA_REQUIRED"
    block         = "BLOCK"
  }

  provider_types = {
    google   = { type = "Google", scopes = ["email", "profile", "openid"], separator = " " }
    facebook = { type = "Facebook", scopes = ["public_profile", "email"], separator = "," }
    amazon   = { type = "LoginWithAmazon", scopes = ["profile"], separator = " " }
    apple    = { type = "SignInWithApple", scopes = ["email", "name"], separator = " " }
    oidc     = { type = "OIDC", scopes = ["openid", "email", "profile"], separator = " " }
    saml     = { type = "SAML", scopes = [], separator = " " }
  }

  provider_names = {
    for label, provider in var.identity_providers :
    label => contains(["oidc", "saml"], provider.type) ? label : local.provider_types[provider.type].type
  }

  attribute_mappings = {
    for label, provider in var.identity_providers : label => coalesce(
      provider.attribute_mapping,
      { email = provider.type == "saml" ? "http://schemas.xmlsoap.org/ws/2005/05/identity/claims/emailaddress" : "email" },
    )
  }

  saml_details = {
    for label, provider in var.identity_providers : label => {
      for field, value in {
        MetadataURL             = provider.saml.metadata_url
        MetadataFile            = provider.saml.metadata_xml
        RequestSigningAlgorithm = provider.saml.sign_requests ? "rsa-sha256" : null
        EncryptedResponses      = tostring(provider.saml.encrypted_answers)
        IDPSignout              = tostring(provider.saml.sign_out)
        IDPInit                 = tostring(provider.saml.start_from_company)
      } : field => value if value != null
    } if provider.type == "saml"
  }

  secret_references = {
    for label, provider in var.identity_providers : label =>
    "{{resolve:secretsmanager:${provider.client_secret.arn}:SecretString:${provider.client_secret.json_key}${provider.client_secret.version_id == null ? "" : "::${provider.client_secret.version_id}"}}}"
    if provider.type != "saml"
  }

  secret_provider_details = {
    for label, provider in var.identity_providers : label => {
      for field, value in {
        client_id                 = provider.client_id
        client_secret             = provider.type == "apple" ? null : local.secret_references[label]
        authorize_scopes          = join(local.provider_types[provider.type].separator, coalesce(provider.scopes, local.provider_types[provider.type].scopes))
        private_key               = provider.type == "apple" ? local.secret_references[label] : null
        team_id                   = try(provider.apple.team_id, null)
        key_id                    = try(provider.apple.key_id, null)
        oidc_issuer               = try(provider.oidc.issuer, null)
        attributes_request_method = try(provider.oidc.request_method, null)
        authorize_url             = try(provider.oidc.authorize_url, null)
        token_url                 = try(provider.oidc.token_url, null)
        attributes_url            = try(provider.oidc.attributes_url, null)
        jwks_uri                  = try(provider.oidc.jwks_url, null)
      } : field => value if value != null
    } if provider.type != "saml"
  }

  user_scopes = ["openid", "email", "profile", "phone", "aws.cognito.signin.user.admin"]
  api_scopes  = flatten([for label, api in var.apis : [for scope in keys(api.scopes) : "${coalesce(api.identifier, label)}/${scope}"]])

  clients = {
    for label, client in var.clients : label => {
      name                         = "${local.rendered_name}-${label}"
      secret                       = client.secret
      oauth                        = client.type == "machine" || length(client.callback_urls) > 0
      oauth_flows                  = client.type == "machine" ? ["client_credentials"] : length(client.callback_urls) > 0 ? ["code"] : null
      scopes                       = client.type == "machine" || length(client.callback_urls) > 0 ? sort(coalesce(client.scopes, ["openid", "email", "profile"])) : null
      callback_urls                = length(client.callback_urls) > 0 ? client.callback_urls : null
      logout_urls                  = length(client.logout_urls) > 0 ? client.logout_urls : null
      providers                    = concat(client.cognito_users ? ["COGNITO"] : [], [for provider in client.identity_providers : local.provider_names[provider]])
      rotation                     = client.type == "user" && client.rotate_refresh_token
      rotation_grace_seconds       = client.rotation_grace_seconds
      auth_flows                   = sort(concat(client.type == "machine" ? ["ALLOW_USER_AUTH"] : tolist(client.auth_flows), client.type == "machine" || client.rotate_refresh_token ? [] : ["ALLOW_REFRESH_TOKEN_AUTH"]))
      access_token_minutes         = client.access_token_minutes
      id_token_minutes             = client.id_token_minutes
      refresh_token_days           = client.refresh_token_days
      sign_in_minutes              = client.sign_in_minutes
      read_attributes              = client.read_attributes == null ? null : sort(client.read_attributes)
      write_attributes             = client.write_attributes == null ? null : sort(client.write_attributes)
      accept_ip_address_of_the_app = client.accept_ip_address_of_the_app
    }
  }

  client_ids = merge(
    { for label, client in aws_cognito_user_pool_client.this : label => client.id },
    { for label, client in terraform_data.secret_client_id : label => client.output },
  )

  branded_clients = { for label, client in var.clients : label => client.branding if client.type == "user" && length(client.callback_urls) > 0 }

  image_categories = [
    "AUTH_APP_GRAPHIC", "EMAIL_GRAPHIC", "FAVICON_ICO", "FAVICON_SVG", "FORM_BACKGROUND", "FORM_LOGO", "IDP_BUTTON_ICON", "PAGE_BACKGROUND",
    "PAGE_FOOTER_BACKGROUND", "PAGE_FOOTER_LOGO", "PAGE_HEADER_BACKGROUND", "PAGE_HEADER_LOGO", "PASSKEY_GRAPHIC", "PASSWORD_GRAPHIC", "SMS_GRAPHIC",
  ]

  domains = merge(
    { for prefix in [var.domain == null ? null : var.domain.prefix] : "prefix" => { domain = prefix, certificate_arn = null } if prefix != null },
    { for custom in [var.domain == null ? null : var.domain.custom] : "custom" => { domain = custom.name, certificate_arn = custom.certificate_arn } if custom != null },
  )

  memberships = merge([
    for label, user in var.users : { for group in user.groups : "${label}/${group}" => { user = label, group = group } }
  ]...)

  roles = merge(
    var.identity_pool == null ? {} : {
      signed-in = merge(var.identity_pool.signed_in_role, { who = "all signed-in users", amr = "authenticated", tagged = length(var.identity_pool.principal_tags) > 0 })
    },
    (var.identity_pool == null ? null : var.identity_pool.guest_role) == null ? {} : {
      guest = merge(var.identity_pool.guest_role, { who = "guests without a sign-in", amr = "unauthenticated", tagged = false })
    },
    {
      for name, group in var.groups : "group-${name}" => merge(group.role, { who = "the group ${name}", amr = "authenticated", tagged = length(try(var.identity_pool.principal_tags, {})) > 0 })
      if group.role != null
    },
  )

  full_role_names = { for key in keys(local.roles) : key => "${local.rendered_name}-cognito-${key}-${data.aws_region.current.region}" }

  role_names = {
    for key, name in local.full_role_names : key => length(name) <= 64 ? name : "${substr(name, 0, 58)}-${substr(md5(name), 0, 5)}"
  }

  role_policies = merge([
    for key, role in local.roles : { for name, json in role.inline_policies : "${key}/${name}" => { role = key, name = name, json = json } }
  ]...)

  role_attachments = merge([
    for key, role in local.roles : { for index, arn in role.managed_policy_arns : "${key}/${index}" => { role = key, arn = arn } }
  ]...)

  log_types       = var.user_pool_logs.create ? sort(var.user_pool_logs.types) : []
  log_group_types = [for type in local.log_types : type if type != "sign_ins" || var.user_pool_logs.sign_ins_destination == null]
  log_receiver    = var.user_pool_logs.sign_ins_destination == null ? "none" : strcontains(var.user_pool_logs.sign_ins_destination.arn, ":firehose:") ? "firehose" : "s3"

  log_sources = {
    message_errors = { source = "userNotification", level = "ERROR" }
    sign_ins       = { source = "userAuthEvents", level = "INFO" }
  }

  alert_events = {
    deleted           = ["DeleteUserPool"]
    settings_changed  = ["CreateUserPoolDomain", "DeleteUserPoolDomain", "SetLogDeliveryConfiguration", "SetRiskConfiguration", "SetUserPoolMfaConfig", "UpdateUserPool", "UpdateUserPoolDomain"]
    providers_changed = ["CreateIdentityProvider", "DeleteIdentityProvider", "UpdateIdentityProvider"]
    clients_changed   = ["AddUserPoolClientSecret", "CreateUserPoolClient", "DeleteUserPoolClient", "DeleteUserPoolClientSecret", "UpdateUserPoolClient"]
  }

  possible_alarms = merge(
    {
      sign_in_throttles       = { metric = "SignInThrottles", dimensions = "UserPool, UserPoolClient", pool = "UserPool", threshold = 1, problem = "AWS refuses sign-ins because there are too many. Look for an attack, or ask for a higher quota." }
      sign_up_throttles       = { metric = "SignUpThrottles", dimensions = "UserPool, UserPoolClient", pool = "UserPool", threshold = 1, problem = "AWS refuses new accounts because there are too many. Look for bots, or ask for a higher quota." }
      token_refresh_throttles = { metric = "TokenRefreshThrottles", dimensions = "UserPool, UserPoolClient", pool = "UserPool", threshold = 1, problem = "AWS refuses to renew tokens, so users are signed out. Look for an app that renews too often." }
      sign_ups                = { metric = "SignUpSuccesses", dimensions = "UserPool, UserPoolClient", pool = "UserPool", threshold = null, problem = "More new accounts than expected in 5 minutes. Look for bots." }
      sign_in_success_percent = { metric = "SignInSuccesses", dimensions = "UserPool, UserPoolClient", pool = "UserPool", threshold = null, problem = "Fewer sign-ins succeed than expected, in percent. Look for an attack with guessed passwords, or a broken app." }
    },
    length(var.identity_providers) == 0 ? {} : {
      federation_throttles = { metric = "FederationThrottles", dimensions = "IdentityProvider, UserPool, UserPoolClient", pool = "UserPool", threshold = 1, problem = "AWS refuses sign-ins through another provider because there are too many." }
    },
    var.threat_protection == null ? {} : {
      stolen_passwords = { metric = "CompromisedCredentialRisk", dimensions = "Operation, RiskLevel, UserPoolId", pool = "UserPoolId", threshold = 1, problem = "Somebody used a password that is known from a leak. Look at the user in the console." }
      account_takeover = { metric = "AccountTakeoverRisk", dimensions = "Operation, RiskLevel, UserPoolId", pool = "UserPoolId", threshold = 10, problem = "Many sign-ins look like somebody takes over accounts. Look at the sign-in logs." }
    },
  )

  alarms = {
    for key, alarm in local.possible_alarms : key => {
      description         = "User pool ${local.rendered_name}: ${alarm.problem} Threshold: ${lookup(var.alarms.thresholds, key, alarm.threshold)}."
      evaluation_periods  = 1
      comparison_operator = key == "sign_in_success_percent" ? "LessThanThreshold" : "GreaterThanOrEqualToThreshold"
      threshold           = lookup(var.alarms.thresholds, key, alarm.threshold)
      treat_missing_data  = "notBreaching"

      metric_queries = merge(
        {
          query = {
            expression  = "SELECT ${key == "sign_in_success_percent" ? "AVG" : "SUM"}(${alarm.metric}) FROM SCHEMA(\"AWS/Cognito\", ${alarm.dimensions}) WHERE ${alarm.pool} = '${aws_cognito_user_pool.this.id}'"
            period      = 300
            return_data = key != "sign_in_success_percent"
          }
        },
        key != "sign_in_success_percent" ? {} : {
          percent = {
            expression  = "query * 100"
            period      = null
            return_data = true
          }
        },
      )
    } if var.alarms.create && !contains(var.alarms.disabled, key) && (alarm.threshold != null || contains(keys(var.alarms.thresholds), key))
  }
}
