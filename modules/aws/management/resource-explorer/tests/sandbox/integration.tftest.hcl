# Sandbox integration test. Applies to a real AWS account and Region.
# Run only in a sandbox account: terraform test -test-directory=tests/sandbox
#
# Open checks this test answers:
# - Index creation and the value of id (OQ-8).
# - LOCAL to AGGREGATOR conversion in place or by replacement (OQ-11).
# - The default view rule per Region (OQ-7).
# - The second-aggregator rejection (OQ-3) needs a second Region: run the aggregator_index run in
#   another Region of the same account after this file and expect AWS to reject it.
# - Organization scope (OQ-4) needs the management or delegated administrator account: set
#   sandbox_organization_arn with -var and run in that account.

provider "aws" {}

variables {
  application              = "sbx"
  environment              = "dev"
  name                     = "search"
  sandbox_organization_arn = "REPLACE_WITH_ORGANIZATION_ARN"
}

run "local_index" {
  command = apply

  assert {
    condition     = output.index_type == "LOCAL" && output.index_arn != null
    error_message = "A LOCAL index is created."
  }
}

run "aggregator_index_with_default_view" {
  command = apply

  variables {
    index = { type = "AGGREGATOR" }
    views = { sbx-all = { default_view = true, included_properties = ["tags"] } }
  }

  assert {
    condition     = output.index_type == "AGGREGATOR" && output.index_arn == run.local_index.index_arn
    error_message = "The conversion keeps the index ARN when it is in place (OQ-11)."
  }

  assert {
    condition     = output.view_arns["sbx-all"] != null
    error_message = "The default view is created (OQ-7)."
  }
}

run "organization_scoped_view" {
  command = apply

  variables {
    index = { type = "AGGREGATOR" }
    views = {
      sbx-all = { default_view = true, included_properties = ["tags"] }
      sbx-org = { scope = var.sandbox_organization_arn }
    }
  }

  assert {
    condition     = output.view_arns["sbx-org"] != null
    error_message = "An organization-scoped view is created in the management or delegated administrator account (OQ-4)."
  }
}
