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
  region = local.region
}

locals {
  account_id = "111122223333"
  region     = "us-east-1"
  topic_arn  = "arn:aws:sns:${local.region}:${local.account_id}:shop-prod-login-alerts"
  secrets    = "arn:aws:secretsmanager:${local.region}:${local.account_id}:secret"
  functions  = "arn:aws:lambda:${local.region}:${local.account_id}:function"
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "login"

  key_policy_statements = {
    logs = {
      principals = { Service = ["logs.${local.region}.amazonaws.com"] }
      actions = [
        "kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey",
        "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey",
      ]
      conditions = [{
        test     = "ArnLike"
        variable = "kms:EncryptionContext:aws:logs:arn"
        values   = ["arn:aws:logs:${local.region}:${local.account_id}:log-group:/aws/vendedlogs/cognito/shop-prod-login/*"]
      }]
    }
  }

  service_principals = {
    sns = {
      service            = "sns.amazonaws.com"
      actions            = ["kms:GenerateDataKey", "kms:Decrypt"]
      source_accounts    = [local.account_id]
      encryption_context = { "aws:sns:topicArn" = local.topic_arn }
    }

    cloudwatch = {
      service            = "cloudwatch.amazonaws.com"
      actions            = ["kms:GenerateDataKey", "kms:Decrypt"]
      encryption_context = { "aws:sns:topicArn" = local.topic_arn }
    }

    events = {
      service            = "events.amazonaws.com"
      actions            = ["kms:GenerateDataKey", "kms:Decrypt"]
      encryption_context = { "aws:sns:topicArn" = local.topic_arn }
    }
  }
}

module "alerts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "login-alerts"
  kms_key_arn = module.kms.arn

  policy_statements = {
    AlarmsAndEvents = {
      actions            = ["SNS:Publish"]
      service_principals = ["cloudwatch.amazonaws.com", "events.amazonaws.com"]
      conditions         = [{ test = "StringEquals", variable = "aws:SourceAccount", values = [local.account_id] }]
    }
  }
}

module "sign_in_logs" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/standard?ref=<version>"

  application  = "shop"
  environment  = "prod"
  name         = "sign-in-logs"
  encryption   = "aws_key"
  log_delivery = ["cloudwatch_delivery"]
}

module "login" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/cognito?ref=<version>"

  application         = "shop"
  environment         = "prod"
  name                = "login"
  tags                = { Team = "platform" }
  plan                = "plus"
  encryption          = "customer_key"
  kms_key_arn         = module.kms.arn
  deletion_protection = true
  self_sign_up        = true

  sign_in = {
    first_factors    = ["password", "email_otp", "passkey"]
    mfa              = "optional"
    mfa_methods      = ["authenticator_app", "email"]
    remember_devices = "ask"
    passkey          = { domain = "auth.shop.example.com", user_verification = "required" }
  }

  password_policy = {
    minimum_length          = 14
    require_lowercase       = true
    require_uppercase       = true
    require_numbers         = true
    require_symbols         = true
    history_size            = 10
    temporary_password_days = 3
  }

  email = {
    ses_identity_arn  = "arn:aws:ses:${local.region}:${local.account_id}:identity/shop.example.com"
    from              = "Shop <login@shop.example.com>"
    reply_to          = "help@shop.example.com"
    configuration_set = "shop-login"
  }

  messages = {
    invitation   = { subject = "Welcome to Shop", text = "Your user name is {username} and your temporary password is {####}" }
    verification = { subject = "Your Shop code", text = "Your code is {####}" }
    sign_in      = { subject = "Your Shop sign-in code", text = "Your sign-in code is {####}" }
  }

  required_attributes = ["given_name"]

  custom_attributes = {
    customer_number = { type = "Number", mutable = false, min = 1 }
    department      = { min = 1, max = 64 }
  }

  lambda_triggers = {
    custom_email_sender  = { lambda_arn = "${local.functions}:shop-prod-login-email" }
    pre_sign_up          = { lambda_arn = "${local.functions}:shop-prod-login-check-sign-up:live" }
    pre_token_generation = { lambda_arn = "${local.functions}:shop-prod-login-tokens", event_version = "V3_0" }
  }

  identity_providers = {
    google = {
      type          = "google"
      client_id     = "1234567890-example.apps.googleusercontent.com"
      client_secret = { arn = "${local.secrets}:shop-prod-google-login-AbCdEf" }

      attribute_mapping = {
        email      = "email"
        given_name = "given_name"
      }
    }

    apple = {
      type          = "apple"
      client_id     = "com.example.shop"
      client_secret = { arn = "${local.secrets}:shop-prod-apple-login-AbCdEf", json_key = "private_key" }
      apple         = { team_id = "A1B2C3D4E5", key_id = "F6G7H8J9K0" }

      attribute_mapping = {
        email      = "email"
        given_name = "firstName"
      }
    }

    partner-okta = {
      type          = "oidc"
      client_id     = "0oa1example"
      scopes        = ["openid", "email", "profile"]
      email_domains = ["partner.example.org"]
      oidc          = { issuer = "https://partner.okta.com", request_method = "GET" }

      client_secret = {
        arn        = "${local.secrets}:shop-prod-partner-login-AbCdEf"
        json_key   = "client_secret"
        version_id = "11111111-1111-4111-8111-111111111111"
      }

      attribute_mapping = {
        email      = "email"
        given_name = "given_name"
      }
    }

    staff = {
      type          = "saml"
      email_domains = ["shop.example.com"]

      saml = {
        metadata_url       = "https://login.microsoftonline.com/11111111-1111-4111-8111-111111111111/federationmetadata/2007-06/federationmetadata.xml"
        sign_requests      = true
        encrypted_answers  = true
        sign_out           = true
        start_from_company = false
      }

      attribute_mapping = {
        email      = "http://schemas.xmlsoap.org/ws/2005/05/identity/claims/emailaddress"
        given_name = "http://schemas.xmlsoap.org/ws/2005/05/identity/claims/givenname"
      }
    }
  }

  apis = {
    orders = {
      identifier = "https://orders.shop.example.com"

      scopes = {
        read  = "Read orders"
        write = "Create and change orders"
      }
    }
  }

  clients = {
    web = {
      callback_urls          = ["https://shop.example.com/callback", "http://localhost:3000/callback"]
      logout_urls            = ["https://shop.example.com"]
      scopes                 = ["openid", "email", "profile", "https://orders.shop.example.com/read"]
      identity_providers     = ["google", "apple", "partner-okta"]
      access_token_minutes   = 15
      id_token_minutes       = 15
      refresh_token_days     = 7
      rotation_grace_seconds = 30
      sign_in_minutes        = 5
      read_attributes        = ["email", "email_verified", "given_name", "custom:customer_number"]
      write_attributes       = ["email", "given_name"]

      branding = {
        settings_json = jsonencode({ categories = { global = { colorSchemeMode = "LIGHT" } } })
        images = {
          logo = {
            category   = "FORM_LOGO"
            color_mode = "LIGHT"
            extension  = "SVG"
            base64     = base64encode("<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"10\" height=\"10\"/>")
          }
        }
      }
    }

    admin = {
      secret                       = true
      callback_urls                = ["https://admin.shop.example.com/oauth2/idpresponse"]
      cognito_users                = false
      identity_providers           = ["staff"]
      auth_flows                   = ["ALLOW_USER_AUTH"]
      rotate_refresh_token         = false
      accept_ip_address_of_the_app = true
    }

    nightly-export = {
      type   = "machine"
      secret = true
      scopes = ["https://orders.shop.example.com/read"]
    }
  }

  domain = {
    prefix = "shop-prod-login"
    custom = {
      name            = "auth.shop.example.com"
      certificate_arn = "arn:aws:acm:us-east-1:${local.account_id}:certificate/1a2b3c4d-1a2b-4c3d-8e4f-1a2b3c4d5e6f"
    }
  }

  groups = {
    customers = { description = "Everybody who buys", precedence = 20 }

    support = {
      description = "Reads the files of customers"
      precedence  = 10

      role = {
        managed_policy_arns = ["arn:aws:iam::${local.account_id}:policy/shop-prod-read-tickets"]

        inline_policies = {
          read-customer-files = jsonencode({
            Version   = "2012-10-17"
            Statement = [{ Effect = "Allow", Action = "s3:GetObject", Resource = "arn:aws:s3:::shop-prod-customer-files/*" }]
          })
        }
      }
    }
  }

  users = {
    first-admin = {
      email      = "jane@shop.example.com"
      groups     = ["support"]
      attributes = { given_name = "Jane", "custom:customer_number" = "1" }
      enabled    = true
    }

    auditor = {
      email      = "audit@shop.example.com"
      attributes = { given_name = "Audit", "custom:customer_number" = "2" }
      invitation = false
    }
  }

  threat_protection = {
    mode                   = "enforced"
    custom_auth_mode       = "audit"
    block_stolen_passwords = true
    low_risk               = "allow"
    medium_risk            = "mfa_if_set_up"
    high_risk              = "block"
    notify_users           = true
    blocked_ip_ranges      = ["198.51.100.0/24"]
    trusted_ip_ranges      = ["192.0.2.0/24"]

    emails = {
      blocked = {
        subject = "We stopped a sign-in to your Shop account"
        text    = "Somebody tried to sign in from {city}, {country} at {login-time}. If it was you: {one-click-link-valid}"
        html    = "<p>Somebody tried to sign in from {city}, {country} at {login-time}. If it was you: {one-click-link-valid}</p>"
      }
    }
  }

  identity_pool = {
    clients        = ["web"]
    principal_tags = { customer = "sub" }

    signed_in_role = {
      permissions_boundary_arn = "arn:aws:iam::${local.account_id}:policy/app-boundary"

      inline_policies = {
        own-files = jsonencode({
          Version   = "2012-10-17"
          Statement = [{ Effect = "Allow", Action = ["s3:GetObject", "s3:PutObject"], Resource = "arn:aws:s3:::shop-prod-customer-files/$${aws:PrincipalTag/customer}/*" }]
        })
      }
    }

    guest_role = {
      inline_policies = {
        send-events = jsonencode({
          Version   = "2012-10-17"
          Statement = [{ Effect = "Allow", Action = "rum:PutRumEvents", Resource = "arn:aws:rum:${local.region}:${local.account_id}:appmonitor/shop-prod-web" }]
        })
      }
    }
  }

  user_pool_logs = {
    create               = true
    types                = ["message_errors", "sign_ins"]
    retention_in_days    = 14
    sign_ins_destination = { arn = module.sign_in_logs.ready.arn }
  }

  alarms = {
    create        = true
    sns_topic_arn = module.alerts.arn
    disabled      = ["token_refresh_throttles"]

    thresholds = {
      account_takeover        = 25
      sign_in_success_percent = 50
      sign_ups                = 200
    }
  }

  alerts = {
    changes = {
      sns_topic_arn = module.alerts.arn
      events        = ["deleted", "settings_changed", "providers_changed", "clients_changed"]
      enabled       = true
    }
  }
}

module "search_login" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/cognito?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "search-login"
  domain      = { prefix = "shop-prod-search" }

  clients = {
    placeholder = {}
  }

  identity_pool = {
    clients = ["placeholder"]
  }

  aws_service_clients = {
    dashboards = {
      name_prefix          = "AmazonOpenSearchService-shop-prod-search"
      access_token_minutes = 30
      id_token_minutes     = 30
      refresh_token_days   = 1
    }
  }
}
