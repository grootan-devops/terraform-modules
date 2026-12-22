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

# One boolean feature flag served by its default variation. No launch or
# experiment is created, so every user gets the default.
module "evidently" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/observability/cloudwatch/evidently?ref=<version>"

  application = "orders"
  environment = "dev"
  name        = "web"

  features = {
    new-checkout = {
      default_variation = "off"
      variations = {
        off = { bool_value = false }
        on  = { bool_value = true }
      }
    }
  }
}

output "project_arn" {
  value = module.evidently.arn
}
