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

module "inbox" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/ses/receiving?ref=<version>"

  application        = "shop"
  environment        = "dev"
  name               = "inbox"
  kms_key_arn        = "arn:aws:kms:us-east-1:111122223333:key/1a2b3c4d-1a2b-4c3d-8e4f-1a2b3c4d5e6f"
  allowed_recipients = ["@dev.example.com"]

  rules = [
    {
      name    = "store"
      actions = [{ s3 = { bucket_arn = "arn:aws:s3:::shop-dev-inbox" } }]
    },
  ]
}

output "dns_records" {
  description = "Create the MX record last. From then on mail arrives here."
  value       = module.inbox.dns_records
}
