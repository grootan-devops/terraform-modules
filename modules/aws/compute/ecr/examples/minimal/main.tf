terraform {
  required_version = ">= 1.17.0"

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

variable "kms_key_arn" {
  description = "ARN of a customer managed symmetric key in us-east-1, in this account, whose policy lets the role that applies Terraform create grants (see the module README)."
  type        = string
}

# Immutable tags, scan on push, the caller's key, untagged images expire after 14 days, no
# repository policy (same-account roles get access through pull_policy_json or push_policy_json).
module "ecr" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/compute/ecr?ref=<version>"

  application = "orders"
  environment = "dev"
  name        = "api"
  kms_key_arn = var.kms_key_arn
}

output "repository_url" {
  description = "Image reference prefix for docker push and pull."
  value       = module.ecr.repository_url
}

output "pull_policy_json" {
  description = "Identity policy to attach to roles that pull images."
  value       = module.ecr.pull_policy_json
}
