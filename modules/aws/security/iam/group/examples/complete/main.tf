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

data "aws_caller_identity" "current" {}

module "group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/group?ref=<version>"

  application = "orders"
  environment = "prod"
  name        = "support"
  path        = "/orders/"

  inline_policies = {
    read-exports = {
      statements = {
        ReadExports = {
          actions   = ["s3:GetObject"]
          resources = ["arn:aws:s3:::my-orders-exports/*"]
          conditions = [
            { test = "StringEquals", variable = "aws:ResourceAccount", values = [data.aws_caller_identity.current.account_id] },
          ]
        }

        DenyWithoutMfa = {
          effect    = "Deny"
          actions   = ["s3:*"]
          resources = ["*"]
          conditions = [
            { test = "BoolIfExists", variable = "aws:MultiFactorAuthPresent", values = ["false"] },
          ]
        }
      }
    }
  }

  managed_policy_arns = {
    cloudwatch_read = "arn:aws:iam::aws:policy/CloudWatchReadOnlyAccess"
  }

  remove_unlisted_inline_policies    = true
  keep_inline_policy_names           = ["security-scanner"]
  remove_unlisted_policy_attachments = true
  keep_policy_arns                   = ["arn:aws:iam::aws:policy/SecurityAudit"]
}

module "user" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/user?ref=<version>"

  application = "orders"
  environment = "prod"
  name        = "support-tool"
  groups      = [module.group.id]
}
