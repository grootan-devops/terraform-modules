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
  description = "ARN of a symmetric customer managed KMS key in this account and Region (create it with security/kms). Its policy needs statements K1 to K3 from the module README."
  type        = string
}

# An HTTP API with the implicit $default stage (throttled, access-logged) and no routes yet, so every
# request gets 404. Add integrations and routes as in examples/complete.
module "api" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/api-gateway?ref=<version>"

  application = "shop"
  environment = "dev"
  name        = "orders"
  kms_key_arn = var.kms_key_arn
}

output "endpoint" {
  description = "Default endpoint of the HTTP API (https://<api-id>.execute-api.<region>.amazonaws.com)."
  value       = module.api.endpoint
}
