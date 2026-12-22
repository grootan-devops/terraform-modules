# Sandbox central configuration test. Applies to a real AWS Organization; never part of a plain
# `terraform test`.
#
#   terraform test -test-directory=tests/sandbox/central \
#     -var 'sandbox_region=<home Region>' \
#     -var 'sandbox_ou_id=<ou-... of a sandbox OU>'
#
# Credentials: the Security Hub CSPM delegated administrator account (not the management account,
# spec V11 and OQ-3), in the home Region. The management account must already have designated it
# (organization.delegated_admin_account_id in the management account's module instance).
#
# Covers (spec section 10): central configuration, the finding aggregator, one enabled
# configuration policy and its association to an OU. Teardown removes the association and policy,
# then returns the organization to LOCAL configuration by destroying the configuration resource.

provider "aws" {}

variables {
  application = "sandbox"
  environment = "dev"
  name        = "cspm-central-it"
}

run "central_configuration" {
  command = apply

  variables {
    standards = ["arn:aws:securityhub:${var.sandbox_region}::standards/aws-foundational-security-best-practices/v/1.0.0"]
    organization = {
      configuration      = { configuration_type = "CENTRAL" }
      finding_aggregator = { linking_mode = "SPECIFIED_REGIONS", specified_regions = ["us-west-2"] }
      configuration_policies = {
        sandbox-baseline = {
          description                  = "Sandbox integration test."
          service_enabled              = true
          enabled_standard_arns        = ["arn:aws:securityhub:${var.sandbox_region}::standards/aws-foundational-security-best-practices/v/1.0.0"]
          disabled_control_identifiers = []
        }
      }
      policy_associations = {
        (var.sandbox_ou_id) = "sandbox-baseline"
      }
    }
  }

  assert {
    condition     = output.organization_configuration_type == "CENTRAL" && output.finding_aggregator_arn != null
    error_message = "Central configuration and the aggregator must be in place."
  }

  assert {
    condition     = can(regex("^[0-9a-f-]{36}$", output.configuration_policy_ids["sandbox-baseline"]))
    error_message = "The configuration policy must have a UUID."
  }
}
