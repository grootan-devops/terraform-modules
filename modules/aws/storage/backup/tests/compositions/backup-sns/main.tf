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
  description = "Customer managed key shared by the topic and the vault. The mock provider answers the inline key check of both modules."
  type        = string
  default     = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
}

# The topic lets the vault publish (publisher type backup, derived from the vault ARN), and the
# vault notifies the topic. The topic policy reads only the vault ARN and the notifications read
# only the topic ARN, so the two references do not form a cycle.
module "topic" {
  source = "../../../../../integration/sns"

  application = "shop"
  environment = "dev"
  name        = "backup-events"
  kms_key_arn = var.kms_key_arn

  publishers = {
    vault = module.backup.vault_arn
  }
}

module "backup" {
  source = "../../.."

  application = "shop"
  environment = "dev"
  name        = "orders"
  kms_key_arn = var.kms_key_arn

  notifications = {
    create    = true
    topic_arn = module.topic.arn
  }

  selections = {
    orders = {
      resources = ["arn:aws:dynamodb:us-east-1:111122223333:table/orders"]
    }
  }
}

output "topic_arn" {
  description = "ARN of the composed topic."
  value       = module.topic.arn
}

output "vault_arn" {
  description = "ARN of the composed vault."
  value       = module.backup.vault_arn
}

output "topic_kms_key_arn" {
  description = "Key that encrypts the topic, read back by the sns module."
  value       = module.topic.kms_key_arn
}

output "vault_kms_key_arn" {
  description = "Key that encrypts the vault, read back by the backup module."
  value       = module.backup.kms_key_arn
}
