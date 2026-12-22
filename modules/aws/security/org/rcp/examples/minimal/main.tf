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

# Run in the management account. The OU ID is a placeholder.
module "rcp" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/org/rcp?ref=<version>"

  application = "shop"
  environment = "dev"
  name        = "tls-only"

  targets = {
    workloads = "ou-abcd-11111111"
  }

  statements = {
    DenyS3InsecureTransport = {
      actions   = ["s3:*"]
      resources = ["*"]
      conditions = {
        Bool = {
          "aws:SecureTransport" = "false"
        }
      }
    }
  }
}

output "rcp_arn" {
  value = module.rcp.policy_arn
}
