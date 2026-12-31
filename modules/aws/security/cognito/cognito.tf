resource "aws_cognito_user_pool" "this" {
  name                     = local.rendered_name
  user_pool_tier           = upper(var.plan)
  deletion_protection      = var.deletion_protection ? "ACTIVE" : "INACTIVE"
  username_attributes      = ["email"]
  auto_verified_attributes = ["email"]
  mfa_configuration        = local.mfa_modes[var.sign_in.mfa]
  tags                     = local.tags

  username_configuration {
    case_sensitive = false
  }

  admin_create_user_config {
    allow_admin_create_user_only = !var.self_sign_up

    invite_message_template {
      email_subject = var.messages.invitation.subject
      email_message = var.messages.invitation.text
      sms_message   = "Your user name is {username} and your temporary password is {####}"
    }
  }

  sign_in_policy {
    allowed_first_auth_factors = [for factor in var.sign_in.first_factors : local.first_factors[factor]]
  }

  password_policy {
    minimum_length                   = var.password_policy.minimum_length
    require_lowercase                = var.password_policy.require_lowercase
    require_uppercase                = var.password_policy.require_uppercase
    require_numbers                  = var.password_policy.require_numbers
    require_symbols                  = var.password_policy.require_symbols
    password_history_size            = var.password_policy.history_size
    temporary_password_validity_days = var.password_policy.temporary_password_days
  }

  account_recovery_setting {
    recovery_mechanism {
      name     = "verified_email"
      priority = 1
    }

    dynamic "recovery_mechanism" {
      for_each = local.email_mfa ? [1] : []

      content {
        name     = "verified_phone_number"
        priority = 2
      }
    }
  }

  user_attribute_update_settings {
    attributes_require_verification_before_update = ["email"]
  }

  verification_message_template {
    default_email_option = "CONFIRM_WITH_CODE"
    email_subject        = var.messages.verification.subject
    email_message        = var.messages.verification.text
  }

  email_configuration {
    email_sending_account  = var.email == null ? "COGNITO_DEFAULT" : "DEVELOPER"
    source_arn             = try(var.email.ses_identity_arn, null)
    from_email_address     = try(var.email.from, null)
    reply_to_email_address = try(var.email.reply_to, null)
    configuration_set      = try(var.email.configuration_set, null)
  }

  dynamic "software_token_mfa_configuration" {
    for_each = var.sign_in.mfa != "off" && contains(var.sign_in.mfa_methods, "authenticator_app") ? [1] : []

    content {
      enabled = true
    }
  }

  dynamic "email_mfa_configuration" {
    for_each = local.email_mfa ? [1] : []

    content {
      subject = var.messages.sign_in.subject
      message = var.messages.sign_in.text
    }
  }

  dynamic "web_authn_configuration" {
    for_each = contains(var.sign_in.first_factors, "passkey") ? [1] : []

    content {
      relying_party_id  = var.sign_in.passkey.domain
      user_verification = var.sign_in.passkey.user_verification
    }
  }

  dynamic "device_configuration" {
    for_each = var.sign_in.remember_devices == "off" ? [] : [1]

    content {
      challenge_required_on_new_device      = true
      device_only_remembered_on_user_prompt = var.sign_in.remember_devices == "ask"
    }
  }

  user_pool_add_ons {
    advanced_security_mode = try(upper(var.threat_protection.mode), "OFF")

    dynamic "advanced_security_additional_flows" {
      for_each = var.threat_protection == null ? [] : [1]

      content {
        custom_auth_mode = upper(var.threat_protection.custom_auth_mode)
      }
    }
  }

  schema {
    name                     = "email"
    attribute_data_type      = "String"
    developer_only_attribute = false
    mutable                  = true
    required                 = true

    string_attribute_constraints {
      min_length = "0"
      max_length = "2048"
    }
  }

  dynamic "schema" {
    for_each = var.required_attributes

    content {
      name                     = schema.value
      attribute_data_type      = "String"
      developer_only_attribute = false
      mutable                  = true
      required                 = true

      string_attribute_constraints {
        min_length = schema.value == "birthdate" ? "10" : "0"
        max_length = schema.value == "birthdate" ? "10" : "2048"
      }
    }
  }

  dynamic "schema" {
    for_each = var.custom_attributes

    content {
      name                     = schema.key
      attribute_data_type      = schema.value.type
      developer_only_attribute = false
      mutable                  = schema.value.mutable
      required                 = false

      dynamic "string_attribute_constraints" {
        for_each = schema.value.type == "String" ? [1] : []

        content {
          min_length = tostring(coalesce(schema.value.min, 0))
          max_length = tostring(coalesce(schema.value.max, 2048))
        }
      }

      dynamic "number_attribute_constraints" {
        for_each = schema.value.type == "Number" ? [1] : []

        content {
          min_value = schema.value.min == null ? null : tostring(schema.value.min)
          max_value = schema.value.max == null ? null : tostring(schema.value.max)
        }
      }
    }
  }

  dynamic "lambda_config" {
    for_each = length(var.lambda_triggers) == 0 ? [] : [1]

    content {
      create_auth_challenge          = try(var.lambda_triggers["create_auth_challenge"].lambda_arn, null)
      custom_message                 = try(var.lambda_triggers["custom_message"].lambda_arn, null)
      define_auth_challenge          = try(var.lambda_triggers["define_auth_challenge"].lambda_arn, null)
      post_authentication            = try(var.lambda_triggers["post_authentication"].lambda_arn, null)
      post_confirmation              = try(var.lambda_triggers["post_confirmation"].lambda_arn, null)
      pre_authentication             = try(var.lambda_triggers["pre_authentication"].lambda_arn, null)
      pre_sign_up                    = try(var.lambda_triggers["pre_sign_up"].lambda_arn, null)
      user_migration                 = try(var.lambda_triggers["user_migration"].lambda_arn, null)
      verify_auth_challenge_response = try(var.lambda_triggers["verify_auth_challenge_response"].lambda_arn, null)
      kms_key_id                     = local.custom_email_sender ? var.kms_key_arn : null

      dynamic "pre_token_generation_config" {
        for_each = contains(keys(var.lambda_triggers), "pre_token_generation") ? [var.lambda_triggers["pre_token_generation"]] : []

        content {
          lambda_arn     = pre_token_generation_config.value.lambda_arn
          lambda_version = coalesce(pre_token_generation_config.value.event_version, "V2_0")
        }
      }

      dynamic "custom_email_sender" {
        for_each = local.custom_email_sender ? [var.lambda_triggers["custom_email_sender"]] : []

        content {
          lambda_arn     = custom_email_sender.value.lambda_arn
          lambda_version = "V1_0"
        }
      }
    }
  }

  depends_on = [data.aws_kms_key.this]
}

resource "aws_lambda_permission" "trigger" {
  for_each = var.lambda_triggers

  statement_id   = "${local.rendered_name}-${each.key}"
  action         = "lambda:InvokeFunction"
  function_name  = join(":", slice(split(":", each.value.lambda_arn), 0, 7))
  qualifier      = try(split(":", each.value.lambda_arn)[7], null)
  principal      = "cognito-idp.amazonaws.com"
  source_arn     = aws_cognito_user_pool.this.arn
  source_account = data.aws_caller_identity.current.account_id
}
