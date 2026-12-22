mock_provider "aws" {
  mock_resource "aws_organizations_policy" {
    defaults = {
      id  = "p-abcdefgh03"
      arn = "arn:aws:organizations::111122223333:policy/o-exampleorg/tag_policy/p-abcdefgh03"
    }
  }
}

variables {
  application = "shop"
  environment = "dev"
  name        = "environment-values"
  targets = {
    workloads = "ou-abcd-11111111"
  }
  tag_keys = {
    Environment = {
      allowed_values = ["dev", "staging", "prod"]
    }
  }
}

run "defaults" {
  command = plan

  assert {
    condition     = aws_organizations_policy.this.type == "TAG_POLICY"
    error_message = "The policy type must be TAG_POLICY."
  }

  assert {
    condition     = jsondecode(aws_organizations_policy.this.content).tags.Environment.tag_value["@@assign"] == tolist(["dev", "staging", "prod"])
    error_message = "tag_value must render the allowed values."
  }

  assert {
    condition     = !contains(keys(jsondecode(aws_organizations_policy.this.content).tags.Environment), "enforced_for")
    error_message = "enforced_for must be absent by default (report only, no blocking)."
  }
}

run "enforced_for_renders_when_set" {
  command = plan

  variables {
    tag_keys = {
      Environment = {
        allowed_values = ["prod"]
        enforced_for   = ["ec2:instance"]
      }
    }
  }

  assert {
    condition     = jsondecode(aws_organizations_policy.this.content).tags.Environment.enforced_for["@@assign"] == tolist(["ec2:instance"])
    error_message = "enforced_for must render when set."
  }
}

run "refuses_aws_prefix_key" {
  command = plan

  variables {
    tag_keys = {
      "aws:cloudformation:stack-name" = {}
    }
  }

  expect_failures = [var.tag_keys]
}

run "refuses_empty_allowed_values" {
  command = plan

  variables {
    tag_keys = {
      Environment = {
        allowed_values = []
      }
    }
  }

  expect_failures = [var.tag_keys]
}

run "refuses_bad_enforced_for" {
  command = plan

  variables {
    tag_keys = {
      Environment = {
        enforced_for = ["instance"]
      }
    }
  }

  expect_failures = [var.tag_keys]
}

run "refuses_no_keys" {
  command = plan

  variables {
    tag_keys = {}
  }

  expect_failures = [var.tag_keys]
}
