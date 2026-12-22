# Sandbox integration test. Applies to a real AWS account; never part of a plain `terraform test`.
#
#   terraform test -test-directory=tests/sandbox \
#     -var 'sandbox_group_id=<Identity Store group ID>' \
#     -var 'sandbox_account_id=<12-digit member account ID>'
#
# Credentials: the account that holds the IAM Identity Center instance (management account, or the
# delegated administrator), with the provider Region set to the instance's home Region.
# The group must exist in the identity source; the module creates no user or group.
#
# What this covers (spec section 10): instance lookup, assignment and provisioning, boundary
# attachment, session duration. After `apply_set_and_assignment`, check by hand that the role
# AWSReservedSSO_SandboxReadOnly_* exists in the target account with a 2-hour maximum session and
# the ReadOnlyAccess boundary (OQ-9). After `update_policies`, check that the role carries the added
# policy without a manual ProvisionPermissionSet call (OQ-9).

provider "aws" {}

variables {
  application = "sandbox"
  environment = "dev"
  name        = "idc-it"
}

run "apply_set_and_assignment" {
  command = apply

  variables {
    permission_sets = {
      SandboxReadOnly = {
        description          = "Sandbox integration test, read-only."
        session_duration     = "PT2H"
        managed_policy_arns  = ["arn:aws:iam::aws:policy/ReadOnlyAccess"]
        permissions_boundary = { managed_policy_arn = "arn:aws:iam::aws:policy/ReadOnlyAccess" }
      }
    }
    account_assignments = {
      sandbox-readers = {
        permission_set_key = "SandboxReadOnly"
        principal_type     = "GROUP"
        principal_id       = var.sandbox_group_id
        account_id         = var.sandbox_account_id
      }
    }
  }

  assert {
    condition     = can(regex("^d-[0-9a-f]{10}$", output.identity_store_id))
    error_message = "The lookup must return the instance's identity store ID."
  }

  assert {
    condition     = can(regex("^arn:aws[a-z-]*:sso:::permissionSet/", output.permission_set_arns["SandboxReadOnly"]))
    error_message = "The permission set must be created."
  }

  assert {
    condition     = contains(keys(output.account_assignment_ids), "sandbox-readers")
    error_message = "The assignment must be created."
  }
}

run "update_policies" {
  command = apply

  variables {
    permission_sets = {
      SandboxReadOnly = {
        description          = "Sandbox integration test, read-only."
        session_duration     = "PT2H"
        managed_policy_arns  = ["arn:aws:iam::aws:policy/ReadOnlyAccess", "arn:aws:iam::aws:policy/job-function/ViewOnlyAccess"]
        permissions_boundary = { managed_policy_arn = "arn:aws:iam::aws:policy/ReadOnlyAccess" }
      }
    }
    account_assignments = {
      sandbox-readers = {
        permission_set_key = "SandboxReadOnly"
        principal_type     = "GROUP"
        principal_id       = var.sandbox_group_id
        account_id         = var.sandbox_account_id
      }
    }
  }

  assert {
    condition     = output.permission_set_arns["SandboxReadOnly"] == run.apply_set_and_assignment.permission_set_arns["SandboxReadOnly"]
    error_message = "Adding a policy must update the set in place, not recreate it."
  }
}
