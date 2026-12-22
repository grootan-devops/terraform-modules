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

# Schema, static policies, a policy template and a template-linked policy.
# Verified Permissions has no customer managed key option; the store uses an AWS owned key.
module "authz" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/verified-permissions?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "authz"

  policy_store = {
    description         = "Authorization for the shop API"
    validation_mode     = "STRICT"
    deletion_protection = true
  }

  schema = {
    cedar_json = jsonencode({
      Shop = {
        entityTypes = {
          User = { shape = { type = "Record", attributes = {} } }
          Order = {
            shape = {
              type = "Record"
              attributes = {
                owner = { type = "Entity", name = "User" }
              }
            }
          }
        }
        actions = {
          view = {
            appliesTo = {
              principalTypes = ["User"]
              resourceTypes  = ["Order"]
            }
          }
        }
      }
    })
  }

  policies = {
    admins_view_all = {
      statement   = "permit(principal in Shop::Group::\"admins\", action == Shop::Action::\"view\", resource);"
      description = "Admins can view any order"
    }
  }

  policy_templates = {
    owner_view = {
      statement   = "permit(principal == ?principal, action == Shop::Action::\"view\", resource == ?resource);"
      description = "A principal can view a resource it is linked to"
    }
  }

  template_linked_policies = {
    alice_owner_view = {
      policy_template_key = "owner_view"
      principal           = { entity_type = "Shop::User", entity_id = "alice" }
      resource            = { entity_type = "Shop::Order", entity_id = "order-1" }
    }
  }

  tags = {
    Team = "payments"
  }
}

output "policy_store_arn" {
  value = module.authz.policy_store_arn
}
