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

variable "zone_id" {
  description = "ID of the public Route 53 hosted zone for example.com."
  type        = string
}

# One DNS-validated RSA_2048 certificate for example.com; the validation record is written into the
# zone and the apply waits until the certificate is issued.
module "certificate" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/acm?ref=<version>"

  application = "orders"
  environment = "dev"
  name        = "web"
  certificate = { domain_name = "example.com" }
  validation  = { zone_id = var.zone_id }
}

output "certificate_arn" {
  description = "ARN of the issued certificate."
  value       = module.certificate.arn
}
