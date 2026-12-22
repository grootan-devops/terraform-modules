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
  region = "eu-west-1"
}

# Enables Detective in eu-west-1 for the calling account by creating its behavior graph. A graph
# has ongoing cost after the free trial, and deleting it deletes its data.
module "detective" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/detective?ref=<version>"

  application = "security"
  environment = "dev"
  name        = "detective"
  graph       = { create = true }
}

output "graph_arn" {
  description = "ARN of the behavior graph."
  value       = module.detective.graph_arn
}
