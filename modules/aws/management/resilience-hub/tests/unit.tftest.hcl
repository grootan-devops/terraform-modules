mock_provider "aws" {
  mock_resource "aws_resiliencehub_resiliency_policy" {
    defaults = {
      arn                 = "arn:aws:resiliencehub:us-east-1:111122223333:resiliency-policy/abc"
      estimated_cost_tier = "L1"
    }
  }
}

variables {
  application = "shop"
  environment = "dev"
  policies = {
    core = {
      tier     = "CoreServices"
      az       = { rpo = "1h", rto = "1h" }
      hardware = { rpo = "1h", rto = "1h" }
      software = { rpo = "30m", rto = "1h30m" }
    }
  }
}

run "defaults" {
  command = plan

  assert {
    condition     = aws_resiliencehub_resiliency_policy.this["core"].name == "shop-dev-core"
    error_message = "The policy name must be <application>-<environment>-<key>."
  }

  assert {
    condition     = aws_resiliencehub_resiliency_policy.this["core"].tags.Name == "shop-dev-core" && aws_resiliencehub_resiliency_policy.this["core"].tags.ManagedBy == "Terraform"
    error_message = "The policy must carry the governance tags."
  }

  assert {
    condition     = length(aws_resiliencehub_resiliency_policy.this["core"].policy[0].region) == 0
    error_message = "No region block is created unless region is set."
  }
}

run "region_block" {
  command = plan

  variables {
    policies = {
      checkout = {
        tier     = "Critical"
        az       = { rpo = "5m", rto = "15m" }
        hardware = { rpo = "5m", rto = "15m" }
        software = { rpo = "15m", rto = "30m" }
        region   = { rpo = "15m", rto = "1h" }
      }
    }
  }

  assert {
    condition     = length(aws_resiliencehub_resiliency_policy.this["checkout"].policy[0].region) == 1
    error_message = "A region block must be created when region is set."
  }
}

run "rejects_bad_tier" {
  command = plan

  variables {
    policies = {
      core = {
        tier     = "Gold"
        az       = { rpo = "1h", rto = "1h" }
        hardware = { rpo = "1h", rto = "1h" }
        software = { rpo = "1h", rto = "1h" }
      }
    }
  }

  expect_failures = [var.policies]
}

run "rejects_bad_duration" {
  command = plan

  variables {
    policies = {
      core = {
        tier     = "CoreServices"
        az       = { rpo = "1 hour", rto = "1h" }
        hardware = { rpo = "1h", rto = "1h" }
        software = { rpo = "1h", rto = "1h" }
      }
    }
  }

  expect_failures = [var.policies]
}
