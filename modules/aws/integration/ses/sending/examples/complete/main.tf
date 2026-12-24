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

provider "aws" {
  alias  = "ireland"
  region = local.second_region
}

variable "domain_is_verified" {
  description = "false on the first apply. Set true when the console shows the domain as verified in both Regions, and apply again."
  type        = bool
  default     = false
}

locals {
  account_id      = "111122223333"
  partner_account = "444455556666"
  region          = "us-east-1"
  second_region   = "eu-west-1"
  domain          = "shop.example.com"
  topic_arn       = "arn:aws:sns:${local.region}:${local.account_id}:shop-prod-email-events"

  templates = {
    welcome = {
      subject = "Welcome, {{name}}"
      html    = "<p>Hello {{name}}, your shop account is ready.</p>"
      text    = "Hello {{name}}, your shop account is ready."
    }
  }
}

data "aws_route53_zone" "example" {
  name = "example.com"
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "email"

  service_principals = {
    ses = {
      service            = "ses.amazonaws.com"
      actions            = ["kms:GenerateDataKey", "kms:Decrypt"]
      encryption_context = { "aws:sns:topicArn" = local.topic_arn }
    }

    cloudwatch = {
      service            = "cloudwatch.amazonaws.com"
      actions            = ["kms:GenerateDataKey", "kms:Decrypt"]
      encryption_context = { "aws:sns:topicArn" = local.topic_arn }
    }
  }
}

module "email_events" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "email-events"
  kms_key_arn = module.kms.arn

  policy_statements = {
    SesAndAlarms = {
      actions            = ["SNS:Publish"]
      service_principals = ["ses.amazonaws.com", "cloudwatch.amazonaws.com"]
      conditions         = [{ test = "StringEquals", variable = "aws:SourceAccount", values = [local.account_id] }]
    }
  }
}

module "email" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/ses/sending?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "email"
  tags        = { Team = "shop" }
  identity    = local.domain

  mail_from = {
    domain            = "bounce.${local.domain}"
    reject_without_mx = var.domain_is_verified
  }

  dmarc = {
    policy         = "quarantine"
    report_address = "dmarc@example.com"
  }

  forward_feedback_by_email = false
  require_tls               = true
  sending_enabled           = true
  max_delivery_seconds      = 3600
  suppressed_reasons        = ["BOUNCE", "COMPLAINT"]
  reputation_metrics        = true

  senders = var.domain_is_verified ? {
    Partner = {
      arns           = ["arn:aws:iam::${local.partner_account}:root"]
      from_addresses = ["partner-*@${local.domain}"]
    }
  } : {}

  cognito_user_pools = var.domain_is_verified ? {
    ShopLogin = "arn:aws:cognito-idp:mx-central-1:${local.account_id}:userpool/*"
  } : {}

  tracking = var.domain_is_verified ? {
    domain          = "click.${local.domain}"
    https           = "required"
    cdn_domain_name = "d111111abcdef8.cloudfront.net"
  } : null

  event_destinations = {
    problems = {
      events = ["BOUNCE", "COMPLAINT", "REJECT", "RENDERING_FAILURE", "DELIVERY_DELAY"]
      sns    = { topic_arn = module.email_events.ready_arn }
    }

    history = {
      events   = ["SEND", "DELIVERY", "BOUNCE", "COMPLAINT", "OPEN", "CLICK"]
      firehose = { stream_arn = "arn:aws:firehose:${local.region}:${local.account_id}:deliverystream/shop-prod-email-history" }
    }

    rules = {
      events       = ["SUBSCRIPTION"]
      event_bridge = true
      enabled      = true
    }

    campaigns = {
      events     = ["DELIVERY", "OPEN", "CLICK"]
      cloudwatch = { campaign = { source = "message_tag", default_value = "none" } }
    }
  }

  role                     = null
  managed_policy_arns      = ["arn:aws:iam::${local.account_id}:policy/email-extra"]
  permissions_boundary_arn = "arn:aws:iam::${local.account_id}:policy/boundary"

  dedicated_ips = {
    type = "managed"
  }

  deliverability_manager = {
    engagement_metrics        = false
    optimized_shared_delivery = true
  }

  contact_list = {
    description = "Customers of the shop."
    topics = {
      offers = {
        display_name          = "Offers"
        description           = "Our offers, once a week."
        subscribed_by_default = false
      }
    }
  }

  templates       = local.templates
  tenants         = ["store-north", "store-south"]
  global_endpoint = { secondary_region = local.second_region }

  alarms = {
    create        = true
    sns_topic_arn = module.email_events.arn
    disabled      = []
    thresholds    = { bounce_rate = 0.015 }
  }
}

module "email_ireland" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/ses/sending?ref=<version>"
  providers = { aws = aws.ireland }

  application          = "shop"
  environment          = "prod"
  name                 = "email"
  identity             = local.domain
  mail_from            = { domain = "bounce-eu.${local.domain}" }
  dmarc                = null
  max_delivery_seconds = 3600
  templates            = local.templates
}

resource "aws_route53_record" "email" {
  for_each = module.email.dns_records

  zone_id = data.aws_route53_zone.example.zone_id
  name    = each.value.name
  type    = each.value.type
  ttl     = each.value.ttl
  records = each.value.records
}

resource "aws_route53_record" "email_ireland" {
  for_each = module.email_ireland.dns_records

  zone_id = data.aws_route53_zone.example.zone_id
  name    = each.value.name
  type    = each.value.type
  ttl     = each.value.ttl
  records = each.value.records
}

module "orders_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = "shop"
  environment      = "prod"
  name             = "orders"
  trusted_services = ["lambda.amazonaws.com"]

  inline_policies = {
    send-mail = { json = module.email.sender_policy_json }
  }
}

output "app_settings" {
  description = "What the app needs to send: the configuration set, the template and the global endpoint."
  value = {
    configuration_set = module.email.configuration_set_name
    welcome_template  = module.email.template_names["welcome"]
    endpoint_id       = module.email.global_endpoint_id
  }
}
