provider "aws" {}

variables {
  application = "avp-sbx"
  environment = "dev"
  name        = "authz"

  deletion_protection = false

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
}

run "aws_key" {
  variables {
    encryption = "aws_key"
  }

  assert {
    condition     = output.id != "" && output.arn == aws_verifiedpermissions_policy_store.this[0].arn
    error_message = "A store must work without a key, and the ARN must be the one of AWS."
  }
}

run "setup_kms" {
  state_key = "kms"

  module {
    source = "../kms"
  }

  variables {
    deletion_window_in_days = 7

    key_policy_statements = {
      policy-store = {
        principals = { Service = ["verifiedpermissions.amazonaws.com"] }
        actions = [
          "kms:Decrypt", "kms:DescribeKey", "kms:Encrypt", "kms:GenerateDataKeyWithoutPlaintext",
          "kms:ReEncryptFrom", "kms:ReEncryptTo",
        ]
        conditions = [
          { test = "StringEquals", variable = "aws:SourceAccount", values = [split(":", run.aws_key.arn)[4]] },
          { test = "ArnLike", variable = "aws:SourceArn", values = ["arn:aws:verifiedpermissions::${split(":", run.aws_key.arn)[4]}:policy-store/*"] },
        ]
      }
    }
  }
}

run "customer_key" {
  variables {
    kms_key_arn = run.setup_kms.arn

    policies = {
      own-orders = {
        statement = "permit(principal is Shop::User, action == Shop::Action::\"ViewOrder\", resource is Shop::Order) when { resource.owner == principal };"
      }
    }

    policy_templates = {
      shared-order = {
        statement = "permit(principal == ?principal, action == Shop::Action::\"ViewOrder\", resource == ?resource);"

        grants = {
          jane = {
            principal = { type = "Shop::User", id = "jane" }
            resource  = { type = "Shop::Order", id = "1" }
          }
        }
      }
    }
  }

  assert {
    condition     = output.arn == jsondecode(aws_cloudcontrolapi_resource.store[0].properties).Arn && jsondecode(aws_cloudcontrolapi_resource.store[0].properties).EncryptionState.KmsEncryptionState.Key == run.setup_kms.arn && output.policy_template_ids["shared-order"] != ""
    error_message = "AWS must encrypt the store with the key, and accept the schema, the policy, the template and the grant."
  }
}

run "update_in_place" {
  variables {
    kms_key_arn = run.setup_kms.arn
    description = "Changed"
    tags        = { Team = "sandbox" }

    policies = {
      own-orders = {
        statement = "permit(principal is Shop::User, action == Shop::Action::\"ViewOrder\", resource is Shop::Order) when { resource.owner == principal };"
      }
    }

    policy_templates = {
      shared-order = {
        statement = "permit(principal == ?principal, action == Shop::Action::\"ViewOrder\", resource == ?resource);"

        grants = {
          jane = {
            principal = { type = "Shop::User", id = "jane" }
            resource  = { type = "Shop::Order", id = "1" }
          }
        }
      }
    }
  }

  assert {
    condition     = output.id == run.customer_key.id && jsondecode(aws_cloudcontrolapi_resource.store[0].properties).Description == "Changed"
    error_message = "A new description must keep the store."
  }

  assert {
    condition     = { for tag in jsondecode(aws_cloudcontrolapi_resource.store[0].properties).Tags : tag.Key => tag.Value } == { Application = "avp-sbx", Environment = "dev", Name = "avp-sbx-dev-authz", ManagedBy = "Terraform", Team = "sandbox" }
    error_message = "AWS must have exactly the tags of the code."
  }

  assert {
    condition     = can(jsondecode(jsondecode(aws_cloudcontrolapi_resource.store[0].properties).Schema.CedarJson).Shop)
    error_message = "Changing the store must keep the schema."
  }
}
