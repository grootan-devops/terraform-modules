terraform {
  required_version = ">= 1.9.0"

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

provider "aws" {
  alias  = "replica"
  region = "us-west-2"
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  providers = {
    aws         = aws
    aws.replica = aws.replica
  }

  application = "orders"
  environment = "prod"
  name        = "data"
  description = "Encrypts order events and order records."

  tags = {
    Team = "payments"
  }

  deletion_window_in_days = 30
  multi_region            = true

  rotation = {
    period_in_days = 365
  }

  administrator_arns = ["arn:aws:iam::111122223333:role/kms-admin"]

  key_user_arns = {
    api    = "arn:aws:iam::111122223333:role/orders-api"
    worker = "arn:aws:iam::111122223333:role/orders-worker"
  }

  decrypt_only_arns = {
    reporting = "arn:aws:iam::111122223333:role/orders-reporting"
  }

  grant_user_arns = {
    batch = "arn:aws:iam::111122223333:role/orders-batch"
  }

  service_principals = {
    sns = {
      service         = "sns.amazonaws.com"
      actions         = ["kms:GenerateDataKey", "kms:Decrypt"]
      source_accounts = ["111122223333"]
      source_arns     = ["arn:aws:sns:us-east-1:111122223333:orders-events"]
    }
  }

  replica = {
    create                  = true
    deletion_window_in_days = 30
  }
}

output "key_arn" {
  description = "ARN of the primary key."
  value       = module.kms.arn
}

output "alias_name" {
  description = "Alias name of the key."
  value       = module.kms.name
}

output "replica_key_arn" {
  description = "ARN of the replica key in us-west-2."
  value       = module.kms.replica_arn
}
