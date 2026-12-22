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

module "log_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/observability/cloudwatch/log-group?ref=<version>"

  application    = "orders"
  environment    = "dev"
  name           = "api"
  log_group_name = "/aws/lambda/orders-dev-api"
  kms_key_arn    = var.kms_key_arn
}

output "log_group_arn" {
  value = module.log_group.arn
}
