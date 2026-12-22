mock_provider "aws" {
  mock_resource "aws_organizations_policy" {
    defaults = {
      id  = "p-abcdefgh01"
      arn = "arn:aws:organizations::111122223333:policy/o-exampleorg/service_control_policy/p-abcdefgh01"
    }
  }
}

variables {
  application = "shop"
  environment = "dev"
  name        = "log-protection"
  targets = {
    workloads = "ou-abcd-11111111"
  }
  statements = {
    DenyFlowLogDeletion = {
      actions = ["ec2:DeleteFlowLogs"]
    }
  }
}

run "defaults" {
  command = plan

  assert {
    condition     = aws_organizations_policy.this.name == "shop-dev-log-protection"
    error_message = "The policy name must be <application>-<environment>-<name>."
  }

  assert {
    condition     = aws_organizations_policy.this.type == "SERVICE_CONTROL_POLICY"
    error_message = "The policy type must be SERVICE_CONTROL_POLICY."
  }

  assert {
    condition     = length(aws_organizations_policy_attachment.this) == 1
    error_message = "One attachment is expected for one target."
  }

  assert {
    condition     = aws_organizations_policy_attachment.this["workloads"].target_id == "ou-abcd-11111111"
    error_message = "The attachment must be keyed by target name."
  }

  assert {
    condition     = jsondecode(aws_organizations_policy.this.content).Statement[0].Resource == tolist(["*"])
    error_message = "A statement without resources must render Resource [\"*\"]."
  }

  assert {
    condition     = aws_organizations_policy.this.tags["ManagedBy"] == "Terraform"
    error_message = "ManagedBy must be Terraform."
  }
}

run "no_targets_no_attachments" {
  command = plan

  variables {
    targets = {}
  }

  assert {
    condition     = length(aws_organizations_policy_attachment.this) == 0
    error_message = "With no targets there must be no attachments (no implicit root attach)."
  }
}

run "refuses_allow_star_star" {
  command = plan

  variables {
    statements = {
      AllowEverything = {
        effect    = "Allow"
        actions   = ["*"]
        resources = ["*"]
      }
    }
  }

  expect_failures = [var.statements]
}

run "refuses_actions_and_not_actions" {
  command = plan

  variables {
    statements = {
      Both = {
        actions     = ["ec2:DeleteFlowLogs"]
        not_actions = ["iam:*"]
      }
    }
  }

  expect_failures = [var.statements]
}

run "refuses_bad_target" {
  command = plan

  variables {
    targets = {
      bad = "not-an-id"
    }
  }

  expect_failures = [var.targets]
}

run "refuses_empty_statements" {
  command = plan

  variables {
    statements = {}
  }

  expect_failures = [var.statements]
}
