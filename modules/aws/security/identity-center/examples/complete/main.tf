terraform {
  required_version = ">= 1.17.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.75.0"
    }
  }
}

# The provider Region must be the IAM Identity Center home Region.
provider "aws" {
  region = "us-east-1"
}

locals {
  workload_account_id = "123456789012"
  platform_admins     = "9067e1b0c2-3f2504e0-4f89-11d3-9a0c-0305e82c3301"
  engineers           = "f81d4fae-7dec-11d0-a765-00a0c91e6bf6"
  finance             = "6ba7b810-9dad-11d1-80b4-00c04fd430c8"
}

module "identity_center" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/identity-center?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "workforce"

  # Pass the instance ARN to skip the lookup (for example when the stack runs from a pipeline role
  # that cannot call sso:ListInstances).
  instance_arn = "arn:aws:sso:::instance/ssoins-0123456789abcdef"

  tags = {
    DataClassification = "internal"
  }

  permission_sets = {
    AdministratorAccess = {
      description         = "Full administration. Assigned to the platform administrators group only."
      session_duration    = "PT1H"
      managed_policy_arns = ["arn:aws:iam::aws:policy/AdministratorAccess"]
    }

    Developer = {
      description               = "Day-to-day engineering access, bounded."
      session_duration          = "PT4H"
      managed_policy_arns       = ["arn:aws:iam::aws:policy/PowerUserAccess"]
      customer_managed_policies = [{ name = "developer-extras", path = "/teams/" }]
      permissions_boundary = {
        customer_managed_policy = { name = "developer-boundary", path = "/boundaries/" }
      }
      inline_policy = jsonencode({
        Version = "2012-10-17"
        Statement = [{
          Sid      = "ReadReleaseArtifacts"
          Effect   = "Allow"
          Action   = ["s3:GetObject"]
          Resource = "arn:aws:s3:::example-release-artifacts/*"
        }]
      })
      tags = { Team = "engineering" }
    }
  }

  # A permission set owned by another stack, assigned here by name.
  existing_permission_set_arns = {
    Billing = "arn:aws:sso:::permissionSet/ssoins-0123456789abcdef/ps-0123456789abcdef"
  }

  account_assignments = {
    platform-admins-workload = {
      permission_set_key = "AdministratorAccess"
      principal_type     = "GROUP"
      principal_id       = local.platform_admins
      account_id         = local.workload_account_id
    }
    engineers-developer-workload = {
      permission_set_key = "Developer"
      principal_type     = "GROUP"
      principal_id       = local.engineers
      account_id         = local.workload_account_id
    }
    finance-billing-workload = {
      permission_set_key = "Billing"
      principal_type     = "GROUP"
      principal_id       = local.finance
      account_id         = local.workload_account_id
    }
  }
}

output "permission_set_arns" {
  value = module.identity_center.permission_set_arns
}

output "account_assignment_ids" {
  value = module.identity_center.account_assignment_ids
}
