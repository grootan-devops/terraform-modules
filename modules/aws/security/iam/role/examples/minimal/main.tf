terraform {
  required_version = ">= 1.17.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.75.0"
    }
  }
}

module "role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = "orders"
  environment      = "dev"
  name             = "worker"
  trusted_services = ["lambda.amazonaws.com"]
}

output "role_arn" {
  description = "ARN of the role, to hand to the service that assumes it."
  value       = module.role.arn
}
