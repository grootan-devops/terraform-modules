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

# The stack owns the public zone. Its ID is unknown until the zone is created, which the first run
# of the test uses to prove the record keys do not depend on it.
resource "aws_route53_zone" "public" {
  name = "example.com"
}

# Regional certificate (for example for an ALB). This instance owns the validation records.
module "regional" {
  source = "../../.."

  application = "orders"
  environment = "dev"
  name        = "web"

  certificate = {
    domain_name               = "example.com"
    subject_alternative_names = ["www.example.com"]
    key_algorithm             = "EC_prime256v1"
  }

  validation = { zone_id = aws_route53_zone.public.zone_id }
}

# CloudFront certificate for the same names in us-east-1. ACM gives the same validation CNAME for a
# name in every Region of an account, so this instance writes no records and validates against the
# records the regional instance owns.
module "cloudfront" {
  source = "../../.."

  providers = {
    aws = aws.us_east_1
  }

  application = "orders"
  environment = "dev"
  name        = "cdn"

  certificate = {
    domain_name               = "example.com"
    subject_alternative_names = ["www.example.com"]
    require_us_east_1         = true
  }

  validation = { create_dns_records = false }
}

output "regional" {
  description = "Regional instance outputs the composition checks."
  value = {
    arn                       = module.regional.arn
    name                      = module.regional.name
    domain_validation_options = module.regional.domain_validation_options
    validation_record_fqdns   = module.regional.validation_record_fqdns
  }
}

output "cloudfront" {
  description = "us-east-1 instance outputs the composition checks."
  value = {
    arn                       = module.cloudfront.arn
    name                      = module.cloudfront.name
    domain_validation_options = module.cloudfront.domain_validation_options
    validation_record_fqdns   = module.cloudfront.validation_record_fqdns
  }
}
