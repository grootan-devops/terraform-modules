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
  }

  assert {
    condition     = output.arn == run.defaults.arn && aws_iam_user_group_membership.this[0].groups == toset([run.setup_group.id])
    error_message = "The same user must be in the group."
  }
}
