provider "aws" {}

variables {
  application = "sso-sbx"
  environment = "dev"
  name        = "test"
}

run "directory_and_permission_set" {
  variables {
    groups = { sso-sbx-group = { description = "Sandbox test." } }

    users = {
      "sso-sbx-user@example.com" = {
        given_name  = "Sandbox"
        family_name = "Test"
        groups      = ["sso-sbx-group"]
      }
    }

    permission_sets = {
      sso-sbx-set = {
        managed_policy_arns = ["arn:aws:iam::aws:policy/ReadOnlyAccess"]
        statements = {
          DenyIam = { effect = "Deny", actions = ["iam:*"], resources = ["*"] }
        }
        permissions_boundary = { managed_policy_arn = "arn:aws:iam::aws:policy/ReadOnlyAccess" }
      }
    }
  }

  assert {
    condition     = startswith(output.identity_store_id, "d-") && startswith(output.permission_set_arns["sso-sbx-set"], "arn:aws:sso:::permissionSet/")
    error_message = "AWS must return the identity store and the permission set."
  }

  assert {
    condition     = output.group_ids["sso-sbx-group"] != "" && length(aws_identitystore_group_membership.this) == 1
    error_message = "The user must be in the group."
  }
}

run "application" {
  variables {
    applications = {
      sso-sbx-app = {
        url           = "https://sso-sbx.example.com"
        access_scopes = { "sso:account:access" = [] }
      }
    }
  }

  assert {
    condition     = strcontains(output.application_arns["sso-sbx-app"], ":application/")
    error_message = "AWS must return the ARN of the application."
  }
}
