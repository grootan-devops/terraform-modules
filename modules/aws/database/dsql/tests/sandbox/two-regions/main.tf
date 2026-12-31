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

provider "aws" {
  alias  = "second"
  region = "us-east-2"
}

variable "witness_region" {
  description = "Third Region, for the witness."
  type        = string
  nullable    = false
}

variable "deletion_protection" {
  description = "Goes to both clusters."
  type        = bool
  nullable    = false
}

module "first" {
  source = "../../.."

  application         = "dsql-sbx"
  environment         = "dev"
  name                = "two"
  encryption          = "aws_key"
  deletion_protection = var.deletion_protection
  witness_region      = var.witness_region
  peer                = { arn = module.second.arn }
}

module "second" {
  source = "../../.."

  providers = { aws = aws.second }

  application         = "dsql-sbx"
  environment         = "dev"
  name                = "two"
  encryption          = "aws_key"
  deletion_protection = var.deletion_protection
  witness_region      = var.witness_region
  peer                = { arn = module.first.arn }
}

output "endpoints" {
  description = "Host names of both clusters."
  type        = list(string)
  value       = [module.first.endpoint, module.second.endpoint]
}

output "arns" {
  description = "ARNs of both clusters."
  type        = list(string)
  value       = [module.first.arn, module.second.arn]
}
