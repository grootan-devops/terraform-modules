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

# Query log groups, DNSSEC signing keys and Route 53 metrics live in us-east-1.
provider "aws" {
  alias  = "us_east_1"
  region = "us-east-1"
}

variable "kms_key_arn" {
  description = "ARN of a customer managed symmetric key in us-east-1 whose policy lets logs.us-east-1.amazonaws.com use it for /aws/route53/example.com (statement K1 in the module README). The us-east-1 CloudWatch Logs resource policy for route53.amazonaws.com must already exist."
  type        = string
}

# Public zone with query logging on (the public default, 90 days). DNSSEC and alarms are off.
module "zone" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/route53/zone?ref=<version>"

  providers = {
    aws           = aws
    aws.us_east_1 = aws.us_east_1
  }

  application = "orders"
  environment = "dev"
  name        = "public-dns"
  kms_key_arn = var.kms_key_arn

  zone = {
    domain_name = "example.com"
    type        = "public"
  }
}

output "zone_id" {
  description = "Hosted zone ID."
  value       = module.zone.id
}

output "name_servers" {
  description = "Name servers to delegate example.com to."
  value       = module.zone.name_servers
}
