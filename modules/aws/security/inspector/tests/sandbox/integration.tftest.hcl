# Sandbox integration test. Enables Amazon Inspector scanning (charged per resource scanned),
# designates a delegated administrator and associates a member account in a real organization.
# Run only in a sandbox organization, never in CI by default:
#
#   terraform test -test-directory=tests/sandbox \
#     -var 'sandbox_region=<region>' \
#     -var 'sandbox_management_role_arn=<role ARN in the organization management account>' \
#     -var 'sandbox_admin_account_id=<12-digit account that becomes the Inspector delegated administrator>' \
#     -var 'sandbox_member_account_id=<12-digit member account of the same organization>'
#
# The default provider runs as the delegated administrator account. The management provider
# assumes sandbox_management_role_arn. A plain `terraform test` reads only tests/*.tftest.hcl and
# never runs this file.
#
# Facts this file checks, from the spec (section 10 and open questions):
#   - The management account designates the delegated administrator (relationship status set).
#   - The delegated administrator enables scanning for itself (state "self"), then associates a
#     member, sets auto-enable and enables scanning for the member (default state). The provider
#     takes the calling account alone or member accounts only in one enabler.
#   - LAMBDA with LAMBDA_CODE is accepted by AWS when both are enabled together.
#   - A SUPPRESS filter with a reason is accepted (OQ-5: reason optional in AWS, required here).
#   - Setting enabler.create = false removes the enabler (OQ-9).
# Checked by hand after the run "disable_scanning", before teardown (OQ-8, OQ-9):
#   - `aws inspector2 batch-get-account-status --account-ids <admin> <member>` shows the scan types
#     disabled, and whether findings stop or are kept.
#   - Whether Inspector publishes a CloudWatch metric worth an alarm (none is known).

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
  application = "inspsbx"
  environment = "dev"
  name        = "itest"
}

run "designate_admin" {
  state_key = "management"

  providers = {
    aws = aws.management
  }

  variables {
    organization = { delegated_admin_account_id = var.sandbox_admin_account_id }
  }

  assert {
    condition     = output.delegated_admin_relationship_status != null
    error_message = "The delegated administrator must report a relationship status."
  }
}

run "admin_self_scanning" {
  state_key = "self"

  variables {
    enabler = {
      create         = true
      account_ids    = [var.sandbox_admin_account_id]
      resource_types = ["EC2", "ECR"]
    }
  }

  assert {
    condition     = output.enabled_resource_types[var.sandbox_admin_account_id] == toset(["EC2", "ECR"])
    error_message = "The administrator's own scanning must be enabled."
  }
}

run "admin_members_and_scanning" {
  variables {
    enabler = {
      create         = true
      account_ids    = [var.sandbox_member_account_id]
      resource_types = ["EC2", "ECR"]
    }
    organization = {
      auto_enable        = { ec2 = true, ecr = true }
      member_account_ids = [var.sandbox_member_account_id]
    }
    filters = {
      accepted-cve = {
        action   = "SUPPRESS"
        reason   = "Sandbox integration test."
        criteria = { vulnerability_id = [{ comparison = "EQUALS", value = "CVE-2024-0001" }] }
      }
    }
  }

  assert {
    condition     = output.id != null
    error_message = "The enabler must be created."
  }

  assert {
    condition     = contains(keys(output.member_relationship_status), var.sandbox_member_account_id)
    error_message = "The member association must be created."
  }

  assert {
    condition     = output.organization_max_account_limit_reached != null
    error_message = "The organization configuration must be readable."
  }

  assert {
    condition     = startswith(output.filter_arns["accepted-cve"], "arn:")
    error_message = "The SUPPRESS filter must be created."
  }
}

run "lambda_code_scanning" {
  state_key = "self"

  variables {
    enabler = {
      create         = true
      account_ids    = [var.sandbox_admin_account_id]
      resource_types = ["LAMBDA", "LAMBDA_CODE"]
    }
  }

  assert {
    condition     = output.enabled_resource_types[var.sandbox_admin_account_id] == toset(["LAMBDA", "LAMBDA_CODE"])
    error_message = "LAMBDA with LAMBDA_CODE must be enabled."
  }
}

run "disable_scanning" {
  variables {
    organization = {
      auto_enable        = { ec2 = true, ecr = true }
      member_account_ids = [var.sandbox_member_account_id]
    }
  }

  assert {
    condition     = output.id == null
    error_message = "enabler.create = false must remove the enabler."
  }
}
