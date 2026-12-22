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
  description = "Customer managed KMS key ARN from security/kms, with the README key policy statements."
  type        = string
}

module "appsync" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/appsync?ref=<version>"

  application = "shop"
  environment = "dev"
  name        = "orders"
  kms_key_arn = var.kms_key_arn

  schema = {
    definition = <<-EOT
      type Query {
        ping: String
      }

      schema {
        query: Query
      }
    EOT
  }
}

output "graphql_uri" {
  value = module.appsync.uris.GRAPHQL
}
