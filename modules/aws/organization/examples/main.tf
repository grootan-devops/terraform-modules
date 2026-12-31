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

module "organization" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/organization?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "org"
  tags        = { Team = "platform" }

  create_organization = true
  trusted_services    = ["sso.amazonaws.com", "cloudtrail.amazonaws.com", "backup.amazonaws.com", "guardduty.amazonaws.com"]

  organizational_units = [
    "security",
    "infrastructure",
    "workloads",
    "workloads/prod",
    "workloads/dev",
    "suspended",
  ]

  accounts = {
    audit       = { email = "aws-audit@example.com", ou = "security" }
    network     = { email = "aws-network@example.com", ou = "infrastructure" }
    orders-prod = { email = "aws-orders-prod@example.com", ou = "workloads/prod" }

    orders-dev = {
      email             = "aws-orders-dev@example.com"
      name              = "Orders Dev"
      ou                = "workloads/dev"
      role_name         = "OrganizationAccountAccessRole"
      billing_access    = false
      close_on_deletion = false
      tags              = { Team = "orders" }
    }
  }

  policies = {
    protect-organization = {
      description = "No account may leave, and only our Regions."
      ous         = ["infrastructure", "workloads"]

      statements = {
        DenyLeave = { actions = ["organizations:LeaveOrganization"] }

        DenyOtherRegions = {
          not_actions = ["iam:*", "organizations:*", "route53:*", "cloudfront:*", "support:*", "sts:*"]
          conditions = [
            { test = "StringNotEquals", variable = "aws:RequestedRegion", values = ["us-east-1", "eu-west-1"] },
          ]
        }
      }
    }

    block-suspended = {
      ous        = ["suspended"]
      statements = { DenyAll = { actions = ["*"] } }
    }

    s3-only-over-tls = {
      type     = "RESOURCE_CONTROL_POLICY"
      ous      = ["workloads/prod"]
      accounts = ["audit"]
      statements = {
        DenyPlainHttp = {
          actions    = ["s3:*"]
          conditions = [{ test = "BoolIfExists", variable = "aws:SecureTransport", values = ["false"] }]
        }
      }
    }

    tag-values = {
      type = "TAG_POLICY"
      root = true
      json = jsonencode({
        tags = {
          Environment = {
            tag_key   = { "@@assign" = "Environment" }
            tag_value = { "@@assign" = ["dev", "staging", "prod"] }
          }
        }
      })
    }

    no-ai-training = {
      type = "AISERVICES_OPT_OUT_POLICY"
      root = true
      json = jsonencode({ services = { default = { opt_out_policy = { "@@assign" = "optOut" } } } })
    }
  }

  additional_policy_types = ["BACKUP_POLICY"]

  delegated_administrators = {
    audit = ["config.amazonaws.com", "config-multiaccountsetup.amazonaws.com"]
  }

  root_access_features = ["RootCredentialsManagement", "RootSessions"]

  resource_policy_json = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid       = "ReadPolicies"
      Effect    = "Allow"
      Principal = { AWS = "arn:aws:iam::444455556666:root" }
      Action    = ["organizations:DescribePolicy", "organizations:ListPolicies"]
      Resource  = "*"
    }]
  })

  root_tags = { Owner = "platform" }

  management_account_settings = {
    account_alias               = { enabled = true, name = "my-company" }
    password_policy             = { minimum_length = 16 }
    sts_token_version           = "v2Token"
    outbound_federation_enabled = false
  }
}

output "account_ids" {
  description = "ID of each account."
  value       = module.organization.account_ids
}
