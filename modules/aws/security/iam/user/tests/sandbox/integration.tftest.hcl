provider "aws" {}

variables {
  application   = "iamuser-sbx"
  environment   = "dev"
  name          = "tool"
  force_destroy = true
}

run "defaults" {
  assert {
    condition     = output.id == "iamuser-sbx-dev-tool" && startswith(aws_iam_user.this.unique_id, "AIDA")
    error_message = "IAM must return the name and ID of the user."
  }
}

run "setup_group" {
  state_key = "group"

  module {
    source = "../group"
  }

  variables {
    name = "team"
  }
}

run "group_policies_and_credentials" {
  variables {
    groups = [run.setup_group.id]

    inline_policies = {
      deny-iam = {
        statements = {
          DenyIam = { effect = "Deny", actions = ["iam:*"], resources = ["*"] }
        }
      }
    }

    service_credentials = {
      git     = { service_name = "codecommit.amazonaws.com", active = false }
      bedrock = { service_name = "bedrock.amazonaws.com", expires_in_days = 1, active = false }
    }
  }

  assert {
    condition     = output.arn == run.defaults.arn && aws_iam_user_group_membership.this[0].groups == toset([run.setup_group.id])
    error_message = "The same user must be in the group."
  }

  assert {
    condition     = alltrue([for credential in nonsensitive(output.service_credentials) : credential.username != null && credential.secret != null])
    error_message = "IAM must return a user name and a secret for both kinds of credential."
  }

  assert {
    condition     = length(aws_iam_user_policy_attachments_exclusive.this[0].policy_arns) == 0
    error_message = "The user must have no managed policy."
  }
}
