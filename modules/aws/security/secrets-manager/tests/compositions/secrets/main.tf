terraform {
  required_version = ">= 1.11.0"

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

variable "secret_value" {
  description = "Secret value for the test. Ephemeral: never stored in plan or state."
  type        = string
  sensitive   = true
  ephemeral   = true
}

locals {
  application = "orders"
  environment = "dev"
}

module "reader_role" {
  source = "../../../../iam/role"

  application      = local.application
  environment      = local.environment
  name             = "api"
  trusted_services = ["lambda.amazonaws.com"]
}

# The reader gets kms:Decrypt on the key; the secret's resource policy gives it GetSecretValue.
module "kms" {
  source = "../../../../kms"

  providers = {
    aws         = aws
    aws.replica = aws
  }

  application = local.application
  environment = local.environment
  name        = "secrets"

  decrypt_only_arns = {
    api = module.reader_role.arn
  }
}

module "secret" {
  source = "../../.."

  application = local.application
  environment = local.environment
  name        = "db"
  kms_key_arn = module.kms.arn

  secret_string_wo         = var.secret_value
  secret_string_wo_version = 1

  reader_role_arns = {
    api = module.reader_role.arn
  }
}

output "kms_key_arn" {
  description = "Key created by security/kms."
  value       = module.kms.arn
}

output "reader_role_arn" {
  description = "Reader role created by security/iam/role."
  value       = module.reader_role.arn
}

output "secret" {
  description = "Secret module outputs the composition checks."
  value = {
    arn         = module.secret.arn
    name        = module.secret.name
    kms_key_arn = module.secret.kms_key_arn
    version_id  = module.secret.version_id
  }
}
