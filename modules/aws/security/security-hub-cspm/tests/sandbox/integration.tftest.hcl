# Sandbox integration test. Applies to a real AWS account; never part of a plain `terraform test`.
#
#   terraform test -test-directory=tests/sandbox \
#     -var 'sandbox_region=<provider Region>' \
#     -var 'sandbox_account_id=<12-digit account ID of the credentials>'
#
# Credentials: a sandbox account where Security Hub CSPM is NOT yet enabled in the provider Region
# (the account resource enables it, and destroy at the end disables it). AWS Config should be
# recording in that Region; controls that need it report no data otherwise (spec OQ-8).
#
# Covers (spec section 10): enable with default standards off; one standard subscription; one
# control adopted, disabled and restored (spec section 7 item 3: removing an override does not
# restore the control, so `restore_control` sets ENABLED explicitly before teardown).
# Central configuration needs a delegated administrator account: see tests/sandbox/central.
#
# Confirm the control ARN form against `aws securityhub describe-standards-controls` (spec OQ-1).

provider "aws" {}

variables {
  application = "sandbox"
  environment = "dev"
  name        = "cspm-it"
}

run "enable_and_subscribe" {
  command = apply

  variables {
    standards = ["arn:aws:securityhub:${var.sandbox_region}::standards/aws-foundational-security-best-practices/v/1.0.0"]
  }

  assert {
    condition     = output.id == var.sandbox_account_id
    error_message = "The account resource ID must be the AWS account ID."
  }

  assert {
    condition     = length(output.standards_subscription_arns) == 1
    error_message = "The standard must be subscribed."
  }
}

run "disable_control" {
  command = apply

  variables {
    standards = ["arn:aws:securityhub:${var.sandbox_region}::standards/aws-foundational-security-best-practices/v/1.0.0"]
    control_overrides = {
      "arn:aws:securityhub:${var.sandbox_region}:${var.sandbox_account_id}:control/aws-foundational-security-best-practices/v/1.0.0/IAM.6" = {
        control_status  = "DISABLED"
        disabled_reason = "Sandbox integration test."
      }
    }
  }

  assert {
    condition     = length(output.control_override_ids) == 1
    error_message = "The control must be adopted."
  }
}

run "restore_control" {
  command = apply

  variables {
    standards = ["arn:aws:securityhub:${var.sandbox_region}::standards/aws-foundational-security-best-practices/v/1.0.0"]
    control_overrides = {
      "arn:aws:securityhub:${var.sandbox_region}:${var.sandbox_account_id}:control/aws-foundational-security-best-practices/v/1.0.0/IAM.6" = {
        control_status = "ENABLED"
      }
    }
  }

  assert {
    condition     = length(output.control_override_ids) == 1
    error_message = "The control must be set back to ENABLED before its override is removed."
  }
}
