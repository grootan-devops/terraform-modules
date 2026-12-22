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

# Dead-letter queue for the source queue shop-dev-orders. The key is the
# caller's customer managed key (security/kms at the root of the stack).
module "dlq" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/dlq?ref=<version>"

  application       = "shop"
  environment       = "dev"
  name              = "orders"
  kms_key_arn       = "arn:aws:kms:us-east-1:111122223333:key/0f9e8d7c-6b5a-4c3d-9e8f-7a6b5c4d3e2f"
  source_queue_arns = ["arn:aws:sqs:us-east-1:111122223333:shop-dev-orders"]
}

output "dlq_arn" {
  description = "Pass this to integration/sqs dead_letter_queue_arn for shop-dev-orders."
  value       = module.dlq.arn
}
