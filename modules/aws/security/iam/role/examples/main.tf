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

locals {
  account_id = data.aws_caller_identity.current.account_id
}

module "role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application = "orders"
  environment = "prod"
  name        = "worker"
  description = "Orders worker on EC2."
  tags        = { Team = "payments" }

  path                     = "/orders/"
  max_session_duration     = 7200
  permissions_boundary_arn = "arn:aws:iam::${local.account_id}:policy/workload-boundary"
  force_detach_policies    = false

  trusted_services = ["scheduler.amazonaws.com"]
  trust_conditions = {
    "scheduler.amazonaws.com" = {
      source_accounts = [local.account_id]
      source_arns     = ["arn:aws:scheduler:us-east-1:${local.account_id}:schedule-group/orders"]
    }
  }

  trusted_principals = {
    operators = {
      account_ids = [local.account_id]
      require_mfa = true
    }

    partner = {
      account_ids = ["444455556666"]
      third_party = true
      external_id = "orders-7f3a9c"
    }
  }

  trusted_oidc = {
    github = {
      provider_arn = "arn:aws:iam::${local.account_id}:oidc-provider/token.actions.githubusercontent.com"
      subjects     = ["repo:my-org/orders:ref:refs/heads/main"]
    }
  }

  trusted_saml = {
    okta = {
      provider_arn = "arn:aws:iam::${local.account_id}:saml-provider/okta"
    }
  }

  inline_policies = {
    consume-queue = {
      statements = {
        ConsumeQueue = {
          actions   = ["sqs:ReceiveMessage", "sqs:DeleteMessage", "sqs:GetQueueAttributes"]
          resources = ["arn:aws:sqs:us-east-1:${local.account_id}:orders"]
        }
      }
    }
  }

  managed_policies = {
    read-files = {
      description = "Read the files of the orders bucket."

      statements = {
        ReadFiles = {
          actions   = ["s3:GetObject"]
          resources = ["arn:aws:s3:::my-orders-bucket/*"]
          conditions = [
            { test = "StringEquals", variable = "aws:ResourceAccount", values = [local.account_id] },
          ]
        }

        DenyPlainHttp = {
          effect    = "Deny"
          actions   = ["s3:*"]
          resources = ["*"]
          conditions = [
            { test = "Bool", variable = "aws:SecureTransport", values = ["false"] },
          ]
        }
      }
    }
  }

  managed_policy_arns = ["arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"]

  create_instance_profile = true
}

module "fixed_name_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = "security"
  environment      = "prod"
  name             = "lake-manager"
  role_name        = "AmazonSecurityLakeMetaStoreManagerV2"
  path             = "/service-role/"
  trusted_services = ["lambda.amazonaws.com"]
}

output "role_arn" {
  description = "ARN of the role."
  value       = module.role.arn
}

output "instance_profile_name" {
  description = "Value for iam_instance_profile of an EC2 instance."
  value       = module.role.instance_profile_name
}
