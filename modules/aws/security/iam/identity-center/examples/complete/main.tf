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

module "identity_center" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/identity-center?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "sso"
  tags        = { Team = "platform" }

  groups = {
    admins     = { description = "Run the platform." }
    developers = { description = "Build the products." }
  }

  users = {
    "jane@example.com" = {
      given_name  = "Jane"
      family_name = "Doe"
      title       = "Engineer"
      groups      = ["developers"]
    }

    sam = {
      given_name         = "Sam"
      middle_name        = "Lee"
      family_name        = "Carter"
      honorific_prefix   = "Dr."
      honorific_suffix   = "Jr."
      display_name       = "Sam Carter (Ops)"
      nickname           = "Sammy"
      email              = "sam@example.com"
      phone_number       = "+1 555 0100"
      title              = "Operations lead"
      user_type          = "Employee"
      locale             = "en-US"
      preferred_language = "en"
      timezone           = "America/New_York"
      profile_url        = "https://people.example.com/sam"
      groups             = ["admins", "developers"]

      address = {
        street_address = "1 Main Street"
        locality       = "Springfield"
        region         = "NY"
        postal_code    = "10001"
        country        = "US"
      }
    }
  }

  permission_sets = {
    Admin = {
      description         = "Full access. Short sessions."
      session_hours       = 1
      managed_policy_arns = ["arn:aws:iam::aws:policy/AdministratorAccess"]
    }

    Developer = {
      description               = "Daily work."
      session_hours             = 8
      relay_state               = "https://us-east-1.console.aws.amazon.com/ecs/v2/clusters"
      managed_policy_arns       = ["arn:aws:iam::aws:policy/ReadOnlyAccess"]
      customer_managed_policies = [{ name = "developer-extra", path = "/teams/" }]
      tags                      = { Owner = "platform" }

      statements = {
        RestartServices = {
          actions   = ["ecs:UpdateService"]
          resources = ["*"]
          conditions = [
            { test = "StringEquals", variable = "aws:ResourceTag/Department", values = ["$${aws:PrincipalTag/Department}"] },
          ]
        }
      }

      permissions_boundary = {
        customer_managed_policy = { name = "developer-boundary" }
      }
    }
  }

  accounts = {
    orders-dev  = "111122223333"
    orders-prod = "444455556666"
  }

  account_access = {
    admins = {
      groups          = ["admins"]
      permission_sets = ["Admin"]
      accounts        = ["orders-dev", "orders-prod"]
    }

    developers = {
      groups          = ["developers"]
      permission_sets = ["Developer"]
      accounts        = ["orders-dev"]
    }

    jane-in-production = {
      users           = ["jane@example.com"]
      permission_sets = ["Developer"]
      accounts        = ["orders-prod"]
    }
  }

  applications = {
    portal = {
      name                = "Internal portal"
      description         = "Our own portal."
      url                 = "https://portal.example.com"
      enabled             = true
      assignment_required = true
      groups              = ["developers"]
      access_scopes       = { "sso:account:access" = [] }
    }
  }

  trusted_token_issuers = {
    okta = {
      issuer_url               = "https://example.okta.com"
      claim                    = "email"
      identity_store_attribute = "emails.value"
    }
  }

  access_control_attributes = {
    Department = "enterprise.department"
  }

  additional_regions = ["eu-west-1"]
}
