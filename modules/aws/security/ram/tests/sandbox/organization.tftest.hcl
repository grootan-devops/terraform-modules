# Sandbox test for the account-wide organization switch. Run only against a dedicated sandbox
# organization, with credentials for its management account:
#
#   terraform test -test-directory=tests/sandbox -filter=tests/sandbox/organization.tftest.hcl
#
# Checks (spec OQ-2 and OQ-8): enabling RAM sharing with AWS Organizations from the management
# account succeeds. Teardown destroys the resource; record whether the provider's delete turns
# organization sharing off, because that affects every share in the organization. To confirm the
# member-account failure (OQ-2), run the same file with member-account credentials and expect an
# apply error.

provider "aws" {}

variables {
  application = "sbx"
  environment = "dev"
  name        = "ram-org"
  organization = {
    enable_sharing = true
  }
}

run "enable_sharing" {
  assert {
    condition     = output.organization_sharing_enabled == true && length(aws_ram_sharing_with_organization.this) == 1
    error_message = "Organization sharing must be enabled."
  }

  assert {
    condition     = can(regex("^[0-9]{12}$", aws_ram_sharing_with_organization.this["enabled"].id))
    error_message = "The provider sets the ID to the management account ID."
  }
}
