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

variable "evaluation_log_group" {
  description = "Log group that holds evaluation events. Create it with observability/cloudwatch/log-group so it is encrypted with the caller's customer managed key."
  type        = string
}

module "evidently" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/observability/cloudwatch/evidently?ref=<version>"

  application = "orders"
  environment = "prod"
  name        = "web"
  description = "Storefront feature flags"

  tags = {
    Owner = "storefront"
  }

  data_delivery = {
    cloudwatch_logs_log_group = var.evaluation_log_group
  }

  features = {
    new-checkout = {
      description         = "Single-page checkout"
      default_variation   = "off"
      evaluation_strategy = "ALL_RULES"
      entity_overrides = {
        "qa-account-1" = "on"
      }
      variations = {
        off = { bool_value = false }
        on  = { bool_value = true }
      }
    }
    cart-discount-percent = {
      default_variation = "ten"
      variations = {
        ten     = { long_value = 10 }
        fifteen = { long_value = 15 }
      }
    }
  }

  segments = {
    internal-users = {
      description = "Staff accounts"
      pattern     = jsonencode({ account = ["111122223333"] })
    }
  }
}

output "project_arn" {
  value = module.evidently.arn
}

output "feature_arns" {
  value = module.evidently.feature_arns
}
