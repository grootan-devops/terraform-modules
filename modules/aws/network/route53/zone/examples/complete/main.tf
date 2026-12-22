terraform {
  required_version = ">= 1.9.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.75.0"
    }
  }
}

# The stack's Region. Private zones associate VPCs in this Region.
provider "aws" {
  region = "eu-west-1"
}

# Query log groups, DNSSEC signing keys and Route 53 metrics live in us-east-1.
provider "aws" {
  alias  = "us_east_1"
  region = "us-east-1"
}

variable "vpc_id" {
  description = "VPC (in the stack's Region, DNS support and DNS hostnames on) to associate with the private zone."
  type        = string
}

variable "alarm_topic_arn" {
  description = "SNS topic in us-east-1 that receives the DNSSEC alarms."
  type        = string
}

data "aws_caller_identity" "current" {}

locals {
  application = "orders"
  environment = "prod"
  domain_name = "example.com"
}

# Symmetric key for the query log group, with statement K1 from the module README. The us-east-1
# CloudWatch Logs resource policy that lets route53.amazonaws.com write to /aws/route53/* is owned
# by the account baseline and must exist before the first apply.
module "query_log_key" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  providers = {
    aws         = aws.us_east_1
    aws.replica = aws.us_east_1
  }

  application = local.application
  environment = local.environment
  name        = "dns-query-log"

  service_principals = {
    logs = {
      service = "logs.us-east-1.amazonaws.com"
      actions = [
        "kms:Encrypt",
        "kms:Decrypt",
        "kms:ReEncryptFrom",
        "kms:ReEncryptTo",
        "kms:GenerateDataKey",
        "kms:GenerateDataKeyWithoutPlaintext",
        "kms:DescribeKey",
      ]
      encryption_context = { "aws:logs:arn" = "arn:aws:logs:us-east-1:${data.aws_caller_identity.current.account_id}:log-group:/aws/route53/${local.domain_name}" }
    }
  }
}

# DNSSEC signing key with statements D1 and D2 from the module README (security/kms splits
# kms:CreateGrant into its own statement with kms:GrantIsForAWSResource = true).
module "dnssec_key" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  providers = {
    aws         = aws.us_east_1
    aws.replica = aws.us_east_1
  }

  application = local.application
  environment = local.environment
  name        = "dnssec-ksk"
  key_usage   = "SIGN_VERIFY"
  key_spec    = "ECC_NIST_P256"

  service_principals = {
    dnssec = {
      service         = "dnssec-route53.amazonaws.com"
      actions         = ["kms:DescribeKey", "kms:GetPublicKey", "kms:Sign", "kms:CreateGrant"]
      source_accounts = [data.aws_caller_identity.current.account_id]
      source_arns     = ["arn:aws:route53:::hostedzone/*"]
    }
  }
}

# Public zone: DNSSEC with one KSK, query logging kept 365 days, accelerated recovery and alarms.
module "public_zone" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/route53/zone?ref=<version>"

  providers = {
    aws           = aws
    aws.us_east_1 = aws.us_east_1
  }

  application = local.application
  environment = local.environment
  name        = "public-dns"
  kms_key_arn = module.query_log_key.arn
  tags        = { CostCentre = "platform" }

  zone = {
    domain_name = local.domain_name
    type        = "public"
    comment     = "Public zone for ${local.domain_name}"
    timeouts    = { create = "4h", update = "4h" }
  }

  dnssec = {
    create = true
    key_signing_keys = {
      ksk_2026 = { signing_key_arn = module.dnssec_key.arn }
    }
  }

  logging = { retention_in_days = 365 }
  ha      = { accelerated_recovery = true }
  alarms  = { create = true, sns_topic_arn = var.alarm_topic_arn }
}

# Private zone for the VPC. No DNSSEC, query logging or accelerated recovery (public-only features);
# the key is still required by the module.
module "private_zone" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/route53/zone?ref=<version>"

  providers = {
    aws           = aws
    aws.us_east_1 = aws.us_east_1
  }

  application = local.application
  environment = local.environment
  name        = "private-dns"
  kms_key_arn = module.query_log_key.arn

  zone = {
    domain_name = "internal.${local.domain_name}"
    type        = "private"
    vpc_ids     = { core = var.vpc_id }
  }
}

output "public_zone_id" {
  description = "Public hosted zone ID, for security/acm validation.zone_id."
  value       = module.public_zone.id
}

output "name_servers" {
  description = "Name servers to delegate example.com to."
  value       = module.public_zone.name_servers
}

output "dnssec_ds_records" {
  description = "DS records to publish at the registrar or parent zone."
  value       = module.public_zone.dnssec_ds_records
}

output "private_zone_id" {
  description = "Private hosted zone ID."
  value       = module.private_zone.id
}
