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

# Third-party access: a vendor account assumes the role with an external ID,
# MFA is required, and a permissions boundary and an inline policy apply.
module "vendor_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/cross-account-role?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "vendor-support"

  tags = {
    Owner = "platform-team"
  }

  trust = {
    account_ids = ["555566667777"]
    external_id = "vendor-support-7f3c9a1e"
    third_party = true
    require_mfa = true
  }

  max_session_duration     = 3600
  path                     = "/vendor/"
  managed_policy_arns      = ["arn:aws:iam::aws:policy/ReadOnlyAccess"]
  permissions_boundary_arn = "arn:aws:iam::111122223333:policy/platform-boundary"

  inline_policies = {
    support-logs = jsonencode({
      Version = "2012-10-17"
      Statement = [{
        Effect   = "Allow"
        Action   = ["logs:GetLogEvents", "logs:FilterLogEvents"]
        Resource = "arn:aws:logs:us-east-1:111122223333:log-group:/platform/prod/*"
      }]
    })
  }
}

output "role_arn" {
  value = module.vendor_role.arn
}
