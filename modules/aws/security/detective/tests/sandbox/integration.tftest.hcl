# Sandbox integration test. Creates a real Detective behavior graph (ongoing cost after the free
# trial), invites a second account and accepts the invitation there. Deleting the graph at
# teardown deletes its data. Run only in sandbox accounts, never in CI by default:
#
#   terraform test -test-directory=tests/sandbox -filter=tests/sandbox/integration.tftest.hcl \
#     -var 'sandbox_region=<region>' \
#     -var 'sandbox_member_role_arn=<role ARN in the member account>' \
#     -var 'sandbox_member_account_id=<12-digit member account ID>' \
#     -var 'sandbox_member_email=<root user email of the member account>'
#
# The default provider runs as the graph's administrator account. A plain `terraform test` reads
# only tests/*.tftest.hcl and never runs this file. The organization runs are in
# organization.tftest.hcl, which needs an organization management account.
#
# Facts this file checks, from the spec (section 10 and open questions):
#   - The graph is created and its ARN matches the pattern used by V3 and V4 (OQ-5).
#   - The administrator invites a member without email, and the member accepts in its own
#     account in the same Region; the member status then reads ENABLED.
# Checked by hand before teardown (OQ-6): the console states the graph data retention, and that
# deleting the graph deletes its data.

provider "aws" {
  region = var.sandbox_region
}

provider "aws" {
  alias  = "member"
  region = var.sandbox_region

  assume_role {
    role_arn = var.sandbox_member_role_arn
  }
}

variables {
  application = "detsbx"
  environment = "dev"
  name        = "itest"
}

run "graph_and_member" {
  variables {
    graph = { create = true }
    members = {
      (var.sandbox_member_account_id) = {
        email_address              = var.sandbox_member_email
        disable_email_notification = true
      }
    }
  }

  assert {
    condition     = can(regex("^arn:aws[a-z-]{0,10}:detective:[a-z0-9-]{2,20}:[0-9]{12}:graph:[a-f0-9]{32}$", output.graph_arn))
    error_message = "The created graph ARN must match the pattern the module validates (OQ-5)."
  }

  assert {
    condition     = output.member_statuses[var.sandbox_member_account_id] != null
    error_message = "The member must be invited."
  }
}

run "accept_invitation" {
  state_key = "member"

  providers = {
    aws = aws.member
  }

  variables {
    invitation = {
      accept    = true
      graph_arn = run.graph_and_member.graph_arn
    }
  }

  assert {
    condition     = output.invitation_accepted
    error_message = "The member must accept the invitation."
  }
}

run "member_enabled" {
  variables {
    graph = { create = true }
    members = {
      (var.sandbox_member_account_id) = {
        email_address              = var.sandbox_member_email
        disable_email_notification = true
      }
    }
  }

  assert {
    condition     = output.member_statuses[var.sandbox_member_account_id] == "ENABLED"
    error_message = "The member status must read ENABLED after acceptance."
  }
}
