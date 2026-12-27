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
  name        = "certificates"
  service_principals = {
    alarms = {
      service         = "cloudwatch.amazonaws.com"
      actions         = ["kms:GenerateDataKey", "kms:Decrypt"]
      source_accounts = ["111122223333"]
    }

    events = {
      service            = "events.amazonaws.com"
      actions            = ["kms:GenerateDataKey", "kms:Decrypt"]
      encryption_context = { "aws:sns:topicArn" = "arn:aws:sns:eu-west-1:111122223333:shop-prod-certificates" }
    }
  }
}

module "alerts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "certificates"
  kms_key_arn = module.kms.arn
  publishers  = { alarms = "arn:aws:cloudwatch:eu-west-1:111122223333:alarm:*" }

  policy_statements = {
    EventBridge = {
      actions            = ["SNS:Publish"]
      service_principals = ["events.amazonaws.com"]
      conditions         = [{ test = "StringEquals", variable = "aws:SourceAccount", values = ["111122223333"] }]
    }
  }
}

module "zone" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/route53/zone?ref=<version>"
  providers = { aws = aws, aws.us_east_1 = aws.us_east_1 }

  application = "shop"
  environment = "prod"
  name        = "com"
  domain_name = "example.com"
  type        = "public"
}

module "second_zone" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/route53/zone?ref=<version>"
  providers = { aws = aws, aws.us_east_1 = aws.us_east_1 }

  application = "shop"
  environment = "prod"
  name        = "net"
  domain_name = "example.net"
  type        = "public"
}

module "certificate" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/acm?ref=<version>"

  application      = "shop"
  environment      = "prod"
  name             = "web"
  tags             = { Team = "web" }
  domain_name      = "example.com"
  other_names      = ["*.example.com", "www.example.net"]
  zone_id          = module.zone.id
  other_zone_ids   = { "www.example.net" = module.second_zone.id }
  key_algorithm    = "EC_prime256v1"
  exportable       = false
  transparency_log = true
  wait_minutes     = 60

  alarms = {
    create        = true
    sns_topic_arn = module.alerts.arn
    thresholds    = { days_to_expiry = 25 }
  }

  alerts = {
    renewal = { sns_topic_arn = module.alerts.arn, events = ["expiring", "expired", "action_required"] }
    issued  = { sns_topic_arn = module.alerts.arn, events = ["available"], enabled = false }
  }
}

module "cloudfront_certificate" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/acm?ref=<version>"
  providers = { aws = aws.us_east_1 }

  application = "shop"
  environment = "prod"
  name        = "cdn"
  domain_name = "cdn.example.com"
  zone_id     = module.zone.id
}

module "partner_certificate" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/acm?ref=<version>"

  application  = "shop"
  environment  = "prod"
  name         = "partner"
  domain_name  = "shop.example.org"
  validation   = "dns_elsewhere"
  wait_minutes = 0
}

module "mail_certificate" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/acm?ref=<version>"

  application  = "shop"
  environment  = "prod"
  name         = "old-shop"
  domain_name  = "old.example.org"
  validation   = "email"
  email_domain = "example.org"
  wait_minutes = 0
}

module "internal_certificate" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/acm?ref=<version>"

  application      = "shop"
  environment      = "prod"
  name             = "internal"
  domain_name      = "orders.shop.internal"
  transparency_log = false

  private_ca = {
    arn               = "arn:aws:acm-pca:eu-west-1:111122223333:certificate-authority/0a1b2c3d-1111-4222-8333-444455556666"
    renew_days_before = 60
  }
}

module "acme" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/acm?ref=<version>"

  application              = "shop"
  environment              = "prod"
  name                     = "acme"
  permissions_boundary_arn = "arn:aws:iam::111122223333:policy/boundary"

  acme = {
    domains = {
      "servers.example.com" = { zone_id = module.zone.id, subdomains = true, wildcards = true }
      "shop.example.org"    = { exact = true }
    }

    clients = {
      kubernetes = { names = ["*.servers.example.com"], can_revoke = true, expires_after_days = 2, managed_policy_arns = ["arn:aws:iam::111122223333:policy/more"] }
      certbot    = { credential_version = 2 }
      partner    = { role = { arn = "arn:aws:iam::111122223333:role/partner-certificates" }, expires_after_days = 0 }
    }

    key_algorithms   = ["EC_secp384r1"]
    contact_required = true
    certificate_tags = { Team = "platform" }
  }

  alarms = { create = true, sns_topic_arn = module.alerts.arn, thresholds = { issuance_failed = 3 } }
  alerts = { ending = { sns_topic_arn = module.alerts.arn, events = ["expiring", "expired"] } }
}
