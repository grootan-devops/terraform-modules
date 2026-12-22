# Mock-provider test of the sandbox helper: no AWS calls. Account 111122223333.

mock_provider "aws" {
  mock_data "aws_iam_role" {
    defaults = {
      assume_role_policy = "{\"Version\":\"2012-10-17\",\"Statement\":[{\"Effect\":\"Allow\",\"Principal\":{\"Service\":[\"rds.amazonaws.com\"]},\"Action\":\"sts:AssumeRole\"}]}"
    }
  }
}

run "decodes_trust_policy" {
  command = plan

  variables {
    role_name = "orders-dev-core-proxy"
  }

  assert {
    condition     = output.trust_policy.Statement[0].Principal.Service == ["rds.amazonaws.com"]
    error_message = "The helper returns the decoded trust policy."
  }
}
