terraform {
  required_version = ">= 1.9.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.75.0"
    }
  }
}

# One key for the bucket, the queue and its dead-letter queue. S3 needs kms:GenerateDataKey and
# kms:Decrypt on the queue key to deliver notifications to an encrypted queue.
module "kms" {
  source = "../../../../../security/kms"

  providers = {
    aws         = aws
    aws.replica = aws
  }

  application = "shop"
  environment = "dev"
  name        = "uploads"

  service_principals = {
    s3 = {
      service         = "s3.amazonaws.com"
      actions         = ["kms:GenerateDataKey", "kms:Decrypt"]
      source_accounts = ["111122223333"]
    }
  }
}

# The bucket sends ObjectCreated events to the queue. Its outputs read only the bucket, so the
# queue can take module.s3.arn as a producer without a dependency cycle.
module "s3" {
  source = "../../.."

  application = "shop"
  environment = "dev"
  name        = "uploads"
  kms_key_arn = module.kms.arn

  notifications = {
    create = true
    queues = {
      uploads = {
        arn    = module.sqs.arn
        events = ["s3:ObjectCreated:*"]
      }
    }
  }
}

module "dlq" {
  source = "../../../../../integration/dlq"

  application       = "shop"
  environment       = "dev"
  name              = "uploads"
  kms_key_arn       = module.kms.arn
  source_queue_arns = [module.sqs.arn]
}

# The bucket is an S3 producer: the queue policy gets one sqs:SendMessage statement for
# s3.amazonaws.com scoped to this bucket ARN and the caller's account.
module "sqs" {
  source = "../../../../../integration/sqs"

  application           = "shop"
  environment           = "dev"
  name                  = "uploads"
  kms_key_arn           = module.kms.arn
  dead_letter_queue_arn = module.dlq.arn

  producers = {
    uploads = module.s3.arn
  }
}

output "kms_key_arn" {
  description = "ARN of the composed key."
  value       = module.kms.arn
}

output "bucket_arn" {
  description = "Bucket ARN, as the queue module receives it in producers."
  value       = module.s3.arn
}

output "bucket_kms_key_arn" {
  description = "Key that encrypts the bucket, read back by the s3 module."
  value       = module.s3.kms_key_arn
}

output "queue_arn" {
  description = "Queue ARN, as the bucket module receives it in notifications."
  value       = module.sqs.arn
}

output "queue_kms_key_arn" {
  description = "Key that encrypts the queue, read back by the sqs module."
  value       = module.sqs.kms_key_arn
}
