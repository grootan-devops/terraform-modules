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
  region = "eu-west-1"
}

provider "aws" {
  alias  = "us_east_1"
  region = "us-east-1"
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "waf"

  service_principals = {
    alarms = {
      service         = "cloudwatch.amazonaws.com"
      actions         = ["kms:GenerateDataKey", "kms:Decrypt"]
      source_accounts = ["111122223333"]
    }
  }

  key_policy_statements = {
    logs = {
      principals = { Service = ["logs.eu-west-1.amazonaws.com"] }
      actions    = ["kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey", "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey"]
      conditions = [{ test = "ArnLike", variable = "kms:EncryptionContext:aws:logs:arn", values = ["arn:aws:logs:eu-west-1:111122223333:log-group:aws-waf-logs-shop-prod-*"] }]
    }
  }
}

module "alerts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "waf-alerts"
  kms_key_arn = module.kms.arn
  publishers  = { alarms = "arn:aws:cloudwatch:eu-west-1:111122223333:alarm:*" }
}

module "load_balancer" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/load-balancer?ref=<version>"

  application        = "shop"
  environment        = "prod"
  name               = "web"
  type               = "application"
  public             = true
  subnet_ids         = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
  security_group_ids = ["sg-0123456789abcdef0"]
  certificate_arn    = "arn:aws:acm:eu-west-1:111122223333:certificate/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
  listeners          = { https = { port = 443, response = { status = 200, body = "ok" } } }
}

module "waf" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/waf?ref=<version>"

  application        = "shop"
  environment        = "prod"
  name               = "web"
  tags               = { Team = "security" }
  kms_key_arn        = module.kms.arn
  association_arns   = { web = module.load_balancer.arn }
  allowed_ips        = ["203.0.113.0/24"]
  blocked_ips        = ["198.51.100.7/32"]
  blocked_countries  = ["KP"]
  ip_sets            = { office = ["203.0.113.0/24", "2001:db8::/32"] }
  own_rules_capacity = 500
  token_domains      = ["example.com"]
  block_page         = { body = "<h1>Not allowed</h1>" }

  managed_rules = {
    ip_reputation    = {}
    known_bad_inputs = {}
    common           = { actions = { NoUserAgent_HEADER = "count" } }
    sql_database     = {}
    php              = { count_only = true }
  }

  upload_paths = ["/upload"]

  rate_limits = {
    everybody = { limit = 2000 }
    login     = { limit = 50, window_seconds = 60, paths = ["/login", "/reset"], action = "captcha" }
  }

  rules = {
    admin-only-from-office = {
      priority = 10
      conditions = [
        { field = "path", compare = "starts_with", values = ["/admin"] },
        { field = "ip", values = ["office"], not = true },
      ]
    }
    count-tools = {
      priority   = 20
      action     = "count"
      labels     = ["tool"]
      conditions = [{ field = "header:user-agent", compare = "contains", values = ["curl", "python"] }]
    }
    no-tools-at-checkout = {
      priority = 30
      action   = "challenge"
      conditions = [
        { field = "label", values = ["tool"] },
        { field = "path", compare = "equals", values = ["/checkout"] },
      ]
    }
  }

  logs = {
    create            = true
    retention_in_days = 3
    actions           = ["BLOCK", "COUNT", "CAPTCHA", "CHALLENGE"]
    hidden_headers    = ["authorization", "cookie", "x-api-key"]
  }

  alarms = {
    create        = true
    sns_topic_arn = module.alerts.arn
    thresholds    = { blocked_requests = 1000 }
  }
}

module "cloudfront_waf" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/waf?ref=<version>"
  providers = { aws = aws.us_east_1 }

  application = "shop"
  environment = "prod"
  name        = "cdn"
  scope       = "cloudfront"

  managed_rules = {
    ip_reputation    = {}
    known_bad_inputs = {}
    common           = {}
  }
}
