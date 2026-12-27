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
  alias  = "us_east_1"
  region = "us-east-1"
}

variable "relay_login_is_stored" {
  description = "false on the first apply. Store the user name and password of the relay in its secret by hand, then set true and apply again."
  type        = bool
  default     = false
}

locals {
  account_id = "111122223333"
  region     = "us-east-1"
  domain     = "inbox.example.com"
  name_arn   = "arn:aws:ses:${local.region}:${local.account_id}"
  topic_arn  = "arn:aws:sns:${local.region}:${local.account_id}:shop-prod-inbox-events"
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "inbox"

  key_policy_statements = {
    archive = {
      principals = { Service = ["ses.amazonaws.com"] }
      actions    = ["kms:Decrypt", "kms:DescribeKey", "kms:GenerateDataKey"]
      conditions = [{ test = "Bool", variable = "aws:PrincipalIsAWSService", values = ["true"] }]
    }

    logs = {
      principals = { Service = ["logs.${local.region}.amazonaws.com"] }
      actions = [
        "kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey",
        "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey",
      ]
      conditions = [{
        test     = "ArnLike"
        variable = "kms:EncryptionContext:aws:logs:arn"
        values   = ["arn:aws:logs:${local.region}:${local.account_id}:log-group:/aws/vendedlogs/ses/shop-prod-inbox/*"]
      }]
    }
  }

  service_principals = {
    cloudwatch = {
      service            = "cloudwatch.amazonaws.com"
      actions            = ["kms:GenerateDataKey", "kms:Decrypt"]
      encryption_context = { "aws:sns:topicArn" = local.topic_arn }
    }
  }
}

module "inbox_events" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "inbox-events"
  kms_key_arn = module.kms.arn

  policy_statements = {
    CloudWatchAlarms = {
      actions            = ["SNS:Publish"]
      service_principals = ["cloudwatch.amazonaws.com"]
      conditions         = [{ test = "StringEquals", variable = "aws:SourceAccount", values = [local.account_id] }]
    }
  }
}

module "relay_login" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/secrets-manager?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "inbox-relay-login"
  kms_key_arn = module.kms.arn

  policy_statements = {
    MailManagerReads = {
      actions    = ["secretsmanager:DescribeSecret", "secretsmanager:GetSecretValue"]
      principals = [{ type = "Service", identifiers = ["ses.amazonaws.com"] }]
      conditions = [
        { test = "StringEquals", variable = "aws:SourceAccount", values = [local.account_id] },
        { test = "ArnLike", variable = "aws:SourceArn", values = ["${local.name_arn}:mailmanager-smtp-relay/*"] },
      ]
    }
  }
}

module "domain" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/ses/sending?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "inbox"
  identity    = local.domain
}

module "inbox" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/ses/receiving?ref=<version>"

  application         = "shop"
  environment         = "prod"
  name                = "inbox"
  tags                = { Team = "shop" }
  encryption          = "customer_key"
  kms_key_arn         = module.kms.arn
  allowed_recipients  = ["@${local.domain}"]
  allowed_sources     = ["0.0.0.0/0", "::/0"]
  blocked_sources     = ["198.51.100.0/24"]
  blocked_recipients  = ["old@${local.domain}"]
  max_message_size_mb = 25

  address_lists = {
    customers  = {}
    left-staff = { recipients = "blocked" }
  }

  tls     = "1.2"
  fips    = false
  enabled = true

  connection = {
    type    = "open"
    ip_type = "dual_stack"
  }

  archive = {
    retention = "ONE_YEAR"
  }

  relays = merge(
    {
      workspace = { server = "aspmx.l.google.com" }
    },
    var.relay_login_is_stored ? {
      gateway = {
        server = "smtp.gateway.example.net"
        port   = 587
        login  = { secret_arn = module.relay_login.arn }
      }
    } : {},
  )

  rules = [
    {
      name       = "refuse-forged"
      conditions = [{ property = "SPF", values = ["FAIL"] }, { property = "DKIM", values = ["FAIL"] }]
      unless     = [{ property = "SOURCE_IP", values = ["192.0.2.0/24"] }]

      actions = [
        { bounce = { sender = "postmaster@${local.domain}", reason = "SPF and DKIM failed" } },
        { drop = true },
      ]
    },
    {
      name       = "mark-customers"
      conditions = [{ property = "MAIL_FROM", operator = "IN_ADDRESS_LIST", values = ["customers"] }]
      actions    = [{ add_header = { name = "X-Customer", value = "yes" } }]
    },
    {
      name = "keep-everything"

      actions = [
        { add_header = { name = "X-Route", value = "shop-inbox" } },
        { archive = {}, on_failure = "drop" },
      ]
    },
    {
      name       = "orders"
      conditions = [{ property = "RECIPIENT", values = ["orders@${local.domain}"] }]

      actions = [
        {
          s3 = {
            bucket_arn       = "arn:aws:s3:::shop-prod-inbox"
            prefix           = "orders"
            encrypted_bucket = { kms_key_arn = module.kms.arn }
          }
          on_failure = "drop"
        },
        { sns = { topic_arn = module.inbox_events.arn, headers_only = true, encrypted_topic = { kms_key_arn = module.kms.arn } } },
        { lambda = { function_arn = "arn:aws:lambda:${local.region}:${local.account_id}:function:shop-prod-orders-inbox" } },
        { drop = true },
      ]
    },
    {
      name       = "forward-info"
      conditions = [{ property = "RECIPIENT", operator = "STARTS_WITH", values = ["info@"] }]

      actions = [
        { replace_recipients = ["office@${local.domain}"] },
        { relay = { to = "workspace", keep_mail_from = true } },
        { drop = true },
      ]
    },
    {
      name = "own-mail-to-partner"

      conditions = [
        { property = "RECIPIENT", values = ["partner@${local.domain}"] },
        { property = "FROM", operator = "ENDS_WITH", values = ["@${local.domain}"] },
      ]

      actions = [
        { replace_recipients = ["orders@partner.example.org"] },
        { send = { identity_arns = [module.domain.arn], configuration_set_arns = [module.domain.configuration_set_arn] } },
        { drop = true },
      ]
    },
    {
      name    = "mailboxes"
      actions = [{ relay = { to = var.relay_login_is_stored ? "gateway" : "workspace", keep_mail_from = true }, on_failure = "continue" }]
    },
  ]

  role                     = null
  managed_policy_arns      = ["arn:aws:iam::${local.account_id}:policy/email-extra"]
  permissions_boundary_arn = "arn:aws:iam::${local.account_id}:policy/boundary"

  mail_logs = {
    create            = true
    types             = ["messages", "policy", "rules"]
    retention_in_days = 14
  }

  alarms = {
    create        = true
    sns_topic_arn = module.inbox_events.arn
    disabled      = []
    thresholds    = { failed_actions = 5 }
  }
}

module "dns" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/route53/zone?ref=<version>"
  providers = { aws = aws, aws.us_east_1 = aws.us_east_1 }

  application   = "shop"
  environment   = "prod"
  name          = "inbox"
  type          = "public"
  domain_name   = "example.com"
  existing_zone = { id = "Z0123456789ABCDEFGHIJ" }

  records = merge([
    for use, records in { sending = module.domain.dns_records, receiving = module.inbox.dns_records } : {
      for key, record in records : "${use}-${key}" => {
        description = "Email, ${use}: ${key}"
        name        = record.name
        type        = record.type
        ttl         = record.ttl
        values      = record.records
      }
    }
  ]...)
}
