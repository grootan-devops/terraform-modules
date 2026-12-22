terraform {
  required_version = ">= 1.17.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.75.0"
    }
  }
}

# The default provider is the primary Region, where the primary key lives.
provider "aws" {
  region = "us-east-1"
}

# The replica is created in the Region of the aws.replica provider.
provider "aws" {
  alias  = "replica"
  region = "us-west-2"
}

module "orders_replica_key" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms-multi-region?ref=<version>"

  providers = {
    aws.replica = aws.replica
  }

  application     = "shop"
  environment     = "prod"
  name            = "orders"
  primary_key_arn = "arn:aws:kms:us-east-1:111122223333:key/mrk-0123456789abcdef0123456789abcdef"
}

output "replica_key_arn" {
  value = module.orders_replica_key.replica_key_arn
}
