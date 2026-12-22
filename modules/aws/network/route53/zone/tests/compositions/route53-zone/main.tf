terraform {
  required_version = ">= 1.9.0"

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

provider "aws" {
  alias  = "us_east_1"
  region = "us-east-1"
}

data "aws_caller_identity" "current" {}

locals {
  application = "orders"
  environment = "dev"
  domain_name = "example.com"

  # K1: the log key's encryption context names the exact query log group the zone module creates.
  query_log_group_arn = "arn:aws:logs:us-east-1:${data.aws_caller_identity.current.account_id}:log-group:/aws/route53/${local.domain_name}"
}

module "query_log_key" {
  source = "../../../../../../security/kms"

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
      encryption_context = { "aws:logs:arn" = local.query_log_group_arn }
    }
  }
}

# D1 and D2: security/kms splits kms:CreateGrant into its own statement with
# kms:GrantIsForAWSResource = true.
module "dnssec_key" {
  source = "../../../../../../security/kms"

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

module "vpc" {
  source = "../../../../../vpc"

  application = local.application
  environment = local.environment
  name        = "core"
  kms_key_arn = module.query_log_key.arn
  cidr_block  = "10.0.0.0/16"

  subnets = {
    private = { cidrs = ["10.0.16.0/20", "10.0.32.0/20", "10.0.48.0/20"] }
  }

  nat     = { mode = "none" }
  logging = { create = false }
}

module "public_zone" {
  source = "../../.."

  providers = {
    aws           = aws
    aws.us_east_1 = aws.us_east_1
  }

  application = local.application
  environment = local.environment
  name        = "public-dns"
  kms_key_arn = module.query_log_key.arn

  zone = {
    domain_name = local.domain_name
    type        = "public"
  }

  dnssec = {
    create = true
    key_signing_keys = {
      ksk_2026 = { signing_key_arn = module.dnssec_key.arn }
    }
  }
}

module "private_zone" {
  source = "../../.."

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
    vpc_ids     = { core = module.vpc.id }
  }
}

output "keys" {
  description = "Keys created by security/kms."
  value = {
    query_log = module.query_log_key.arn
    dnssec    = module.dnssec_key.arn
  }
}

output "query_log_group_arn_in_key_policy" {
  description = "Log group ARN the log key's policy names in its encryption context."
  value       = local.query_log_group_arn
}

output "vpc_id" {
  description = "VPC ID passed to the private zone."
  value       = module.vpc.id
}

output "public_zone" {
  description = "Public zone outputs the composition checks."
  value = {
    id                   = module.public_zone.id
    name                 = module.public_zone.name
    kms_key_arn          = module.public_zone.kms_key_arn
    name_servers         = module.public_zone.name_servers
    query_log_group_arn  = module.public_zone.query_log_group_arn
    query_log_group_name = module.public_zone.query_log_group_name
    dnssec               = module.public_zone.dnssec_signing_status
    ds_records           = module.public_zone.dnssec_ds_records
  }
}

output "private_zone" {
  description = "Private zone outputs the composition checks."
  value = {
    id                  = module.private_zone.id
    kms_key_arn         = module.private_zone.kms_key_arn
    query_log_group_arn = module.private_zone.query_log_group_arn
  }
}

# The public zone's id feeds security/acm's validation.zone_id; ACM writes its validation CNAMEs
# into the zone. The certificate is regional (default provider), so it needs no us-east-1 mapping.
module "certificate" {
  source = "../../../../../../security/acm"

  application = local.application
  environment = local.environment
  name        = "web"

  certificate = {
    domain_name               = local.domain_name
    subject_alternative_names = ["*.${local.domain_name}"]
  }

  validation = { zone_id = module.public_zone.id }
}

output "certificate" {
  description = "security/acm outputs the composition checks."
  value = {
    domain_name               = module.certificate.domain_name
    domain_validation_options = module.certificate.domain_validation_options
    validation_record_fqdns   = module.certificate.validation_record_fqdns
  }
}

# The name servers delegate the domain in the parent zone or at the registrar, so ACM's DNS
# validation records resolve publicly.
output "delegation" {
  description = "Values the parent zone or registrar needs from the public zone."
  value = {
    domain_name  = module.public_zone.name
    name_servers = module.public_zone.name_servers
  }
}
