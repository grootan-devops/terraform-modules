terraform {
  required_version = ">= 1.17.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.75.0"
    }
  }
}

provider "aws" {
  region = "us-east-1"
}

# Placeholders for resources created elsewhere in the stack: the key (security/kms),
# the SES identity (email), the lambda functions and the IAM roles.
locals {
  kms_key_arn      = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
  ses_identity_arn = "arn:aws:ses:us-east-1:111122223333:identity/example.com"
  mailer_arn       = "arn:aws:lambda:us-east-1:111122223333:function:shop-prod-mailer"
  auth_role_arn    = "arn:aws:iam::111122223333:role/shop-prod-auth-identity"
  admin_role_arn   = "arn:aws:iam::111122223333:role/shop-prod-auth-admins"
}

module "auth" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/cognito?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "auth"
  kms_key_arn = local.kms_key_arn
  tags        = { Team = "platform" }

  user_pool = {
    tier                         = "PLUS"
    advanced_security_mode       = "ENFORCED"
    mfa_configuration            = "ON"
    deletion_protection          = "ACTIVE"
    allow_admin_create_user_only = false
    allowed_first_auth_factors   = ["PASSWORD", "EMAIL_OTP", "WEB_AUTHN"]
    password_policy = {
      minimum_length = 14
    }
  }

  email = {
    sending_account        = "DEVELOPER"
    ses_arn                = local.ses_identity_arn
    from_email_address     = "no-reply@example.com"
    reply_to_email_address = "support@example.com"
  }

  lambda_triggers = {
    custom_email_sender = {
      lambda_arn = local.mailer_arn
    }
  }

  clients = {
    web = {
      callback_urls = ["https://app.example.com/auth/callback"]
      logout_urls   = ["https://app.example.com/"]
      oauth = {
        flows  = ["code"]
        scopes = ["openid", "email", "profile"]
      }
    }
  }

  groups = {
    admins = {
      description = "Application administrators"
      precedence  = 1
      role_arn    = local.admin_role_arn
    }
  }

  domain = {
    name            = "auth.example.com"
    certificate_arn = "arn:aws:acm:us-east-1:111122223333:certificate/11111111-2222-3333-4444-555555555555"
  }

  identity_pools = {
    app = {
      client_keys            = ["web"]
      authenticated_role_arn = local.auth_role_arn
    }
  }

  custom_schema_attributes = [
    { name = "tenant", attribute_data_type = "String", min_length = 1, max_length = 64 },
  ]

  cloudwatch_logs = {
    retention_in_days = 90
  }
}

output "user_pool_arn" {
  value = module.auth.user_pool_arn
}

output "client_ids" {
  value = module.auth.client_ids
}
