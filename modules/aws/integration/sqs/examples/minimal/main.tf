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

# The key comes from security/kms and the dead-letter queue from integration/dlq,
# both created at the root of the stack. Placeholder ARNs are shown here.
module "orders_queue" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sqs?ref=<version>"

  application           = "shop"
  environment           = "dev"
  name                  = "orders"
  kms_key_arn           = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
  dead_letter_queue_arn = "arn:aws:sqs:us-east-1:111122223333:shop-dev-orders-dlq"
}

output "queue_url" {
  value = module.orders_queue.url
}
