terraform {
  required_version = ">= 1.9.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.75.0"
    }
  }
}

variable "alarms" {
  description = "Alarm switch passed to both queue modules, so the test can compare their alarm keys."
  type = object({
    create        = optional(bool, false)
    sns_topic_arn = optional(string, null)
  })
  default  = {}
  nullable = false
}

# One key for the source queue and its dead-letter queue, as the sqs and dlq READMEs advise.
module "kms" {
  source = "../../../../../security/kms"

  providers = {
    aws         = aws
    aws.replica = aws
  }

  application = "shop"
  environment = "dev"
  name        = "orders"
}

# The DLQ allows the source queue, and the source queue redrives into the DLQ. Each module's
# outputs read only its queue, so the two references do not form a cycle.
module "dlq" {
  source = "../../../../dlq"

  application       = "shop"
  environment       = "dev"
  name              = "orders"
  kms_key_arn       = module.kms.arn
  source_queue_arns = [module.sqs.arn]

  alarms = {
    create        = var.alarms.create
    sns_topic_arn = var.alarms.sns_topic_arn
  }
}

module "sqs" {
  source = "../../.."

  application           = "shop"
  environment           = "dev"
  name                  = "orders"
  kms_key_arn           = module.kms.arn
  dead_letter_queue_arn = module.dlq.arn

  alarms = {
    create        = var.alarms.create
    sns_topic_arn = var.alarms.sns_topic_arn
  }
}

output "kms_key_arn" {
  description = "ARN of the composed key."
  value       = module.kms.arn
}

output "queue_kms_key_arn" {
  description = "Key that encrypts the source queue, read back by the sqs module."
  value       = module.sqs.kms_key_arn
}

output "dlq_kms_key_arn" {
  description = "Key that encrypts the dead-letter queue, read back by the dlq module."
  value       = module.dlq.kms_key_arn
}

output "queue_alarm_arns" {
  description = "Alarm key to ARN for the source queue."
  value       = module.sqs.alarm_arns
}

output "dlq_alarm_arns" {
  description = "Alarm key to ARN for the dead-letter queue."
  value       = module.dlq.alarm_arns
}

output "queue_arn" {
  description = "Source queue ARN, as the dlq module receives it in source_queue_arns."
  value       = module.sqs.arn
}

output "dlq_arn" {
  description = "Dead-letter queue ARN, as the sqs module receives it in dead_letter_queue_arn."
  value       = module.dlq.arn
}
