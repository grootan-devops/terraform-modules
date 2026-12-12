# Minimal dev queue: three inputs. You get a source queue with long polling, a
# 14-day DLQ restricted to this queue, a dedicated rotating KMS key, TLS-only queue
# policies and two CloudWatch alarms (no notifications until alarms.sns_topic_arn
# is set). Promote by changing environment; prod then asks for an SNS topic.

terraform {
  required_version = ">= 1.9.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.0.0"
    }
  }
}

provider "aws" {
  region = "us-east-1"
}

module "orders_queue" {
  # Placeholder ref: replace with the released tag your stack pins.
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sqs?ref=aws/sqs/v1.0.0"

  application = "core"
  environment = "dev"
  name        = "orders"
}

output "queue_arn" {
  description = "Source queue ARN."
  value       = module.orders_queue.arn
}

output "queue_url" {
  description = "Source queue URL."
  value       = module.orders_queue.queue_url
}
