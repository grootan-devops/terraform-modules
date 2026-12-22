mock_provider "aws" {}

variables {
  application = "shop"
  environment = "dev"
  name        = "authz"
}

run "verify_naming_and_defaults" {
  command = plan

  assert {
    condition     = aws_verifiedpermissions_policy_store.this.validation_settings[0].mode == "STRICT"
    error_message = "validation_mode must default to STRICT."
  }

  assert {
    condition     = aws_verifiedpermissions_policy_store.this.deletion_protection == "ENABLED"
    error_message = "deletion_protection must default to ENABLED."
  }

  assert {
    condition     = aws_verifiedpermissions_policy_store.this.tags["Name"] == "shop-dev-authz"
    error_message = "Name tag must render as <application>-<environment>-<name>."
  }

  assert {
    condition     = aws_verifiedpermissions_policy_store.this.tags["ManagedBy"] == "Terraform"
    error_message = "ManagedBy tag must be Terraform."
  }
}

run "verify_schema_and_policies" {
  command = plan

  variables {
    schema = {
      cedar_json = "{\"App\":{\"entityTypes\":{},\"actions\":{}}}"
    }
    policies = {
      allow_read = {
        statement   = "permit(principal, action, resource);"
        description = "Allow read"
      }
    }
    policy_templates = {
      owner = {
        statement = "permit(principal == ?principal, action, resource == ?resource);"
      }
    }
    template_linked_policies = {
      alice_owner = {
        policy_template_key = "owner"
        principal           = { entity_type = "App::User", entity_id = "alice" }
      }
    }
  }

  assert {
    condition     = length(aws_verifiedpermissions_schema.this) == 1
    error_message = "A schema must be created when schema is set."
  }

  assert {
    condition     = length(aws_verifiedpermissions_policy.static) == 1
    error_message = "One static policy must be created per policies entry."
  }

  assert {
    condition     = length(aws_verifiedpermissions_policy.template_linked) == 1
    error_message = "One template-linked policy must be created per template_linked_policies entry."
  }
}

run "verify_no_schema_by_default" {
  command = plan

  assert {
    condition     = length(aws_verifiedpermissions_schema.this) == 0
    error_message = "No schema must be created when schema is null."
  }
}

run "reject_invalid_environment" {
  command = plan

  variables {
    environment = "production"
  }

  expect_failures = [var.environment]
}

run "reject_invalid_validation_mode" {
  command = plan

  variables {
    policy_store = {
      validation_mode = "WARN"
    }
  }

  expect_failures = [var.policy_store]
}

run "reject_invalid_schema_json" {
  command = plan

  variables {
    schema = {
      cedar_json = "not json"
    }
  }

  expect_failures = [var.schema]
}

run "reject_empty_policy_statement" {
  command = plan

  variables {
    policies = {
      empty = {
        statement = "   "
      }
    }
  }

  expect_failures = [var.policies]
}

run "reject_entity_without_id" {
  command = plan

  variables {
    template_linked_policies = {
      bad = {
        policy_template_key = "owner"
        principal           = { entity_type = "App::User", entity_id = "" }
      }
    }
  }

  expect_failures = [var.template_linked_policies]
}
