# Sandbox integration test. Applies to a real AWS account and Region.
# Run only in a sandbox account: terraform test -test-directory=tests/sandbox
# Set sandbox_instance_arn (an EC2 instance in the same account and Region) with -var before running.
#
# Open checks this test answers:
# - Configuration creation and its owner_account_id (spec section 10).
# - Association to an instance in the same account (OQ-7, OQ-9).
# - Hard limit with a count is accepted (OQ-5).
# - Rule names from the provider docs are accepted by AWS (OQ-6).
# - Replacement on counting type change (OQ-11): compare the plan of the last run with the first.

provider "aws" {}

variables {
  application          = "sbx"
  environment          = "dev"
  name                 = "licenses"
  sandbox_instance_arn = "REPLACE_WITH_INSTANCE_ARN"
}

run "configuration_with_rules_and_hard_limit" {
  command = apply

  variables {
    configurations = {
      sbx-sockets = {
        license_counting_type    = "Socket"
        license_count            = 2
        license_count_hard_limit = true
        license_rules            = ["#minimumSockets=1", "#maximumSockets=4", "#allowedTenancy=EC2-Default"]
      }
    }
  }

  assert {
    condition     = output.license_configuration_owner_account_ids["sbx-sockets"] != null
    error_message = "The configuration reports its owner account."
  }
}

run "association_to_instance" {
  command = apply

  variables {
    configurations = {
      sbx-sockets = {
        license_counting_type    = "Socket"
        license_count            = 2
        license_count_hard_limit = true
        license_rules            = ["#minimumSockets=1", "#maximumSockets=4", "#allowedTenancy=EC2-Default"]
      }
    }
    associations = {
      sbx-instance = {
        license_configuration_key = "sbx-sockets"
        resource_arn              = var.sandbox_instance_arn
      }
    }
  }

  assert {
    condition     = output.association_resource_arns["sbx-instance"] == var.sandbox_instance_arn
    error_message = "The association is created for the instance."
  }
}

run "counting_type_change_plan" {
  command = plan

  variables {
    configurations = {
      sbx-sockets = {
        license_counting_type = "Core"
        license_count         = 2
      }
    }
  }

  assert {
    condition     = length(output.license_configuration_arns) == 1
    error_message = "Inspect this plan for replace or update of sbx-sockets (OQ-11)."
  }
}
