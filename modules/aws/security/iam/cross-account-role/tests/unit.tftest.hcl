mock_provider "aws" {
  mock_resource "aws_iam_role" {
    defaults = {
      arn  = "arn:aws:iam::111122223333:role/platform-prod-auditor"
      name = "platform-prod-auditor"
      id   = "platform-prod-auditor"
    }
  }

  mock_data "aws_partition" {
    defaults = {
      partition = "aws"
    }
  }
}

variables {
  application = "platform"
  environment = "prod"
  name        = "auditor"
  trust = {
    account_ids = ["111122223333"]
  }
}

run "account_trust_defaults" {
  command = apply

  assert {
    condition     = aws_iam_role.this.name == "platform-prod-auditor"
    error_message = "The role name must be <application>-<environment>-<name>."
  }

  assert {
    condition     = aws_iam_role.this.max_session_duration == 3600
    error_message = "The default max session duration is 3600 seconds."
  }

  assert {
    condition     = strcontains(aws_iam_role.this.assume_role_policy, "arn:aws:iam::111122223333:root") && !strcontains(aws_iam_role.this.assume_role_policy, "PrincipalOrgID") && !strcontains(aws_iam_role.this.assume_role_policy, "sts:ExternalId")
    error_message = "Account trust must name the account root with no org or external ID condition."
  }

  assert {
    condition     = aws_iam_role.this.tags.ManagedBy == "Terraform" && aws_iam_role.this.tags.Name == "platform-prod-auditor"
    error_message = "The role must carry the mandatory tags."
  }
}

run "org_trust_with_condition" {
  command = apply

  variables {
    trust = {
      org_id = "o-a1b2c3d4e5"
    }
  }

  assert {
    condition     = strcontains(aws_iam_role.this.assume_role_policy, "aws:PrincipalOrgID") && strcontains(aws_iam_role.this.assume_role_policy, "o-a1b2c3d4e5")
    error_message = "Organization trust must render the aws:PrincipalOrgID condition."
  }
}

run "third_party_with_external_id" {
  command = apply

  variables {
    trust = {
      account_ids = ["555566667777"]
      external_id = "vendor-support-7f3c9a1e"
      third_party = true
      require_mfa = true
    }
  }

  assert {
    condition     = strcontains(aws_iam_role.this.assume_role_policy, "sts:ExternalId") && strcontains(aws_iam_role.this.assume_role_policy, "aws:MultiFactorAuthPresent")
    error_message = "A third-party trust must render sts:ExternalId, and require_mfa must render MFA."
  }
}

run "long_name_is_truncated" {
  command = apply

  variables {
    application = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
    environment = "staging"
    name        = "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"
  }

  assert {
    condition     = length(aws_iam_role.this.name) <= 64
    error_message = "A role name above 64 characters must be truncated to 64 or fewer."
  }
}

# ---------------------------------------------------------------------------
# Negative tests: plan-time validation (standard 8.9)
# ---------------------------------------------------------------------------

run "reject_no_principal" {
  command = plan

  variables {
    trust = {}
  }

  expect_failures = [var.trust]
}

run "reject_bad_account_id" {
  command = plan

  variables {
    trust = {
      account_ids = ["1234"]
    }
  }

  expect_failures = [var.trust]
}

run "reject_third_party_without_external_id" {
  command = plan

  variables {
    trust = {
      account_ids = ["555566667777"]
      third_party = true
    }
  }

  expect_failures = [var.trust]
}

run "reject_bad_org_id" {
  command = plan

  variables {
    trust = {
      org_id = "r-abc123"
    }
  }

  expect_failures = [var.trust]
}

run "reject_session_too_long" {
  command = plan

  variables {
    max_session_duration = 50000
  }

  expect_failures = [var.max_session_duration]
}

run "reject_bad_managed_policy_arn" {
  command = plan

  variables {
    managed_policy_arns = ["ReadOnlyAccess"]
  }

  expect_failures = [var.managed_policy_arns]
}

run "reject_invalid_inline_policy_json" {
  command = plan

  variables {
    inline_policies = {
      broken = "{not json"
    }
  }

  expect_failures = [var.inline_policies]
}
