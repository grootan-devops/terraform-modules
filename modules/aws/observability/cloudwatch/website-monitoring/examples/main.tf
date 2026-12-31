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

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "orders"
  environment = "prod"
  name        = "website-monitoring"

  service_principals = {
    sns = {
      service            = "sns.amazonaws.com"
      actions            = ["kms:GenerateDataKey", "kms:Decrypt"]
      source_accounts    = ["111122223333"]
      encryption_context = { "aws:sns:topicArn" = "arn:aws:sns:us-east-1:111122223333:orders-prod-website-alerts" }
    }

    alarms = {
      service         = "cloudwatch.amazonaws.com"
      actions         = ["kms:GenerateDataKey", "kms:Decrypt"]
      source_accounts = ["111122223333"]
    }
  }
}

module "alerts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "orders"
  environment = "prod"
  name        = "website-alerts"
  kms_key_arn = module.kms.arn
  publishers  = { alarms = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:*" }
}

module "results" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/standard?ref=<version>"

  application = "orders"
  environment = "prod"
  name        = "canary-results"
  kms_key_arn = module.kms.arn
  retention   = { delete_after_days = 90, delete_old_versions_after_days = 7 }
}

resource "aws_iam_policy" "read_test_user" {
  name = "orders-prod-read-test-user"

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = "secretsmanager:GetSecretValue"
      Resource = "arn:aws:secretsmanager:us-east-1:111122223333:secret:orders-prod-test-user-a1b2c3"
    }]
  })
}

resource "aws_cognito_identity_pool" "visitors" {
  identity_pool_name               = "orders-prod-visitors"
  allow_unauthenticated_identities = true
}

resource "aws_iam_role" "visitors" {
  name = "orders-prod-visitors"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Federated = "cognito-identity.amazonaws.com" }
      Action    = "sts:AssumeRoleWithWebIdentity"
      Condition = {
        StringEquals             = { "cognito-identity.amazonaws.com:aud" = aws_cognito_identity_pool.visitors.id }
        "ForAnyValue:StringLike" = { "cognito-identity.amazonaws.com:amr" = "unauthenticated" }
      }
    }]
  })
}

resource "aws_iam_role_policy" "visitors" {
  for_each = module.website_monitoring.guest_policies

  name   = "send-to-${each.key}"
  role   = aws_iam_role.visitors.name
  policy = each.value
}

resource "aws_cognito_identity_pool_roles_attachment" "visitors" {
  identity_pool_id = aws_cognito_identity_pool.visitors.id
  roles            = { unauthenticated = aws_iam_role.visitors.arn }
}

module "website_monitoring" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/observability/cloudwatch/website-monitoring?ref=<version>"

  application = "orders"
  environment = "prod"
  name        = "shop"
  tags        = { Team = "payments" }

  encryption               = "customer_key"
  kms_key_arn              = module.kms.arn
  artifact_bucket          = module.results.name
  create_canary_group      = true
  canary_group_names       = ["all-websites"]
  canary_policy_arns       = [aws_iam_policy.read_test_user.arn]
  permissions_boundary_arn = "arn:aws:iam::111122223333:policy/workload-boundary"

  canaries = {
    home = {
      zip_file = "home-v1.zip"
    }

    checkout = {
      handler            = "checkout.handler"
      s3_bucket          = "orders-prod-scripts"
      s3_key             = "canaries/checkout.zip"
      s3_version         = "3sL4kqtJlcpXroDTDmJrmSpXd3dIbrHY"
      runtime            = "syn-nodejs-puppeteer-19.0"
      schedule           = "rate(10 minutes)"
      timeout_in_seconds = 120
      max_retries        = 1
      memory_in_mb       = 1536
      ephemeral_storage  = 2048
      tracing            = true
      success_retention  = 7
      failure_retention  = 90

      environment_variables = {
        BASE_URL = "https://shop.example.com"
      }
    }

    admin = {
      zip_file = "admin-v3.zip"
      schedule = "cron(0 8-18 ? * MON-FRI *)"

      vpc = {
        subnet_ids         = ["subnet-0a1b2c3d4e5f60718", "subnet-1a2b3c4d5e6f70819"]
        security_group_ids = ["sg-0a1b2c3d4e5f60718"]
        ipv6               = false
      }
    }

    sale = {
      zip_file            = "sale-v1.zip"
      runtime             = "selenium"
      handler             = "sale.handler"
      schedule            = "rate(1 minute)"
      duration_in_seconds = 86400
      enabled             = false
    }
  }

  app_monitors = {
    shop = {
      domains             = ["shop.example.com", "*.shop.example.com"]
      identity_pool_id    = aws_cognito_identity_pool.visitors.id
      session_sample_rate = 0.5
      telemetries         = ["errors", "performance", "http"]
      allow_cookies       = true
      tracing             = true
      excluded_pages      = ["https://shop.example.com/admin"]
      favorite_pages      = ["https://shop.example.com/checkout"]
      custom_events       = true
      copy_to_logs        = true
      extended_metrics    = true
    }

    docs = {
      domains          = ["docs.example.com"]
      identity_pool_id = aws_cognito_identity_pool.visitors.id
      telemetries      = ["errors"]
      included_pages   = ["https://docs.example.com/start"]
    }
  }

  alarms = {
    create        = true
    sns_topic_arn = module.alerts.arn
    disabled      = ["docs_js_errors"]
    thresholds    = { checkout_failing = 100, checkout_duration = 20000, shop_js_errors = 50, shop_page_speed = 2500 }
  }
}

module "partner_monitoring" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/observability/cloudwatch/website-monitoring?ref=<version>"

  application = "orders"
  environment = "prod"
  name        = "partners"

  kms_key_arn     = module.kms.arn
  artifact_bucket = module.results.name
  canary_role     = { arn = "arn:aws:iam::111122223333:role/orders-prod-canaries" }

  canaries = {
    partner_login = {
      zip_file = "partner-login-v1.zip"
    }
  }
}

output "app_monitor_ids" {
  description = "IDs for the code snippets in the pages."
  value       = module.website_monitoring.app_monitor_ids
}
