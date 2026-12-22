resource "aws_cognito_user_pool" "this" {
  name           = local.rendered_name
  user_pool_tier = var.user_pool.tier

  deletion_protection      = var.user_pool.deletion_protection
  mfa_configuration        = var.user_pool.mfa_configuration
  username_attributes      = ["email"]
  auto_verified_attributes = ["email"]

  admin_create_user_config {
    allow_admin_create_user_only = var.user_pool.allow_admin_create_user_only

    invite_message_template {
      email_subject = var.user_pool.invite_email.subject
      email_message = var.user_pool.invite_email.message
      sms_message   = "Your username is {username} and temporary password is {####}."
    }
  }

  dynamic "user_pool_add_ons" {
    for_each = var.user_pool.advanced_security_mode == "OFF" ? [] : [1]
    content {
      advanced_security_mode = var.user_pool.advanced_security_mode
    }
  }

  account_recovery_setting {
    recovery_mechanism {
      name     = "verified_email"
      priority = 1
    }
  }

  device_configuration {
    challenge_required_on_new_device      = true
    device_only_remembered_on_user_prompt = true
  }

  email_configuration {
    email_sending_account  = var.email.sending_account
    source_arn             = var.email.ses_arn
    from_email_address     = var.email.from_email_address
    reply_to_email_address = var.email.reply_to_email_address
    configuration_set      = var.email.configuration_set
  }

  verification_message_template {
    default_email_option = "CONFIRM_WITH_CODE"
    email_subject        = var.user_pool.email_verification.subject
    email_message        = var.user_pool.email_verification.message
  }

  password_policy {
    minimum_length                   = var.user_pool.password_policy.minimum_length
    require_lowercase                = var.user_pool.password_policy.require_lowercase
    require_uppercase                = var.user_pool.password_policy.require_uppercase
    require_numbers                  = var.user_pool.password_policy.require_numbers
    require_symbols                  = var.user_pool.password_policy.require_symbols
    temporary_password_validity_days = var.user_pool.password_policy.temporary_password_validity_days
  }

  sign_in_policy {
    allowed_first_auth_factors = var.user_pool.allowed_first_auth_factors
  }

  dynamic "software_token_mfa_configuration" {
    for_each = var.user_pool.mfa_configuration == "OFF" ? [] : [1]
    content {
      enabled = true
    }
  }

  username_configuration {
    case_sensitive = false
  }

  user_attribute_update_settings {
    attributes_require_verification_before_update = ["email"]
  }

  schema {
    name                     = "email"
    attribute_data_type      = "String"
    developer_only_attribute = false
    mutable                  = true
    required                 = true

    string_attribute_constraints {
      min_length = "5"
      max_length = "2048"
    }
  }

  dynamic "schema" {
    for_each = { for attribute in var.custom_schema_attributes : attribute.name => attribute }
    content {
      name                     = "custom:${schema.value.name}"
      attribute_data_type      = schema.value.attribute_data_type
      developer_only_attribute = false
      mutable                  = schema.value.mutable
      required                 = schema.value.required

      dynamic "string_attribute_constraints" {
        for_each = schema.value.attribute_data_type == "String" && (schema.value.min_length != null || schema.value.max_length != null) ? [1] : []
        content {
          min_length = tostring(coalesce(schema.value.min_length, 0))
          max_length = tostring(coalesce(schema.value.max_length, 2048))
        }
      }
    }
  }

  dynamic "lambda_config" {
    for_each = local.lambda_config_enabled ? [1] : []
    content {
      create_auth_challenge          = var.lambda_triggers.create_auth_challenge
      custom_message                 = var.lambda_triggers.custom_message
      define_auth_challenge          = var.lambda_triggers.define_auth_challenge
      post_authentication            = var.lambda_triggers.post_authentication
      post_confirmation              = var.lambda_triggers.post_confirmation
      pre_authentication             = var.lambda_triggers.pre_authentication
      pre_sign_up                    = var.lambda_triggers.pre_sign_up
      pre_token_generation           = var.lambda_triggers.pre_token_generation
      user_migration                 = var.lambda_triggers.user_migration
      verify_auth_challenge_response = var.lambda_triggers.verify_auth_challenge_response
      kms_key_id                     = var.lambda_triggers.custom_email_sender != null ? var.kms_key_arn : null

      dynamic "custom_email_sender" {
        for_each = var.lambda_triggers.custom_email_sender != null ? [var.lambda_triggers.custom_email_sender] : []
        content {
          lambda_arn     = custom_email_sender.value.lambda_arn
          lambda_version = custom_email_sender.value.lambda_version
        }
      }
    }
  }

  tags = local.tags
}
