provider "aws" {}

variables {
  application           = "iamrole-sbx"
  environment           = "dev"
  name                  = "worker"
  force_detach_policies = true
  trusted_services      = ["ec2.amazonaws.com"]
}

run "defaults" {
  assert {
    condition     = startswith(output.unique_id, "AROA") && strcontains(output.arn, ":role/iamrole-sbx-dev-worker")
    error_message = "IAM must return the ID and ARN of the role."
  }
}

run "policies_and_instance_profile" {
  variables {
    create_instance_profile = true

    inline_policies = {
      read-tags = {
        statements = {
          ReadTags = {
            actions   = ["iam:ListRoleTags"]
            resources = ["*"]
            conditions = [
              { test = "Bool", variable = "aws:SecureTransport", values = ["true"] },
            ]
          }
        }
      }
    }

    managed_policies = {
      deny-users = {
        statements = {
          DenyUsers = { effect = "Deny", actions = ["iam:*User*"], resources = ["*"] }
        }
      }
    }

    managed_policy_arns = {
      session_manager = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
    }
  }

  assert {
    condition     = output.unique_id == run.defaults.unique_id
    error_message = "Adding policies must not replace the role."
  }

  assert {
    condition     = endswith(output.policy_arns["deny-users"], ":policy/iamrole-sbx-dev-worker-deny-users") && startswith(aws_iam_instance_profile.this[0].unique_id, "AIPA")
    error_message = "IAM must return the ARN of the created policy and the ID of the instance profile."
  }

  assert {
    condition     = length(aws_iam_role_policy_attachments_exclusive.this[0].policy_arns) == 2
    error_message = "The attachment guard must list both attached policies."
  }
}

run "setup_principal" {
  state_key = "principal"

  variables {
    name = "caller"
  }

  assert {
    condition     = output.arn != ""
    error_message = "The role used as a principal must exist."
  }
}

run "trust_policy" {
  variables {
    trusted_services = ["ec2.amazonaws.com", "pods.eks.amazonaws.com", "scheduler.amazonaws.com"]
    trust_conditions = {
      "scheduler.amazonaws.com" = { source_accounts = [split(":", run.setup_principal.arn)[4]] }
    }

    trusted_principals = {
      account = {
        account_ids = [split(":", run.setup_principal.arn)[4]]
        require_mfa = true
      }
      role = {
        arns        = [run.setup_principal.arn]
        external_id = "sandbox-1"
      }
    }

    trusted_oidc = {
      github = {
        provider_arn = "arn:aws:iam::${split(":", run.setup_principal.arn)[4]}:oidc-provider/token.actions.githubusercontent.com"
        subjects     = ["repo:my-org/my-repo:ref:refs/heads/main"]
      }
    }
  }

  assert {
    condition     = output.unique_id == run.defaults.unique_id && length(jsondecode(aws_iam_role.this.assume_role_policy).Statement) == 6
    error_message = "IAM must accept every kind of trust statement on the same role."
  }
}
