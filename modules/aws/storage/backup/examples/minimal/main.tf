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

# A vault encrypted with the caller's key, the default daily plan (35-day retention), the
# service role, and one selection by resource ARN. Create the key with security/kms and add the
# key policy statements listed in the module README.
module "backup" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/backup?ref=<version>"

  application = "orders"
  environment = "dev"
  name        = "backup"
  kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/0a1b2c3d-4e5f-4a6b-8c7d-9e0f1a2b3c4d"

  selections = {
    orders_table = {
      resources = ["arn:aws:dynamodb:us-east-1:111122223333:table/orders"]
    }
  }
}

output "vault_arn" {
  value = module.backup.vault_arn
}
