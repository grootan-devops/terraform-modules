provider "aws" {}

variables {
  application          = "organization-sbx"
  environment          = "dev"
  name                 = "org"
  organizational_units = ["team", "team/dev"]
}

run "tree" {
  assert {
    condition     = startswith(output.id, "o-") && startswith(output.organizational_unit_ids["team/dev"], "ou-")
    error_message = "AWS must return the IDs of the organization and the nested OU."
  }
}

run "policies" {
  variables {
    root_tags = { Sandbox = "yes" }

    policies = {
      deny-leave = {
        ous = ["team"]
        statements = {
          DenyLeave = { actions = ["organizations:LeaveOrganization"] }
          Regions = {
            not_actions = ["iam:*"]
            conditions  = [{ test = "StringNotEquals", variable = "aws:RequestedRegion", values = ["us-east-1"] }]
          }
        }
      }

      s3-tls = {
        type = "RESOURCE_CONTROL_POLICY"
        ous  = ["team/dev"]
        statements = {
          DenyPlainHttp = {
            actions    = ["s3:*"]
            conditions = [{ test = "BoolIfExists", variable = "aws:SecureTransport", values = ["false"] }]
          }
        }
      }

      tag-values = {
        type = "TAG_POLICY"
        root = true
        json = "{\"tags\":{\"Environment\":{\"tag_key\":{\"@@assign\":\"Environment\"}}}}"
      }
    }
  }

  assert {
    condition     = output.id == run.tree.id && alltrue([for policy in aws_organizations_policy.this : startswith(policy.id, "p-")])
    error_message = "AWS must accept every policy in the same organization."
  }

  assert {
    condition     = length(aws_organizations_policy_attachment.this) == 3
    error_message = "Each policy must be attached to its target."
  }
}

run "root_access" {
  variables {
    root_access_features = ["RootCredentialsManagement", "RootSessions"]
  }

  assert {
    condition     = aws_iam_organizations_features.this[0].id == output.id
    error_message = "Central root access must be on for this organization."
  }
}
