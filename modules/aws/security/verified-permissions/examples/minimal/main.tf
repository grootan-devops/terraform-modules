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

module "authz" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/verified-permissions?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "authz"

  kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/1a2b3c4d-1a2b-4c3d-8e4f-1a2b3c4d5e6f"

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
      statement = "permit(principal is Shop::User, action == Shop::Action::\"ViewOrder\", resource is Shop::Order) when { resource.owner == principal };"
    }
  }
}
