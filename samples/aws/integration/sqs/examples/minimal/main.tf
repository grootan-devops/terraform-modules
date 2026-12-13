# Minimal dev queue: three inputs. You get a source queue with long polling, a
# 7-day DLQ restricted to this queue, a dedicated rotating KMS key, TLS-only queue
# policies and two CloudWatch alarms (no notifications until alarms.sns_topic_arn
# is set). environment is a label only: set the prod values in your stack, not by a switch.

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
  # This sample module. A stack outside this repository uses the git source with the
  # released tag it pins (see the README usage examples).
  source = "../.."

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
