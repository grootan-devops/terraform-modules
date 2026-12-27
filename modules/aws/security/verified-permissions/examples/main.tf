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

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "authz"

  key_policy_statements = {
    policy-store = {
      principals = { Service = ["verifiedpermissions.amazonaws.com"] }
      actions = [
        "kms:Decrypt", "kms:DescribeKey", "kms:Encrypt", "kms:GenerateDataKeyWithoutPlaintext",
        "kms:ReEncryptFrom", "kms:ReEncryptTo",
      ]
      conditions = [
        { test = "StringEquals", variable = "aws:SourceAccount", values = ["111122223333"] },
        { test = "ArnLike", variable = "aws:SourceArn", values = ["arn:aws:verifiedpermissions::111122223333:policy-store/*"] },
      ]
    }
  }
}

module "authz" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/verified-permissions?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "authz"
  tags        = { Team = "shop" }

  description         = "Who may do what in the shop."
  validate_policies   = true
  deletion_protection = true
  encryption          = "customer_key"
  kms_key_arn         = module.kms.arn

  schema_json = jsonencode({
    Shop = {
      entityTypes = {
        User  = { memberOfTypes = ["Group"] }
        Group = {}
        Order = {
          shape = {
            type       = "Record"
            attributes = { owner = { type = "Entity", name = "User" } }
          }
        }
      }
      actions = {
        ViewOrder = {
          appliesTo = { principalTypes = ["User"], resourceTypes = ["Order"] }
        }
      }
    }
  })

  policies = {
    own-orders = {
      description = "Customers see their own orders."
      statement   = "permit(principal is Shop::User, action == Shop::Action::\"ViewOrder\", resource is Shop::Order) when { resource.owner == principal };"
    }

    support = {
      description = "Support sees every order."
      statement   = "permit(principal in Shop::Group::\"us-east-1_EXAMPLE|support\", action == Shop::Action::\"ViewOrder\", resource is Shop::Order);"
    }
  }

  policy_templates = {
    shared-order = {
      description = "One user may see one order of somebody else."
      statement   = "permit(principal == ?principal, action == Shop::Action::\"ViewOrder\", resource == ?resource);"

      grants = {
        jane-order-1 = {
          principal = { type = "Shop::User", id = "us-east-1_EXAMPLE|a1b2c3d4-5678-90ab-cdef-EXAMPLE11111" }
          resource  = { type = "Shop::Order", id = "1" }
        }
      }
    }
  }

  identity_source = {
    user_type = "Shop::User"

    cognito = {
      user_pool_arn = "arn:aws:cognito-idp:us-east-1:111122223333:userpool/us-east-1_EXAMPLE"
      client_ids    = ["1example23456789"]
      group_type    = "Shop::Group"
    }
  }
}

module "app_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = "shop"
  environment      = "prod"
  name             = "api"
  trusted_services = ["lambda.amazonaws.com"]

  inline_policies = {
    ask = {
      statements = {
        Ask = {
          actions   = ["verifiedpermissions:IsAuthorizedWithToken"]
          resources = [module.authz.arn]
        }

        ReadKey = {
          actions   = ["kms:Decrypt"]
          resources = [module.kms.arn]
        }
      }
    }
  }
}
