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

variable "zone_id" {
  description = "ID of the public Route 53 hosted zone for example.com."
  type        = string
}

variable "alarm_topic_arn" {
  description = "SNS topic in eu-west-1 for the regional certificate's alarm."
  type        = string
}

variable "alarm_topic_arn_us_east_1" {
  description = "SNS topic in us-east-1 for the CloudFront certificate's alarm."
  type        = string
}

# Regional certificate for a load balancer. ECDSA P-256, apex plus wildcard (one shared validation
# record) and an API name. This instance owns the validation records.
module "certificate" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/acm?ref=<version>"

  application = "orders"
  environment = "prod"
  name        = "web"

  tags = { CostCentre = "platform" }

  certificate = {
    domain_name               = "example.com"
    subject_alternative_names = ["*.example.com", "api.example.com"]
    key_algorithm             = "EC_prime256v1"
  }

  validation = {
    zone_id = var.zone_id
    timeout = "2h"
  }

  alarms = {
    create        = true
    sns_topic_arn = var.alarm_topic_arn
    thresholds    = { days_to_expiry = 40 }
  }
}

# CloudFront certificate for the same names: a second instance in us-east-1. It writes no records,
# because the regional instance owns the same validation CNAMEs; its validation waits (up to the
# timeout) until those records resolve. No depends_on: it would defer the us-east-1 check to apply.
module "cloudfront_certificate" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/acm?ref=<version>"

  providers = {
    aws = aws.us_east_1
  }

  application = "orders"
  environment = "prod"
  name        = "cdn"

  tags = { CostCentre = "platform" }

  certificate = {
    domain_name               = "example.com"
    subject_alternative_names = ["*.example.com"]
    require_us_east_1         = true
  }

  validation = { create_dns_records = false }

  alarms = {
    create        = true
    sns_topic_arn = var.alarm_topic_arn_us_east_1
  }
}

output "certificate_arn" {
  description = "Regional certificate ARN, for network/alb."
  value       = module.certificate.arn
}

output "cloudfront_certificate_arn" {
  description = "us-east-1 certificate ARN, for network/cloudfront."
  value       = module.cloudfront_certificate.arn
}
