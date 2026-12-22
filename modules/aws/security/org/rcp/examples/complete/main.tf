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

# Run in the management account. Targets are placeholders.
module "rcp" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/org/rcp?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "data-perimeter"
  description = "Keeps S3 and KMS access inside the organization for workload accounts."

  tags = {
    CostCenter = "platform"
    Owner      = "platform-team"
  }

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
    AllowS3ReadFromOrganization = {
      effect    = "Allow"
      actions   = ["s3:GetObject", "s3:ListBucket"]
      resources = ["arn:aws:s3:::shop-prod-*", "arn:aws:s3:::shop-prod-*/*"]
      conditions = {
        StringEquals = {
          "aws:PrincipalOrgID" = "o-exampleorgid"
        }
      }
    }
  }
}

output "rcp_arn" {
  value = module.rcp.policy_arn
}
