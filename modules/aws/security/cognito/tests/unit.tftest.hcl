variables {
  application = "shop"
  environment = "dev"
  name        = "login"
}

mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_region" {
    defaults = { region = "us-east-1" }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws" }
  }

  mock_data "aws_kms_key" {
    defaults = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  mock_resource "aws_cognito_user_pool" {
    defaults = {
      id       = "us-east-1_AbCdEf123"
      arn      = "arn:aws:cognito-idp:us-east-1:111122223333:userpool/us-east-1_AbCdEf123"
      endpoint = "cognito-idp.us-east-1.amazonaws.com/us-east-1_AbCdEf123"
    }
  }

  mock_resource "aws_cognito_user_pool_client" {
    defaults = { id = "publicclient" }
  }

  mock_resource "aws_cloudformation_stack" {
    defaults = {
      id      = "arn:aws:cloudformation:us-east-1:111122223333:stack/x/1"
      outputs = { Id = "secretclient" }
    }
  }

  mock_resource "aws_cognito_identity_pool" {
    defaults = { id = "us-east-1:11111111-1111-4111-8111-111111111111" }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/mock" }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = { arn = "arn:aws:logs:us-east-1:111122223333:log-group:mock" }
  }

  mock_resource "aws_cloudwatch_event_rule" {
    defaults = { arn = "arn:aws:events:us-east-1:111122223333:rule/mock" }
  }
}

run "defaults" {
  command = apply

  assert {
    condition     = aws_cognito_user_pool.this.name == "shop-dev-login" && aws_cognito_user_pool.this.user_pool_tier == "ESSENTIALS" && aws_cognito_user_pool.this.deletion_protection == "ACTIVE" && aws_cognito_user_pool.this.mfa_configuration == "OPTIONAL"
    error_message = "The pool must have the free plan and deletion protection, and a second factor that each user may turn on."
  }

  assert {
    condition     = aws_cognito_user_pool.this.username_attributes == toset(["email"]) && !aws_cognito_user_pool.this.username_configuration[0].case_sensitive && aws_cognito_user_pool.this.admin_create_user_config[0].allow_admin_create_user_only
    error_message = "Users sign in with the email address, and only an administrator creates them."
  }

  assert {
    condition     = aws_cognito_user_pool.this.sign_in_policy[0].allowed_first_auth_factors == toset(["PASSWORD"]) && aws_cognito_user_pool.this.software_token_mfa_configuration[0].enabled && length(aws_cognito_user_pool.this.email_mfa_configuration) == 0 && length(aws_cognito_user_pool.this.web_authn_configuration) == 0 && length(aws_cognito_user_pool.this.device_configuration) == 0
    error_message = "Only a password, and the authenticator app for who wants it."
  }

  assert {
    condition     = aws_cognito_user_pool.this.password_policy[0].minimum_length == 12 && aws_cognito_user_pool.this.password_policy[0].password_history_size == 5 && aws_cognito_user_pool.this.password_policy[0].require_symbols && aws_cognito_user_pool.this.password_policy[0].temporary_password_validity_days == 7
    error_message = "The password policy must have the documented defaults."
  }

  assert {
    condition     = aws_cognito_user_pool.this.email_configuration[0].email_sending_account == "COGNITO_DEFAULT" && aws_cognito_user_pool.this.user_pool_add_ons[0].advanced_security_mode == "OFF" && length(aws_cognito_user_pool.this.lambda_config) == 0 && length(aws_cognito_user_pool.this.schema) == 1
    error_message = "No own sender, threat protection, trigger or extra attribute."
  }

  assert {
    condition     = aws_cognito_user_pool.this.tags == tomap({ Application = "shop", Environment = "dev", Name = "shop-dev-login", ManagedBy = "Terraform" })
    error_message = "The pool must have the governance tags."
  }

  assert {
    condition     = length(aws_cognito_user_pool_client.this) + length(aws_cloudformation_stack.client) + length(aws_cloudformation_stack.identity_provider) + length(aws_cognito_identity_provider.saml) + length(aws_cognito_resource_server.this) + length(aws_cognito_user_pool_domain.this) + length(aws_cognito_managed_login_branding.this) + length(aws_cognito_managed_user_pool_client.this) == 0
    error_message = "No client, provider, API, domain or branding."
  }

  assert {
    condition     = length(aws_cognito_user_group.this) + length(aws_cognito_user.this) + length(aws_cognito_user_in_group.this) + length(aws_cognito_risk_configuration.this) + length(aws_cognito_identity_pool.this) + length(aws_iam_role.this) + length(aws_lambda_permission.trigger) == 0
    error_message = "No group, user, risk setting, identity pool, role or permission."
  }

  assert {
    condition     = length(module.log_group) + length(aws_cognito_log_delivery_configuration.this) + length(module.alarms.alarm_arns) + length(aws_cloudwatch_event_rule.alert) + length(data.aws_kms_key.this) == 0
    error_message = "No log, alarm, alert or key."
  }

  assert {
    condition     = output.id == "us-east-1_AbCdEf123" && output.arn == "arn:aws:cognito-idp:us-east-1:111122223333:userpool/us-east-1_AbCdEf123" && output.issuer_url == "https://cognito-idp.us-east-1.amazonaws.com/us-east-1_AbCdEf123"
    error_message = "The outputs must name the pool."
  }

  assert {
    condition     = length(output.client_ids) == 0 && output.sign_in_domain == null && output.custom_domain_target == null && output.identity_pool_id == null && length(output.role_arns) == 0
    error_message = "The other outputs are empty."
  }
}

run "nulls" {
  command = apply

  variables {
    tags                = null
    encryption          = null
    kms_key_arn         = null
    plan                = null
    deletion_protection = null
    self_sign_up        = null
    sign_in             = null
    password_policy     = null
    email               = null
    messages            = null
    required_attributes = null
    custom_attributes   = null
    lambda_triggers     = null
    identity_providers  = null
    apis                = null
    clients             = null
    domain              = null
    groups              = null
    users               = null
    threat_protection   = null
    identity_pool       = null
    aws_service_clients = null
    user_pool_logs      = null
    alarms              = null
    alerts              = null
  }

  assert {
    condition     = aws_cognito_user_pool.this.user_pool_tier == "ESSENTIALS" && aws_cognito_user_pool.this.deletion_protection == "ACTIVE" && aws_cognito_user_pool.this.mfa_configuration == "OPTIONAL"
    error_message = "null must mean the default."
  }
}

run "null_fields" {
  command = apply

  variables {
    sign_in         = { first_factors = null, mfa = null, mfa_methods = null, remember_devices = null, passkey = null }
    password_policy = { minimum_length = null, history_size = null, temporary_password_days = null }
    messages        = { invitation = null, verification = null, sign_in = null }
    clients         = { web = { type = null, secret = null, callback_urls = null, logout_urls = null, scopes = null, cognito_users = null, identity_providers = null, auth_flows = null, access_token_minutes = null, refresh_token_days = null, rotate_refresh_token = null, branding = null } }
    user_pool_logs  = { create = null, types = null, retention_in_days = null }
    alarms          = { create = null, sns_topic_arn = null, disabled = null, thresholds = null }
  }

  assert {
    condition     = aws_cognito_user_pool.this.mfa_configuration == "OPTIONAL" && aws_cognito_user_pool.this.password_policy[0].minimum_length == 12 && aws_cognito_user_pool_client.this["web"].access_token_validity == 60
    error_message = "null in a field must mean its default."
  }
}

run "sign_in_options" {
  command = apply

  variables {
    email               = { ses_identity_arn = "arn:aws:ses:us-east-1:111122223333:identity/example.com", reply_to = "help@example.com", configuration_set = "set", from = "login@example.com" }
    sign_in             = { first_factors = ["password", "email_otp", "passkey"], mfa = "optional", mfa_methods = ["email"], remember_devices = "always", passkey = { domain = "example.com", user_verification = "preferred" } }
    self_sign_up        = true
    deletion_protection = false
    password_policy     = { minimum_length = 6, require_lowercase = false, require_uppercase = false, require_numbers = false, require_symbols = false, history_size = 24, temporary_password_days = 365 }
    messages            = { sign_in = { subject = "S", text = "T {####}" }, verification = { subject = "V", text = "W {####}" }, invitation = { subject = "I", text = "{username} {####}" } }
  }

  assert {
    condition     = aws_cognito_user_pool.this.sign_in_policy[0].allowed_first_auth_factors == toset(["PASSWORD", "EMAIL_OTP", "WEB_AUTHN"]) && aws_cognito_user_pool.this.mfa_configuration == "OPTIONAL" && aws_cognito_user_pool.this.web_authn_configuration[0].relying_party_id == "example.com" && aws_cognito_user_pool.this.web_authn_configuration[0].user_verification == "preferred"
    error_message = "All factors must reach the pool."
  }

  assert {
    condition     = length(aws_cognito_user_pool.this.software_token_mfa_configuration) == 0 && aws_cognito_user_pool.this.email_mfa_configuration[0].subject == "S" && aws_cognito_user_pool.this.email_mfa_configuration[0].message == "T {####}" && length(aws_cognito_user_pool.this.account_recovery_setting[0].recovery_mechanism) == 2
    error_message = "MFA by email needs a second way to recover the account."
  }

  assert {
    condition     = aws_cognito_user_pool.this.device_configuration[0].challenge_required_on_new_device && !aws_cognito_user_pool.this.device_configuration[0].device_only_remembered_on_user_prompt && !aws_cognito_user_pool.this.admin_create_user_config[0].allow_admin_create_user_only && aws_cognito_user_pool.this.deletion_protection == "INACTIVE"
    error_message = "Devices, sign-up and deletion protection must follow the inputs."
  }

  assert {
    condition     = aws_cognito_user_pool.this.email_configuration[0].email_sending_account == "DEVELOPER" && aws_cognito_user_pool.this.email_configuration[0].source_arn == "arn:aws:ses:us-east-1:111122223333:identity/example.com" && aws_cognito_user_pool.this.email_configuration[0].from_email_address == "login@example.com" && aws_cognito_user_pool.this.email_configuration[0].reply_to_email_address == "help@example.com" && aws_cognito_user_pool.this.email_configuration[0].configuration_set == "set"
    error_message = "The SES sender must reach the pool."
  }

  assert {
    condition     = aws_cognito_user_pool.this.password_policy[0].minimum_length == 6 && !aws_cognito_user_pool.this.password_policy[0].require_lowercase && !aws_cognito_user_pool.this.password_policy[0].require_uppercase && !aws_cognito_user_pool.this.password_policy[0].require_numbers && !aws_cognito_user_pool.this.password_policy[0].require_symbols && aws_cognito_user_pool.this.password_policy[0].password_history_size == 24 && aws_cognito_user_pool.this.password_policy[0].temporary_password_validity_days == 365
    error_message = "The password limits must reach the pool."
  }

  assert {
    condition     = aws_cognito_user_pool.this.verification_message_template[0].email_subject == "V" && aws_cognito_user_pool.this.verification_message_template[0].email_message == "W {####}" && aws_cognito_user_pool.this.admin_create_user_config[0].invite_message_template[0].email_subject == "I" && aws_cognito_user_pool.this.admin_create_user_config[0].invite_message_template[0].email_message == "{username} {####}"
    error_message = "The messages must reach the pool."
  }
}

run "mfa_required" {
  command   = apply
  state_key = "mfa_required"

  variables {
    sign_in = { mfa = "required" }
  }

  assert {
    condition     = aws_cognito_user_pool.this.mfa_configuration == "ON" && aws_cognito_user_pool.this.software_token_mfa_configuration[0].enabled
    error_message = "Everybody must need the authenticator app."
  }
}

run "passkey_with_defaults" {
  command   = plan
  state_key = "passkey_with_defaults"

  variables {
    sign_in = { first_factors = ["password", "passkey"] }
  }

  assert {
    condition     = aws_cognito_user_pool.this.sign_in_policy[0].allowed_first_auth_factors == toset(["PASSWORD", "WEB_AUTHN"])
    error_message = "Passkeys work without another setting."
  }
}

run "mfa_off" {
  command = apply

  variables {
    sign_in = { mfa = "off", remember_devices = "ask" }
  }

  assert {
    condition     = aws_cognito_user_pool.this.mfa_configuration == "OFF" && length(aws_cognito_user_pool.this.software_token_mfa_configuration) == 0 && aws_cognito_user_pool.this.device_configuration[0].device_only_remembered_on_user_prompt
    error_message = "MFA must be off."
  }
}

run "attributes" {
  command = apply

  variables {
    required_attributes = ["birthdate", "given_name"]
    custom_attributes   = { team = { min = 1, max = 64 }, size = { type = "Number", mutable = false, min = 1, max = 9 }, vip = { type = "Boolean" } }
  }

  assert {
    condition     = length(aws_cognito_user_pool.this.schema) == 6 && one([for item in aws_cognito_user_pool.this.schema : item.string_attribute_constraints[0].max_length if item.name == "birthdate"]) == "10" && one([for item in aws_cognito_user_pool.this.schema : item.required if item.name == "given_name"])
    error_message = "Required attributes must be in the schema."
  }

  assert {
    condition     = one([for item in aws_cognito_user_pool.this.schema : item.string_attribute_constraints[0].max_length if item.name == "team"]) == "64" && one([for item in aws_cognito_user_pool.this.schema : "${item.number_attribute_constraints[0].min_value}-${item.number_attribute_constraints[0].max_value}-${item.mutable}" if item.name == "size"]) == "1-9-false"
    error_message = "Custom attributes must keep their limits."
  }
}

run "triggers" {
  command = apply

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    lambda_triggers = {
      custom_email_sender  = { lambda_arn = "arn:aws:lambda:us-east-1:111122223333:function:f" }
      pre_sign_up          = { lambda_arn = "arn:aws:lambda:us-east-1:111122223333:function:f:live" }
      pre_token_generation = { lambda_arn = "arn:aws:lambda:us-east-1:111122223333:function:f" }
    }
  }

  assert {
    condition     = aws_cognito_user_pool.this.lambda_config[0].pre_sign_up == "arn:aws:lambda:us-east-1:111122223333:function:f:live" && aws_cognito_user_pool.this.lambda_config[0].pre_token_generation_config[0].lambda_version == "V2_0" && aws_cognito_user_pool.this.lambda_config[0].custom_email_sender[0].lambda_version == "V1_0" && aws_cognito_user_pool.this.lambda_config[0].kms_key_id == var.kms_key_arn && length(data.aws_kms_key.this) == 1
    error_message = "The triggers and the key must reach the pool."
  }

  assert {
    condition     = aws_lambda_permission.trigger["pre_sign_up"].qualifier == "live" && aws_lambda_permission.trigger["pre_sign_up"].function_name == "arn:aws:lambda:us-east-1:111122223333:function:f" && aws_lambda_permission.trigger["pre_sign_up"].principal == "cognito-idp.amazonaws.com" && aws_lambda_permission.trigger["pre_sign_up"].source_arn == output.arn && aws_lambda_permission.trigger["pre_sign_up"].source_account == "111122223333" && length(aws_lambda_permission.trigger) == 3
    error_message = "Only this pool may call the functions."
  }
}

run "providers" {
  command = apply

  variables {
    identity_providers = {
      google   = { type = "google", client_id = "abc", client_secret = { arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:google-AbCdEf" } }
      facebook = { type = "facebook", client_id = "abc", client_secret = { arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:google-AbCdEf" } }
      apple    = { type = "apple", client_id = "abc", client_secret = { arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:google-AbCdEf" }, apple = { team_id = "T", key_id = "K" } }
      okta     = { type = "oidc", client_id = "abc", email_domains = ["example.org"], oidc = { issuer = "https://example.org" }, client_secret = { arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:okta-AbCdEf", json_key = "s", version_id = "11111111-1111-4111-8111-111111111111" } }
      staff    = { type = "saml", saml = { metadata_url = "https://example.com/m.xml" } }
    }
    clients = { web = { callback_urls = ["https://example.com/cb"], identity_providers = ["google", "staff"] } }
  }

  assert {
    condition     = jsondecode(aws_cloudformation_stack.identity_provider["google"].template_body).Resources.Provider.Properties.ProviderName == "Google" && jsondecode(aws_cloudformation_stack.identity_provider["google"].template_body).Resources.Provider.Properties.ProviderDetails == { authorize_scopes = "email profile openid", client_id = "abc", client_secret = "{{resolve:secretsmanager:arn:aws:secretsmanager:us-east-1:111122223333:secret:google-AbCdEf:SecretString:client_secret}}" }
    error_message = "Terraform must know only the place of the secret."
  }

  assert {
    condition     = jsondecode(aws_cloudformation_stack.identity_provider["facebook"].template_body).Resources.Provider.Properties.ProviderDetails.authorize_scopes == "public_profile,email" && jsondecode(aws_cloudformation_stack.identity_provider["apple"].template_body).Resources.Provider.Properties.ProviderDetails.team_id == "T" && jsondecode(aws_cloudformation_stack.identity_provider["apple"].template_body).Resources.Provider.Properties.ProviderDetails.key_id == "K" && startswith(jsondecode(aws_cloudformation_stack.identity_provider["apple"].template_body).Resources.Provider.Properties.ProviderDetails.private_key, "{{resolve:") && !contains(keys(jsondecode(aws_cloudformation_stack.identity_provider["apple"].template_body).Resources.Provider.Properties.ProviderDetails), "client_secret")
    error_message = "Facebook and Apple need their own fields."
  }

  assert {
    condition     = jsondecode(aws_cloudformation_stack.identity_provider["okta"].template_body).Resources.Provider.Properties.ProviderName == "okta" && jsondecode(aws_cloudformation_stack.identity_provider["okta"].template_body).Resources.Provider.Properties.ProviderDetails.client_secret == "{{resolve:secretsmanager:arn:aws:secretsmanager:us-east-1:111122223333:secret:okta-AbCdEf:SecretString:s::11111111-1111-4111-8111-111111111111}}" && jsondecode(aws_cloudformation_stack.identity_provider["okta"].template_body).Resources.Provider.Properties.ProviderDetails.oidc_issuer == "https://example.org" && jsondecode(aws_cloudformation_stack.identity_provider["okta"].template_body).Resources.Provider.Properties.IdpIdentifiers == ["example.org"]
    error_message = "OIDC must use the version of the secret."
  }

  assert {
    condition     = aws_cognito_identity_provider.saml["staff"].provider_details == tomap({ MetadataURL = "https://example.com/m.xml", RequestSigningAlgorithm = "rsa-sha256", EncryptedResponses = "false", IDPSignout = "false", IDPInit = "false" }) && endswith(aws_cognito_identity_provider.saml["staff"].attribute_mapping["email"], "/emailaddress")
    error_message = "SAML must sign its requests."
  }

  assert {
    condition     = toset(aws_cognito_user_pool_client.this["web"].supported_identity_providers) == toset(["COGNITO", "Google", "staff"])
    error_message = "The client must use the names in Cognito."
  }
}

run "clients" {
  command = apply

  variables {
    apis   = { orders = { scopes = { read = "Read", write = "Write" } }, stock = { identifier = "https://stock.example.com", scopes = { read = "Read" } } }
    domain = { prefix = "shop-dev", custom = { name = "auth.example.com", certificate_arn = "arn:aws:acm:us-east-1:111122223333:certificate/x" } }
    clients = {
      web    = { callback_urls = ["https://example.com/cb", "http://localhost:3000/cb", "myapp://cb"], logout_urls = ["https://example.com"], scopes = ["openid", "orders/read"], write_attributes = ["email"] }
      server = { secret = true, callback_urls = ["https://example.com/cb"], rotate_refresh_token = false, branding = { settings_json = "{}", images = { logo = { category = "FORM_LOGO", extension = "PNG", base64 = "eA==" } } } }
      job    = { type = "machine", secret = true, scopes = ["https://stock.example.com/read"] }
      sdk    = { access_token_minutes = 1440, id_token_minutes = 5, refresh_token_days = 3650, sign_in_minutes = 15, rotation_grace_seconds = 0 }
    }
  }

  assert {
    condition     = aws_cognito_user_pool_client.this["web"].name == "shop-dev-login-web" && !aws_cognito_user_pool_client.this["web"].generate_secret && aws_cognito_user_pool_client.this["web"].allowed_oauth_flows == toset(["code"]) && aws_cognito_user_pool_client.this["web"].allowed_oauth_scopes == toset(["openid", "orders/read"]) && aws_cognito_user_pool_client.this["web"].prevent_user_existence_errors == "ENABLED" && aws_cognito_user_pool_client.this["web"].enable_token_revocation && length(aws_cognito_user_pool_client.this["web"].callback_urls) == 3 && aws_cognito_user_pool_client.this["web"].write_attributes == toset(["email"])
    error_message = "The web client must use the code flow, without a secret."
  }

  assert {
    condition     = aws_cognito_user_pool_client.this["web"].refresh_token_rotation[0].feature == "ENABLED" && aws_cognito_user_pool_client.this["web"].refresh_token_rotation[0].retry_grace_period_seconds == 10 && aws_cognito_user_pool_client.this["web"].explicit_auth_flows == toset(["ALLOW_USER_AUTH", "ALLOW_USER_SRP_AUTH"]) && aws_cognito_user_pool_client.this["web"].refresh_token_validity == 30
    error_message = "Refresh tokens must rotate."
  }

  assert {
    condition     = aws_cognito_user_pool_client.this["sdk"].access_token_validity == 1440 && aws_cognito_user_pool_client.this["sdk"].id_token_validity == 5 && aws_cognito_user_pool_client.this["sdk"].refresh_token_validity == 3650 && !aws_cognito_user_pool_client.this["sdk"].allowed_oauth_flows_user_pool_client
    error_message = "The limits must be accepted, and a client without callback has no OAuth."
  }

  assert {
    condition     = jsondecode(aws_cloudformation_stack.client["server"].template_body).Resources.Client.Properties.GenerateSecret && jsondecode(aws_cloudformation_stack.client["server"].template_body).Resources.Client.Properties.RefreshTokenRotation == { Feature = "DISABLED" } && contains(jsondecode(aws_cloudformation_stack.client["server"].template_body).Resources.Client.Properties.ExplicitAuthFlows, "ALLOW_REFRESH_TOKEN_AUTH") && jsondecode(aws_cloudformation_stack.client["server"].template_body).Resources.Client.Properties.AllowedOAuthFlows == ["code"] && keys(jsondecode(aws_cloudformation_stack.client["server"].template_body).Outputs) == ["Id"]
    error_message = "The stack must give out only the ID, never the secret."
  }

  assert {
    condition     = jsondecode(aws_cloudformation_stack.client["job"].template_body).Resources.Client.Properties.AllowedOAuthFlows == ["client_credentials"] && jsondecode(aws_cloudformation_stack.client["job"].template_body).Resources.Client.Properties.AllowedOAuthScopes == ["https://stock.example.com/read"] && !contains(keys(jsondecode(aws_cloudformation_stack.client["job"].template_body).Resources.Client.Properties), "CallbackURLs")
    error_message = "The machine client must use client credentials."
  }

  assert {
    condition     = output.client_ids == tomap({ web = "publicclient", sdk = "publicclient", server = "secretclient", job = "secretclient" }) && output.sign_in_domain == "auth.example.com" && output.custom_domain_target != null
    error_message = "The outputs must have every client and the own domain."
  }

  assert {
    condition     = alltrue([for domain in values(aws_cognito_user_pool_domain.this) : domain.managed_login_version == 2]) && aws_cognito_user_pool_domain.this["prefix"].domain == "shop-dev" && aws_cognito_user_pool_domain.this["custom"].certificate_arn == "arn:aws:acm:us-east-1:111122223333:certificate/x"
    error_message = "Both domains must use managed login, never the old page."
  }

  assert {
    condition     = toset(keys(aws_cognito_managed_login_branding.this)) == toset(["web", "server"]) && aws_cognito_managed_login_branding.this["web"].use_cognito_provided_values && aws_cognito_managed_login_branding.this["server"].settings == "{}" && length(aws_cognito_managed_login_branding.this["server"].asset) == 1
    error_message = "Each client with a page needs a look."
  }

  assert {
    condition     = aws_cognito_resource_server.this["orders"].identifier == "orders" && length(aws_cognito_resource_server.this["orders"].scope) == 2 && aws_cognito_resource_server.this["stock"].identifier == "https://stock.example.com"
    error_message = "The APIs must have their scopes."
  }
}

run "prefix_only" {
  command = apply

  variables {
    domain = { prefix = "shop-dev" }
  }

  assert {
    condition     = output.sign_in_domain == "shop-dev" && output.custom_domain_target == null
    error_message = "The prefix is the domain when there is no other."
  }
}

run "service_client" {
  command = apply

  variables {
    aws_service_clients = { search = { name_prefix = "AmazonOpenSearchService-x" } }
  }

  assert {
    condition     = aws_cognito_managed_user_pool_client.this["search"].name_prefix == "AmazonOpenSearchService-x" && aws_cognito_managed_user_pool_client.this["search"].supported_identity_providers == toset(["COGNITO"])
    error_message = "The module must take over the client."
  }
}

run "service_client_refresh_token" {
  command = plan

  variables {
    aws_service_clients = {
      kept = { name_prefix = "AmazonOpenSearchService-x" }
      low  = { name_prefix = "AmazonOpenSearchService-y", refresh_token_days = 1 }
      high = { name_prefix = "AmazonOpenSearchService-z", refresh_token_days = 3650 }
    }
  }

  assert {
    condition     = aws_cognito_managed_user_pool_client.this["low"].refresh_token_validity == 1 && aws_cognito_managed_user_pool_client.this["high"].refresh_token_validity == 3650 && local.log_receiver == "none"
    error_message = "The days must reach the client."
  }
}

run "users_with_and_without_invitation" {
  command = plan

  variables {
    users = { invited = { email = "a@example.com" }, silent = { email = "b@example.com", invitation = false } }
  }

  assert {
    condition     = aws_cognito_user.this["invited"].message_action == null && aws_cognito_user.this["silent"].message_action == "SUPPRESS"
    error_message = "Only a user with invitation = false gets no email."
  }
}

run "identity_pool" {
  command = apply

  variables {
    clients       = { web = {} }
    groups        = { support = { description = "S", precedence = 1, role = { inline_policies = { read = "{}" }, managed_policy_arns = ["arn:aws:iam::111122223333:policy/boundary"], permissions_boundary_arn = "arn:aws:iam::111122223333:policy/boundary" } }, plain = {} }
    users         = { jane = { email = "jane@example.com", groups = ["support", "plain"], attributes = { given_name = "Jane" }, enabled = false } }
    identity_pool = { clients = ["web"], guest_role = {}, principal_tags = { customer = "sub" }, signed_in_role = { inline_policies = { own = "{}" } } }
  }

  assert {
    condition     = aws_cognito_identity_pool.this[0].allow_unauthenticated_identities && !aws_cognito_identity_pool.this[0].allow_classic_flow && one(aws_cognito_identity_pool.this[0].cognito_identity_providers).server_side_token_check && one(aws_cognito_identity_pool.this[0].cognito_identity_providers).client_id == "publicclient"
    error_message = "The pool must check the tokens and never use the classic flow."
  }

  assert {
    condition     = toset(keys(aws_iam_role.this)) == toset(["signed-in", "guest", "group-support"]) && aws_iam_role.this["signed-in"].name == "shop-dev-login-cognito-signed-in-us-east-1" && aws_iam_role.this["group-support"].permissions_boundary == "arn:aws:iam::111122223333:policy/boundary"
    error_message = "The roles must have the standard names and the boundary."
  }

  assert {
    condition     = jsondecode(aws_iam_role.this["signed-in"].assume_role_policy).Statement[0] == { Effect = "Allow", Principal = { Federated = "cognito-identity.amazonaws.com" }, Action = ["sts:AssumeRoleWithWebIdentity", "sts:TagSession"], Condition = { StringEquals = { "cognito-identity.amazonaws.com:aud" = "us-east-1:11111111-1111-4111-8111-111111111111" }, "ForAnyValue:StringEquals" = { "cognito-identity.amazonaws.com:amr" = "authenticated" } } }
    error_message = "Only signed-in users of this pool may take the role."
  }

  assert {
    condition     = jsondecode(aws_iam_role.this["guest"].assume_role_policy).Statement[0].Condition["ForAnyValue:StringEquals"] == { "cognito-identity.amazonaws.com:amr" = "unauthenticated" } && jsondecode(aws_iam_role.this["guest"].assume_role_policy).Statement[0].Action == ["sts:AssumeRoleWithWebIdentity"]
    error_message = "Guests get only their role."
  }

  assert {
    condition     = toset(keys(aws_iam_role_policy.this)) == toset(["signed-in/own", "group-support/read"]) && aws_iam_role_policy_attachment.this["group-support/0"].policy_arn == "arn:aws:iam::111122223333:policy/boundary"
    error_message = "The policies must be on their role."
  }

  assert {
    condition     = toset(keys(aws_cognito_identity_pool_roles_attachment.this[0].roles)) == toset(["authenticated", "unauthenticated"]) && one(aws_cognito_identity_pool_roles_attachment.this[0].role_mapping).identity_provider == "cognito-idp.us-east-1.amazonaws.com/us-east-1_AbCdEf123:publicclient" && one(aws_cognito_identity_pool_roles_attachment.this[0].role_mapping).ambiguous_role_resolution == "AuthenticatedRole"
    error_message = "The group in the token must choose the role."
  }

  assert {
    condition     = aws_cognito_identity_pool_provider_principal_tag.this[0].principal_tags == tomap({ customer = "sub" }) && !aws_cognito_identity_pool_provider_principal_tag.this[0].use_defaults
    error_message = "The tags must reach the pool."
  }

  assert {
    condition     = aws_cognito_user_group.this["plain"].role_arn == null && aws_cognito_user_group.this["support"].role_arn != null && aws_cognito_user_group.this["support"].precedence == 1
    error_message = "Only the group with a role has one."
  }

  assert {
    condition     = aws_cognito_user.this["jane"].username == "jane@example.com" && aws_cognito_user.this["jane"].password == null && aws_cognito_user.this["jane"].temporary_password == null && !aws_cognito_user.this["jane"].enabled && aws_cognito_user.this["jane"].attributes == tomap({ email = "jane@example.com", email_verified = "true", given_name = "Jane" }) && length(aws_cognito_user_in_group.this) == 2
    error_message = "No password may be in the state."
  }

  assert {
    condition     = output.identity_pool_id == "us-east-1:11111111-1111-4111-8111-111111111111" && length(output.role_arns) == 3
    error_message = "The outputs must name the pool and its roles."
  }
}

run "long_role_name" {
  command = apply

  variables {
    application   = "a-rather-long-application"
    name          = "with-a-long-name"
    clients       = { web = {} }
    identity_pool = { clients = ["web"] }
  }

  assert {
    condition     = length(aws_iam_role.this["signed-in"].name) == 64 && !aws_cognito_identity_pool.this[0].allow_unauthenticated_identities && !contains(keys(aws_cognito_identity_pool_roles_attachment.this[0].roles), "unauthenticated")
    error_message = "A long name is shortened to 64, and guests stay out."
  }
}

run "one_list_of_addresses" {
  command = plan

  variables {
    plan              = "plus"
    threat_protection = { blocked_ip_ranges = ["198.51.100.0/24"] }
  }

  assert {
    condition     = aws_cognito_risk_configuration.this[0].risk_exception_configuration[0].blocked_ip_range_list == toset(["198.51.100.0/24"]) && aws_cognito_risk_configuration.this[0].risk_exception_configuration[0].skipped_ip_range_list == null
    error_message = "An empty list must not go to the provider, which refuses it."
  }
}

run "plan_plus" {
  command   = apply
  state_key = "plan"

  variables {
    email             = { ses_identity_arn = "arn:aws:ses:us-east-1:111122223333:identity/example.com", from = "login@example.com" }
    plan              = "plus"
    threat_protection = { custom_auth_mode = "enforced", low_risk = "mfa_required", notify_users = true, blocked_ip_ranges = ["198.51.100.0/24"], trusted_ip_ranges = ["192.0.2.0/24"] }
    user_pool_logs    = { create = true, types = ["message_errors", "sign_ins"], retention_in_days = 14 }
    clients           = { server = { secret = true, accept_ip_address_of_the_app = true } }
    alarms            = { create = true }
    kms_key_arn       = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"

  }

  assert {
    condition     = aws_cognito_user_pool.this.user_pool_tier == "PLUS" && aws_cognito_user_pool.this.user_pool_add_ons[0].advanced_security_mode == "ENFORCED" && aws_cognito_user_pool.this.user_pool_add_ons[0].advanced_security_additional_flows[0].custom_auth_mode == "ENFORCED"
    error_message = "plus must allow threat protection."
  }

  assert {
    condition     = aws_cognito_risk_configuration.this[0].compromised_credentials_risk_configuration[0].actions[0].event_action == "BLOCK" && aws_cognito_risk_configuration.this[0].account_takeover_risk_configuration[0].actions[0].low_action[0].event_action == "MFA_REQUIRED" && aws_cognito_risk_configuration.this[0].account_takeover_risk_configuration[0].actions[0].medium_action[0].event_action == "MFA_IF_CONFIGURED" && aws_cognito_risk_configuration.this[0].account_takeover_risk_configuration[0].actions[0].high_action[0].event_action == "BLOCK" && aws_cognito_risk_configuration.this[0].account_takeover_risk_configuration[0].notify_configuration[0].from == "login@example.com"
    error_message = "Each risk must have its answer."
  }

  assert {
    condition     = aws_cognito_risk_configuration.this[0].risk_exception_configuration[0].blocked_ip_range_list == toset(["198.51.100.0/24"]) && aws_cognito_risk_configuration.this[0].risk_exception_configuration[0].skipped_ip_range_list == toset(["192.0.2.0/24"])
    error_message = "The IP ranges must reach AWS."
  }

  assert {
    condition     = [for item in aws_cognito_log_delivery_configuration.this[0].log_configurations : "${item.event_source}-${item.log_level}"] == ["userNotification-ERROR", "userAuthEvents-INFO"] && module.log_group["sign_ins"].name == "/aws/vendedlogs/cognito/shop-dev-login/sign-ins" && module.log_group["sign_ins"].kms_key_arn == var.kms_key_arn
    error_message = "Each log must have its own encrypted group."
  }

  assert {
    condition     = jsondecode(aws_cloudformation_stack.client["server"].template_body).Resources.Client.Properties.EnablePropagateAdditionalUserContextData
    error_message = "plus must allow the IP address of the app."
  }

  assert {
    condition     = toset(keys(output.alarm_arns)) == toset(["sign_in_throttles", "sign_up_throttles", "token_refresh_throttles", "stolen_passwords", "account_takeover"])
    error_message = "plus must add the alarms of threat protection."
  }
}

run "sign_ins_to_a_bucket" {
  command   = apply
  state_key = "sign_ins"

  variables {
    email          = { ses_identity_arn = "arn:aws:ses:us-east-1:111122223333:identity/example.com", from = "login@example.com" }
    plan           = "plus"
    kms_key_arn    = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    domain         = { prefix = "shop-dev-login" }
    user_pool_logs = { create = true, types = ["message_errors", "sign_ins"], sign_ins_destination = { arn = "arn:aws:s3:::shop-dev-logs" } }
    threat_protection = {
      notify_users = true
      emails = {
        allowed       = { subject = "New sign-in", text = "It was allowed", html = "<p>It was allowed</p>" }
        second_factor = { subject = "Second factor", text = "We asked for a code", html = "<p>We asked for a code</p>" }
        blocked       = { subject = "Stopped", text = "Was it you? {one-click-link-valid}", html = "<p>Was it you?</p>" }
      }
    }
  }

  assert {
    condition     = keys(module.log_group) == ["message_errors"] && aws_cognito_log_delivery_configuration.this[0].log_configurations[1].s3_configuration[0].bucket_arn == "arn:aws:s3:::shop-dev-logs" && length(aws_cognito_log_delivery_configuration.this[0].log_configurations[1].cloud_watch_logs_configuration) == 0 && length(aws_cognito_log_delivery_configuration.this[0].log_configurations[1].firehose_configuration) == 0 && length(aws_cognito_log_delivery_configuration.this[0].log_configurations[0].cloud_watch_logs_configuration) == 1
    error_message = "Sign-ins go to the bucket, and message errors stay in CloudWatch."
  }

  assert {
    condition = [
      for mail in [
        aws_cognito_risk_configuration.this[0].account_takeover_risk_configuration[0].notify_configuration[0].no_action_email[0],
        aws_cognito_risk_configuration.this[0].account_takeover_risk_configuration[0].notify_configuration[0].mfa_email[0],
        aws_cognito_risk_configuration.this[0].account_takeover_risk_configuration[0].notify_configuration[0].block_email[0],
      ] : "${mail.subject}|${mail.text_body}|${mail.html_body}"
    ] == ["New sign-in|It was allowed|<p>It was allowed</p>", "Second factor|We asked for a code|<p>We asked for a code</p>", "Stopped|Was it you? {one-click-link-valid}|<p>Was it you?</p>"]
    error_message = "Each email must reach its own case."
  }
}

run "sign_ins_to_a_stream_without_a_key" {
  command   = apply
  state_key = "sign_ins"

  variables {
    email             = { ses_identity_arn = "arn:aws:ses:us-east-1:111122223333:identity/example.com", from = "login@example.com" }
    plan              = "plus"
    threat_protection = { notify_users = true }
    user_pool_logs    = { create = true, types = ["sign_ins"], sign_ins_destination = { arn = "arn:aws:firehose:us-east-1:111122223333:deliverystream/shop-dev-logs" } }
  }

  assert {
    condition     = length(module.log_group) + length(data.aws_kms_key.this) == 0 && aws_cognito_log_delivery_configuration.this[0].log_configurations[0].firehose_configuration[0].stream_arn == "arn:aws:firehose:us-east-1:111122223333:deliverystream/shop-dev-logs" && length(aws_cognito_log_delivery_configuration.this[0].log_configurations[0].s3_configuration) == 0
    error_message = "A stream needs no log group and no key."
  }

  assert {
    condition     = length(aws_cognito_risk_configuration.this[0].account_takeover_risk_configuration[0].notify_configuration[0].no_action_email) + length(aws_cognito_risk_configuration.this[0].account_takeover_risk_configuration[0].notify_configuration[0].mfa_email) + length(aws_cognito_risk_configuration.this[0].account_takeover_risk_configuration[0].notify_configuration[0].block_email) == 0
    error_message = "Without emails AWS writes the text."
  }
}

run "sign_ins_back_to_cloudwatch" {
  command   = apply
  state_key = "sign_ins"

  variables {
    plan              = "plus"
    encryption        = "aws_key"
    threat_protection = {}
    user_pool_logs    = { create = true, types = ["sign_ins"] }
  }

  assert {
    condition     = keys(module.log_group) == ["sign_ins"] && length(aws_cognito_log_delivery_configuration.this[0].log_configurations[0].cloud_watch_logs_configuration) == 1 && length(aws_cognito_log_delivery_configuration.this[0].log_configurations[0].firehose_configuration) == 0
    error_message = "Without a destination the log goes to CloudWatch again."
  }
}

run "plan_back_to_essentials" {
  command   = apply
  state_key = "plan"

  assert {
    condition     = aws_cognito_user_pool.this.user_pool_tier == "ESSENTIALS" && aws_cognito_user_pool.this.user_pool_add_ons[0].advanced_security_mode == "OFF" && length(aws_cognito_risk_configuration.this) + length(module.log_group) + length(aws_cognito_log_delivery_configuration.this) + length(aws_cloudformation_stack.client) == 0 && output.id == "us-east-1_AbCdEf123"
    error_message = "Going back to the free plan must work in one change."
  }
}

run "alarms" {
  command = apply

  variables {
    identity_providers = { google = { type = "google", client_id = "abc", client_secret = { arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:google-AbCdEf" } } }
    alarms             = { create = true, sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts", disabled = ["sign_up_throttles"], thresholds = { sign_ups = 50, sign_in_success_percent = 80, federation_throttles = 7 } }
  }

  assert {
    condition     = toset(keys(output.alarm_arns)) == toset(["sign_in_throttles", "token_refresh_throttles", "federation_throttles", "sign_ups", "sign_in_success_percent"])
    error_message = "The alarms must follow thresholds and disabled."
  }

  assert {
    condition     = local.alarms["federation_throttles"].threshold == 7 && local.alarms["sign_in_throttles"].metric_queries.query.expression == "SELECT SUM(SignInThrottles) FROM SCHEMA(\"AWS/Cognito\", UserPool, UserPoolClient) WHERE UserPool = 'us-east-1_AbCdEf123'" && local.alarms["sign_in_success_percent"].comparison_operator == "LessThanThreshold"
    error_message = "The alarms must watch only this pool."
  }
}

run "alerts" {
  command = apply

  variables {
    alerts = { all = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts" }, paused = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts", events = ["deleted"], enabled = false } }
  }

  assert {
    condition     = aws_cloudwatch_event_rule.alert["paused"].state == "DISABLED" && aws_cloudwatch_event_rule.alert["all"].state == "ENABLED" && jsondecode(aws_cloudwatch_event_rule.alert["paused"].event_pattern).detail == { eventSource = ["cognito-idp.amazonaws.com"], eventName = ["DeleteUserPool"], requestParameters = { userPoolId = ["us-east-1_AbCdEf123"] } } && aws_cloudwatch_event_target.alert["all"].arn == "arn:aws:sns:us-east-1:111122223333:alerts"
    error_message = "The alerts must watch only this pool."
  }
}

run "logs_aws_key" {
  command = apply

  variables {
    encryption     = "aws_key"
    user_pool_logs = { create = true }
  }

  assert {
    condition     = length(module.log_group) == 1 && module.log_group["message_errors"].kms_key_arn == null && length(data.aws_kms_key.this) == 0
    error_message = "The logs must use the key of AWS."
  }
}

run "wrong_application" {
  command = plan

  variables {
    application = "Shop"
  }

  expect_failures = [var.application]
}

run "wrong_environment" {
  command = plan

  variables {
    environment = "production"
  }

  expect_failures = [var.environment]
}

run "wrong_name" {
  command = plan

  variables {
    name = "login-"
  }

  expect_failures = [var.name]
}

run "wrong_name_length" {
  command = plan

  variables {
    name = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
  }

  expect_failures = [var.name]
}

run "wrong_tags_count" {
  command = plan

  variables {
    tags = { for number in range(47) : "k${number}" => "v" }
  }

  expect_failures = [var.tags]
}

run "wrong_tags_characters" {
  command = plan

  variables {
    tags = { "a*" = "b" }
  }

  expect_failures = [var.tags]
}

run "wrong_tags_reserved" {
  command = plan

  variables {
    tags = { "aws:x" = "y" }
  }

  expect_failures = [var.tags]
}

run "wrong_encryption" {
  command = plan

  variables {
    encryption = "off"
  }

  expect_failures = [var.encryption]
}

run "wrong_key_format" {
  command = plan

  variables {
    kms_key_arn = "alias/x"
  }

  expect_failures = [var.kms_key_arn]
}

run "wrong_key_missing" {
  command = plan

  variables {
    user_pool_logs = { create = true }
  }

  expect_failures = [var.kms_key_arn]
}

run "wrong_key_with_aws_key" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    encryption  = "aws_key"
  }

  expect_failures = [var.kms_key_arn]
}

run "wrong_key_for_sender" {
  command = plan

  variables {
    lambda_triggers = { custom_email_sender = { lambda_arn = "arn:aws:lambda:us-east-1:111122223333:function:f" } }
  }

  expect_failures = [var.kms_key_arn]
}

run "wrong_plan_lite" {
  command = plan

  variables {
    plan = "lite"
  }

  expect_failures = [var.plan]
}

run "wrong_plan_threat_protection" {
  command = plan

  variables {
    threat_protection = {}
  }

  expect_failures = [var.threat_protection]
}

run "wrong_plan_sign_in_logs" {
  command = plan

  variables {
    kms_key_arn    = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    user_pool_logs = { create = true, types = ["sign_ins"] }
  }

  expect_failures = [var.user_pool_logs]
}

run "wrong_plan_ip_address" {
  command = plan

  variables {
    clients = { a = { secret = true, accept_ip_address_of_the_app = true } }
  }

  expect_failures = [var.clients]
}

run "wrong_factors" {
  command = plan

  variables {
    sign_in = { first_factors = ["passkey"], mfa = "off" }
  }

  expect_failures = [var.sign_in]
}

run "wrong_mfa" {
  command = plan

  variables {
    sign_in = { mfa = "on" }
  }

  expect_failures = [var.sign_in]
}

run "wrong_mfa_and_passkey" {
  command = plan

  variables {
    sign_in = { first_factors = ["password", "passkey"], mfa = "required" }
  }

  expect_failures = [var.sign_in]
}

run "wrong_mfa_methods" {
  command = plan

  variables {
    sign_in = { mfa_methods = ["sms"] }
  }

  expect_failures = [var.sign_in]
}

run "wrong_codes_without_email" {
  command = plan

  variables {
    sign_in = { mfa_methods = ["email"] }
  }

  expect_failures = [var.sign_in]
}

run "wrong_devices" {
  command = plan

  variables {
    sign_in = { remember_devices = "yes" }
  }

  expect_failures = [var.sign_in]
}

run "wrong_user_verification" {
  command = plan

  variables {
    sign_in = { passkey = { user_verification = "no" } }
  }

  expect_failures = [var.sign_in]
}

run "wrong_passkey_domain" {
  command = plan

  variables {
    sign_in = { passkey = { domain = "https://example.com" } }
  }

  expect_failures = [var.sign_in]
}

run "wrong_password_length" {
  command = plan

  variables {
    password_policy = { minimum_length = 5 }
  }

  expect_failures = [var.password_policy]
}

run "wrong_password_history" {
  command = plan

  variables {
    password_policy = { history_size = 25 }
  }

  expect_failures = [var.password_policy]
}

run "wrong_password_days" {
  command = plan

  variables {
    password_policy = { temporary_password_days = 0 }
  }

  expect_failures = [var.password_policy]
}

run "wrong_email_arn" {
  command = plan

  variables {
    email = { ses_identity_arn = "x", from = "a@example.com" }
  }

  expect_failures = [var.email]
}

run "wrong_email_from" {
  command = plan

  variables {
    email = { ses_identity_arn = "arn:aws:ses:us-east-1:111122223333:identity/example.com", from = "x" }
  }

  expect_failures = [var.email]
}

run "wrong_message_code" {
  command = plan

  variables {
    messages = { verification = { text = "x" } }
  }

  expect_failures = [var.messages]
}

run "wrong_message_user" {
  command = plan

  variables {
    messages = { invitation = { text = "{####}" } }
  }

  expect_failures = [var.messages]
}

run "wrong_required_attribute" {
  command = plan

  variables {
    required_attributes = ["email"]
  }

  expect_failures = [var.required_attributes]
}

run "wrong_custom_count" {
  command = plan

  variables {
    custom_attributes = { for number in range(51) : "a${number}" => {} }
  }

  expect_failures = [var.custom_attributes]
}

run "wrong_custom_type" {
  command = plan

  variables {
    custom_attributes = { a = { type = "List" } }
  }

  expect_failures = [var.custom_attributes]
}

run "wrong_custom_limits" {
  command = plan

  variables {
    custom_attributes = { a = { type = "Boolean", min = 1 } }
  }

  expect_failures = [var.custom_attributes]
}

run "wrong_trigger_name" {
  command = plan

  variables {
    lambda_triggers = { other = { lambda_arn = "arn:aws:lambda:us-east-1:111122223333:function:f" } }
  }

  expect_failures = [var.lambda_triggers]
}

run "wrong_trigger_arn" {
  command = plan

  variables {
    lambda_triggers = { pre_sign_up = { lambda_arn = "x" } }
  }

  expect_failures = [var.lambda_triggers]
}

run "wrong_trigger_version" {
  command = plan

  variables {
    lambda_triggers = { pre_token_generation = { lambda_arn = "arn:aws:lambda:us-east-1:111122223333:function:f", event_version = "V1_0" } }
  }

  expect_failures = [var.lambda_triggers]
}

run "wrong_provider_key" {
  command = plan

  variables {
    identity_providers = { "a b" = { type = "saml", saml = { metadata_url = "https://e.com" } } }
  }

  expect_failures = [var.identity_providers]
}

run "wrong_provider_type" {
  command = plan

  variables {
    identity_providers = { abc = { type = "github", client_id = "a", client_secret = { arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:google-AbCdEf" } } }
  }

  expect_failures = [var.identity_providers]
}

run "wrong_provider_twice" {
  command = plan

  variables {
    identity_providers = { one = { type = "google", client_id = "a", client_secret = { arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:google-AbCdEf" } }, two = { type = "google", client_id = "a", client_secret = { arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:google-AbCdEf" } } }
  }

  expect_failures = [var.identity_providers]
}

run "wrong_provider_no_secret" {
  command = plan

  variables {
    identity_providers = { google = { type = "google", client_id = "a" } }
  }

  expect_failures = [var.identity_providers]
}

run "wrong_provider_secret_arn" {
  command = plan

  variables {
    identity_providers = { google = { type = "google", client_id = "a", client_secret = { arn = "x" } } }
  }

  expect_failures = [var.identity_providers]
}

run "wrong_provider_no_block" {
  command = plan

  variables {
    identity_providers = { apple = { type = "apple", client_id = "a", client_secret = { arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:google-AbCdEf" } } }
  }

  expect_failures = [var.identity_providers]
}

run "wrong_provider_oidc_urls" {
  command = plan

  variables {
    identity_providers = { okta = { type = "oidc", client_id = "a", client_secret = { arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:google-AbCdEf" }, oidc = { issuer = "https://e.com", token_url = "https://e.com" } } }
  }

  expect_failures = [var.identity_providers]
}

run "wrong_provider_saml_metadata" {
  command = plan

  variables {
    identity_providers = { staff = { type = "saml", saml = {} } }
  }

  expect_failures = [var.identity_providers]
}

run "wrong_provider_mapping" {
  command = plan

  variables {
    identity_providers = { google = { type = "google", client_id = "a", client_secret = { arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:google-AbCdEf" }, attribute_mapping = { name = "name" } } }
  }

  expect_failures = [var.identity_providers]
}

run "wrong_provider_domains" {
  command = plan

  variables {
    identity_providers = { google = { type = "google", client_id = "a", client_secret = { arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:google-AbCdEf" }, email_domains = ["@e.com"] } }
  }

  expect_failures = [var.identity_providers]
}

run "wrong_client_key" {
  command = plan

  variables {
    clients = { Web = {} }
  }

  expect_failures = [var.clients]
}

run "wrong_client_machine_without_secret" {
  command = plan

  variables {
    apis    = { orders = { scopes = { read = "R" } } }
    clients = { a = { type = "machine", scopes = ["orders/read"] } }
  }

  expect_failures = [var.clients]
}

run "wrong_client_scopes" {
  command = plan

  variables {
    clients = { a = { callback_urls = ["https://e.com"], scopes = ["x/y"] } }
  }

  expect_failures = [var.clients]
}

run "wrong_client_http" {
  command = plan

  variables {
    clients = { a = { callback_urls = ["http://e.com"] } }
  }

  expect_failures = [var.clients]
}

run "wrong_client_no_callback" {
  command = plan

  variables {
    clients = { a = { logout_urls = ["https://e.com"] } }
  }

  expect_failures = [var.clients]
}

run "wrong_client_nobody" {
  command = plan

  variables {
    clients = { a = { cognito_users = false } }
  }

  expect_failures = [var.clients]
}

run "wrong_client_provider" {
  command = plan

  variables {
    clients = { a = { callback_urls = ["https://e.com"], identity_providers = ["x"] } }
  }

  expect_failures = [var.clients]
}

run "wrong_client_flow_legacy" {
  command = plan

  variables {
    clients = { a = { auth_flows = ["ADMIN_NO_SRP_AUTH"] } }
  }

  expect_failures = [var.clients]
}

run "wrong_client_flow_password" {
  command = plan

  variables {
    clients = { a = { auth_flows = ["ALLOW_USER_PASSWORD_AUTH"] } }
  }

  expect_failures = [var.clients]
}

run "wrong_client_flow_admin_password" {
  command = plan

  variables {
    clients = { a = { auth_flows = ["ALLOW_ADMIN_USER_PASSWORD_AUTH"] } }
  }

  expect_failures = [var.clients]
}

run "wrong_client_flow_implicit" {
  command = plan

  variables {
    clients = { a = { auth_flows = ["implicit"] } }
  }

  expect_failures = [var.clients]
}

run "wrong_client_minutes" {
  command = plan

  variables {
    clients = { a = { access_token_minutes = 1441 } }
  }

  expect_failures = [var.clients]
}

run "wrong_client_branding" {
  command = plan

  variables {
    clients = { a = { branding = { settings_json = "x" } } }
  }

  expect_failures = [var.clients]
}

run "wrong_client_count" {
  command = plan

  variables {
    domain  = { prefix = "shop" }
    clients = { for number in range(21) : "c${number}" => { callback_urls = ["https://e.com"] } }
  }

  expect_failures = [var.clients]
}

run "wrong_api_key" {
  command = plan

  variables {
    apis = { "a b" = { scopes = { r = "R" } } }
  }

  expect_failures = [var.apis]
}

run "wrong_api_scopes" {
  command = plan

  variables {
    apis = { a = { scopes = {} } }
  }

  expect_failures = [var.apis]
}

run "wrong_api_twice" {
  command = plan

  variables {
    apis = { a = { scopes = { r = "R" } }, b = { identifier = "a", scopes = { r = "R" } } }
  }

  expect_failures = [var.apis]
}

run "wrong_domain_empty" {
  command = plan

  variables {
    domain = {}
  }

  expect_failures = [var.domain]
}

run "wrong_domain_prefix" {
  command = plan

  variables {
    domain = { prefix = "my-aws-login" }
  }

  expect_failures = [var.domain]
}

run "wrong_domain_custom" {
  command = plan

  variables {
    domain = { custom = { name = "example.com", certificate_arn = "arn:aws:acm:us-east-1:111122223333:certificate/x" } }
  }

  expect_failures = [var.domain]
}

run "wrong_domain_certificate" {
  command = plan

  variables {
    domain = { custom = { name = "auth.example.com", certificate_arn = "arn:aws:acm:eu-west-1:111122223333:certificate/x" } }
  }

  expect_failures = [var.domain]
}

run "wrong_group_name" {
  command = plan

  variables {
    groups = { "a b" = {} }
  }

  expect_failures = [var.groups]
}

run "wrong_group_role_without_pool" {
  command = plan

  variables {
    groups = { a = { role = {} } }
  }

  expect_failures = [var.groups]
}

run "wrong_group_role" {
  command = plan

  variables {
    clients       = { web = {} }
    identity_pool = { clients = ["web"] }
    groups        = { a = { role = { managed_policy_arns = ["x"] } } }
  }

  expect_failures = [var.groups]
}

run "wrong_user_email" {
  command = plan

  variables {
    users = { a = { email = "Jane" } }
  }

  expect_failures = [var.users]
}

run "wrong_user_twice" {
  command = plan

  variables {
    users = { a = { email = "a@e.com" }, b = { email = "a@e.com" } }
  }

  expect_failures = [var.users]
}

run "wrong_user_group" {
  command = plan

  variables {
    users = { a = { email = "a@e.com", groups = ["x"] } }
  }

  expect_failures = [var.users]
}

run "wrong_user_attributes" {
  command = plan

  variables {
    users               = { a = { email = "a@e.com" } }
    required_attributes = ["given_name"]
  }

  expect_failures = [var.users]
}

run "wrong_threat_mode" {
  command = plan

  variables {
    plan              = "plus"
    threat_protection = { mode = "on" }
  }

  expect_failures = [var.threat_protection]
}

run "wrong_threat_action" {
  command = plan

  variables {
    plan              = "plus"
    threat_protection = { low_risk = "x" }
  }

  expect_failures = [var.threat_protection]
}

run "wrong_threat_notify" {
  command = plan

  variables {
    plan              = "plus"
    threat_protection = { notify_users = true }
  }

  expect_failures = [var.threat_protection]
}

run "wrong_threat_ranges" {
  command = plan

  variables {
    plan              = "plus"
    threat_protection = { blocked_ip_ranges = ["x"] }
  }

  expect_failures = [var.threat_protection]
}

run "wrong_pool_clients" {
  command = plan

  variables {
    identity_pool = { clients = ["x"] }
  }

  expect_failures = [var.identity_pool]
}

run "wrong_pool_signed_in" {
  command = plan

  variables {
    clients       = { web = {} }
    identity_pool = { clients = ["web"], signed_in_role = { inline_policies = { a = "x" } } }
  }

  expect_failures = [var.identity_pool]
}

run "wrong_pool_guest" {
  command = plan

  variables {
    clients       = { web = {} }
    identity_pool = { clients = ["web"], guest_role = { managed_policy_arns = ["x"] } }
  }

  expect_failures = [var.identity_pool]
}

run "wrong_pool_tags" {
  command = plan

  variables {
    clients       = { web = {} }
    identity_pool = { clients = ["web"], principal_tags = { a = "" } }
  }

  expect_failures = [var.identity_pool]
}

run "wrong_service_client_name" {
  command = plan

  variables {
    aws_service_clients = { a = { name_prefix = "" } }
  }

  expect_failures = [var.aws_service_clients]
}

run "wrong_service_client_users" {
  command = plan

  variables {
    aws_service_clients = { a = { name_prefix = "x", cognito_users = false } }
  }

  expect_failures = [var.aws_service_clients]
}

run "wrong_log_types" {
  command = plan

  variables {
    user_pool_logs = { types = ["x"] }
  }

  expect_failures = [var.user_pool_logs]
}

run "wrong_log_days" {
  command = plan

  variables {
    user_pool_logs = { retention_in_days = 2 }
  }

  expect_failures = [var.user_pool_logs]
}

run "wrong_alarm_key" {
  command = plan

  variables {
    alarms = { disabled = ["federation_throttles"] }
  }

  expect_failures = [var.alarms]
}

run "wrong_alarm_threshold" {
  command = plan

  variables {
    alarms = { thresholds = { sign_ups = -1 } }
  }

  expect_failures = [var.alarms]
}

run "wrong_alarm_topic" {
  command = plan

  variables {
    alarms = { sns_topic_arn = "x" }
  }

  expect_failures = [var.alarms]
}

run "wrong_alert_key" {
  command = plan

  variables {
    alerts = { A = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts" } }
  }

  expect_failures = [var.alerts]
}

run "wrong_alert_topic" {
  command = plan

  variables {
    alerts = { a = { sns_topic_arn = "x" } }
  }

  expect_failures = [var.alerts]
}

run "wrong_alert_events" {
  command = plan

  variables {
    alerts = { a = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts", events = [] } }
  }

  expect_failures = [var.alerts]
}

run "wrong_key_disabled" {
  command = plan

  variables {
    kms_key_arn    = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    user_pool_logs = { create = true }
  }

  override_data {
    target = data.aws_kms_key.this
    values = { key_state = "Disabled", enabled = true, key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_usage = "ENCRYPT_DECRYPT", aws_account_id = "111122223333" }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "wrong_key_aws_managed" {
  command = plan

  variables {
    kms_key_arn    = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    user_pool_logs = { create = true }
  }

  override_data {
    target = data.aws_kms_key.this
    values = { key_state = "Enabled", enabled = true, key_manager = "AWS", key_spec = "SYMMETRIC_DEFAULT", key_usage = "ENCRYPT_DECRYPT", aws_account_id = "111122223333" }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "wrong_key_asymmetric" {
  command = plan

  variables {
    kms_key_arn    = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    user_pool_logs = { create = true }
  }

  override_data {
    target = data.aws_kms_key.this
    values = { key_state = "Enabled", enabled = true, key_manager = "CUSTOMER", key_spec = "RSA_2048", key_usage = "ENCRYPT_DECRYPT", aws_account_id = "111122223333" }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "wrong_key_signing" {
  command = plan

  variables {
    kms_key_arn    = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    user_pool_logs = { create = true }
  }

  override_data {
    target = data.aws_kms_key.this
    values = { key_state = "Enabled", enabled = true, key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_usage = "SIGN_VERIFY", aws_account_id = "111122223333" }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "wrong_key_other_account" {
  command = plan

  variables {
    kms_key_arn    = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    user_pool_logs = { create = true }
  }

  override_data {
    target = data.aws_kms_key.this
    values = { key_state = "Enabled", enabled = true, key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_usage = "ENCRYPT_DECRYPT", aws_account_id = "444455556666" }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "wrong_service_client_refresh_token" {
  command = plan

  variables {
    aws_service_clients = { a = { name_prefix = "x", refresh_token_days = 0 } }
  }

  expect_failures = [var.aws_service_clients]
}

run "wrong_sign_ins_destination_without_sign_ins" {
  command = plan

  variables {
    encryption     = "aws_key"
    user_pool_logs = { create = true, sign_ins_destination = { arn = "arn:aws:s3:::shop-dev-logs" } }
  }

  expect_failures = [var.user_pool_logs]
}

run "wrong_sign_ins_destination_arn" {
  command = plan

  variables {
    plan              = "plus"
    encryption        = "aws_key"
    threat_protection = {}
    user_pool_logs    = { create = true, types = ["sign_ins"], sign_ins_destination = { arn = "arn:aws:s3:::shop-dev-logs/folder" } }
  }

  expect_failures = [var.user_pool_logs]
}

run "wrong_threat_emails_without_notify" {
  command = plan

  variables {
    plan              = "plus"
    threat_protection = { emails = { blocked = { subject = "Stopped", text = "We stopped it", html = "<p>We stopped it</p>" } } }
  }

  expect_failures = [var.threat_protection]
}

run "wrong_threat_emails_text" {
  command = plan

  variables {
    email             = { ses_identity_arn = "arn:aws:ses:us-east-1:111122223333:identity/example.com", from = "login@example.com" }
    plan              = "plus"
    threat_protection = { notify_users = true, emails = { blocked = { subject = "", text = "We stopped it", html = "<p>We stopped it</p>" } } }
  }

  expect_failures = [var.threat_protection]
}

run "wrong_threat_emails_link_without_domain" {
  command = plan

  variables {
    email             = { ses_identity_arn = "arn:aws:ses:us-east-1:111122223333:identity/example.com", from = "login@example.com" }
    plan              = "plus"
    threat_protection = { notify_users = true, emails = { blocked = { subject = "Stopped", text = "Was it you? {one-click-link-valid}", html = "<p>Was it you?</p>" } } }
  }

  expect_failures = [var.threat_protection]
}
