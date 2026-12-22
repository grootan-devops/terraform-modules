# Sandbox organization test. Designates a Detective administrator for a real organization and
# turns on automatic enrollment of new accounts. Run only in a sandbox organization:
#
#   terraform test -test-directory=tests/sandbox -filter=tests/sandbox/organization.tftest.hcl \
#     -var 'sandbox_region=<region>' \
#     -var 'sandbox_management_role_arn=<role ARN in the organization management account>' \
#     -var 'sandbox_admin_account_id=<12-digit account that becomes the Detective administrator>'
#
# The default provider runs as the account in sandbox_admin_account_id.
#
# Facts this file checks (spec OQ-3):
#   - The management account designates the administrator.
#   - In the administrator, graph.create = true returns the organization graph that designation
#     created (CreateGraph returns the existing graph for the same administrator), and
#     auto_enable is accepted on it.
# Checked by hand before teardown: a new organization account becomes a member; existing accounts
# are not enabled by auto_enable.

provider "aws" {
  region = var.sandbox_region
}

provider "aws" {
  alias  = "management"
  region = var.sandbox_region

  assume_role {
    role_arn = var.sandbox_management_role_arn
  }
}

variables {
  application = "detsbx"
  environment = "dev"
  name        = "orgtest"
}

run "designate_admin" {
  state_key = "management"

  providers = {
    aws = aws.management
  }

  variables {
    organization = { admin_account_id = var.sandbox_admin_account_id }
  }

  assert {
    condition     = output.organization_admin_account_id == var.sandbox_admin_account_id
    error_message = "The administrator must be designated."
  }
}

run "admin_auto_enable" {
  variables {
    graph        = { create = true }
    organization = { auto_enable = true }
  }

  assert {
    condition     = output.organization_auto_enable == true
    error_message = "Auto-enable must be on for the organization graph."
  }
}
