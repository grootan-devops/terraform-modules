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

# The stream key. security/kms always needs aws.replica; without a replica, pass the default provider.
module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  providers = {
    aws         = aws
    aws.replica = aws
  }

  application = "orders"
  environment = "dev"
  name        = "events"
}

# On-demand stream, 24-hour retention, encrypted with the key above, alarms off.
module "kinesis" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/analytics/kinesis?ref=<version>"

  application = "orders"
  environment = "dev"
  name        = "events"
  kms_key_arn = module.kms.arn
}

output "stream_arn" {
  description = "ARN of the stream."
  value       = module.kinesis.arn
}
