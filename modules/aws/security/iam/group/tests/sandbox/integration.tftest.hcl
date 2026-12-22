provider "aws" {}

variables {
  application = "iamgroup-sbx"
  environment = "dev"
  name        = "team"
}

run "defaults" {
  assert {
    condition     = output.id == "iamgroup-sbx-dev-team" && startswith(aws_iam_group.this.unique_id, "AGPA")
    error_message = "IAM must return the name and ID of the group."
  }
}

run "policies" {
  variables {
    inline_policies = {
      own-user = {
        statements = {
          ReadGroups = { actions = ["iam:ListGroups"], resources = ["*"] }
          DenyKeys   = { effect = "Deny", actions = ["iam:*AccessKey*"], resources = ["*"] }
        }
      }
    }

    managed_policy_arns = {
      security_audit = "arn:aws:iam::aws:policy/SecurityAudit"
    }
  }

  assert {
    condition     = output.arn == run.defaults.arn && length(aws_iam_group_policy_attachments_exclusive.this[0].policy_arns) == 1
    error_message = "IAM must accept both policies on the same group."
  }
}
