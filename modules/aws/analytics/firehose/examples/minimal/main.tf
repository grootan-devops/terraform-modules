terraform {
  required_version = ">= 1.17.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.75.0"
    }
  }
}

variable "kms_key_arn" {
  description = "ARN of the customer managed key from security/kms. Its key policy must hold the statements in the module README."
  type        = string
}

variable "bucket_arn" {
  description = "ARN of the destination S3 bucket (for example the arn output of storage/s3/standard)."
  type        = string
}

module "firehose" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/analytics/firehose?ref=<version>"

  application = "orders"
  environment = "dev"
  name        = "events"
  kms_key_arn = var.kms_key_arn

  destination = {
    extended_s3 = {
      s3 = { bucket_arn = var.bucket_arn }
    }
  }
}

output "stream_arn" {
  value = module.firehose.arn
}

output "producer_policy_json" {
  value = module.firehose.producer_policy_json
}
