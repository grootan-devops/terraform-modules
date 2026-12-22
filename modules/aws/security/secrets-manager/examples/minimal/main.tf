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
  region = "us-east-1"
}

variable "kms_key_arn" {
  description = "ARN of a customer managed symmetric key in this account (created with security/kms)."
  type        = string
}

# An empty secret: no value, no resource policy, no rotation, 30-day recovery window. The value is
# written later through secret_string_wo, or by the application that owns the credential.
module "secret" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/secrets-manager?ref=<version>"

  application = "orders"
  environment = "dev"
  name        = "db"
  kms_key_arn = var.kms_key_arn
}

output "secret_arn" {
  description = "Secret ARN. Grant secretsmanager:GetSecretValue on it in the consumer's role policy."
  value       = module.secret.arn
}
