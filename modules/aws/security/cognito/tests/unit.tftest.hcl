mock_provider "aws" {
  mock_resource "aws_cognito_user_pool" {
    defaults = {
      id       = "us-east-1_AbCdEf123"
      arn      = "arn:aws:cognito-idp:us-east-1:111122223333:userpool/us-east-1_AbCdEf123"
      endpoint = "cognito-idp.us-east-1.amazonaws.com/us-east-1_AbCdEf123"
    }
  }

  mock_resource "aws_cognito_user_pool_client" {
    defaults = {
      id = "1a2b3c4d5e6f7g8h9i0jklmnop"
    }
  }

  mock_resource "aws_cognito_identity_pool" {
    defaults = {
      id  = "us-east-1:11111111-2222-3333-4444-555555555555"
      arn = "arn:aws:cognito-identity:us-east-1:111122223333:identitypool/us-east-1:11111111-2222-3333-4444-555555555555"
    }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = {
      arn = "arn:aws:logs:us-east-1:111122223333:log-group:/aws/cognito/shop-dev-auth:*"
    }
  }

  mock_data "aws_caller_identity" {
    defaults = {
      account_id = "111122223333"
    }
  }

  mock_data "aws_kms_key" {
    defaults = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }
}

variables {
  application = "shop"
  environment = "dev"
  name        = "auth"
  kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
}

run "defaults" {
  command = apply

  assert {
    condition     = aws_cognito_user_pool.this.name == "shop-dev-auth"
    error_message = "The user pool must be named <application>-<environment>-<name>."
  }

  assert {
    condition = aws_cognito_user_pool.this.tags == tomap({
      Application = "shop"
      Environment = "dev"
      Name        = "shop-dev-auth"
      ManagedBy   = "Terraform"
    })
    error_message = "The user pool must carry exactly the four governance tags."
  }

  assert {
    condition     = aws_cognito_user_pool.this.mfa_configuration == "ON" && aws_cognito_user_pool.this.user_pool_tier == "ESSENTIALS"
    error_message = "MFA must default to ON and the tier to ESSENTIALS."
  }

  assert {
    condition     = aws_cognito_user_pool.this.deletion_protection == "ACTIVE"
    error_message = "Deletion protection must default to ACTIVE."
  }

  assert {
    condition     = length(aws_cloudwatch_log_group.this) == 1 && aws_cloudwatch_log_group.this["this"].name == "/aws/cognito/shop-dev-auth" && aws_cloudwatch_log_group.this["this"].kms_key_id == "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
    error_message = "Logs must be on by default, in /aws/cognito/<rendered name>, encrypted with kms_key_arn."
  }

  assert {
    condition     = length(aws_cognito_user_pool_client.this) == 0 && length(aws_cognito_identity_pool.this) == 0 && length(aws_cognito_user_pool_domain.this) == 0
    error_message = "Defaults create no clients, identity pools or domain."
  }
}

run "clients_groups_domain" {
  command = apply

  variables {
    domain = { name = "shop-dev-auth" }
    clients = {
      web = {
        callback_urls = ["https://app.example.com/callback"]
        oauth = {
          flows  = ["code"]
          scopes = ["openid", "email"]
        }
      }
    }
    groups = {
      admins = { description = "Administrators", precedence = 1 }
    }
  }

  assert {
    condition     = aws_cognito_user_pool_client.this["web"].name == "shop-dev-auth-web" && aws_cognito_user_pool_client.this["web"].allowed_oauth_flows_user_pool_client == true
    error_message = "The client must be named <rendered name>-<key> and enable OAuth when oauth is set."
  }

  assert {
    condition     = aws_cognito_user_pool_client.this["web"].generate_secret == false
    error_message = "generate_secret must default to false."
  }

  assert {
    condition     = aws_cognito_user_group.this["admins"].precedence == 1
    error_message = "Groups must be created from the groups map."
  }

  assert {
    condition     = aws_cognito_user_pool_domain.this["this"].domain == "shop-dev-auth"
    error_message = "A prefix domain must create one user pool domain."
  }
}

run "identity_pool_roles" {
  command = apply

  variables {
    clients = {
      web = {}
    }
    identity_pools = {
      app = {
        client_keys            = ["web"]
        authenticated_role_arn = "arn:aws:iam::111122223333:role/shop-dev-auth-identity-auth"
      }
    }
  }

  assert {
    condition     = aws_cognito_identity_pool.this["app"].identity_pool_name == "shop-dev-auth-app" && aws_cognito_identity_pool.this["app"].allow_unauthenticated_identities == false
    error_message = "The identity pool must be named <rendered name>-<key> and deny unauthenticated identities by default."
  }

  assert {
    condition     = aws_cognito_identity_pool_roles_attachment.this["app"].roles == tomap({ authenticated = "arn:aws:iam::111122223333:role/shop-dev-auth-identity-auth" })
    error_message = "Only the authenticated role must be attached when no unauthenticated role is set."
  }
}

run "custom_email_sender_uses_kms" {
  command = apply

  variables {
    lambda_triggers = {
      custom_email_sender = {
        lambda_arn = "arn:aws:lambda:us-east-1:111122223333:function:shop-dev-mailer"
      }
    }
  }

  assert {
    condition     = aws_cognito_user_pool.this.lambda_config[0].kms_key_id == "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
    error_message = "The custom email sender must be encrypted with kms_key_arn."
  }
}

run "rejects_invalid_environment" {
  command = plan

  variables {
    environment = "production"
  }

  expect_failures = [var.environment]
}

run "rejects_kms_alias" {
  command = plan

  variables {
    kms_key_arn = "alias/shop-auth"
  }

  expect_failures = [var.kms_key_arn]
}

run "rejects_advanced_security_on_essentials" {
  command = plan

  variables {
    user_pool = {
      tier                   = "ESSENTIALS"
      advanced_security_mode = "ENFORCED"
    }
  }

  expect_failures = [var.user_pool]
}

run "rejects_unknown_client_key_in_identity_pool" {
  command = plan

  variables {
    identity_pools = {
      app = { client_keys = ["missing"] }
    }
  }

  expect_failures = [var.identity_pools]
}

run "rejects_unauthenticated_role_without_flag" {
  command = plan

  variables {
    identity_pools = {
      app = { unauthenticated_role_arn = "arn:aws:iam::111122223333:role/shop-dev-auth-anon" }
    }
  }

  expect_failures = [var.identity_pools]
}

run "rejects_custom_domain_without_certificate" {
  command = plan

  variables {
    domain = { name = "auth.example.com" }
  }

  expect_failures = [var.domain]
}

run "rejects_clients_key_with_uppercase" {
  command = plan

  variables {
    clients = {
      Web = {}
    }
  }

  expect_failures = [var.clients]
}

run "rejects_invite_without_username" {
  command = plan

  variables {
    user_pool = {
      invite_email = { subject = "Hi", message = "Code {####}" }
    }
  }

  expect_failures = [var.user_pool]
}
