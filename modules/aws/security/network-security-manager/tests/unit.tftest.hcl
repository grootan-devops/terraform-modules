mock_provider "aws" {
  mock_resource "aws_networksecuritymanager_scope" {
    defaults = {
      arn = "arn:aws:networksecuritymanager:us-east-1:111122223333:scope/core"
    }
  }

  mock_resource "aws_networksecuritymanager_rule" {
    defaults = {
      arn = "arn:aws:networksecuritymanager:us-east-1:111122223333:rule/block-telnet"
    }
  }

  mock_resource "aws_networksecuritymanager_template" {
    defaults = {
      arn = "arn:aws:networksecuritymanager:us-east-1:111122223333:template/baseline"
    }
  }

  mock_resource "aws_networksecuritymanager_policy" {
    defaults = {
      arn = "arn:aws:networksecuritymanager:us-east-1:111122223333:policy/baseline"
    }
  }

  mock_resource "aws_networksecuritymanager_deployment" {
    defaults = {
      arn = "arn:aws:networksecuritymanager:us-east-1:111122223333:deployment/core"
    }
  }
}

variables {
  application = "shop"
  environment = "dev"
  scopes = {
    core = {
      vpc_arns = ["arn:aws:ec2:us-east-1:111122223333:vpc/vpc-0a1b2c3d4e5f67890"]
    }
  }
  rules = {
    block-telnet = {
      firewall_type = "NetworkFirewall"
      type          = "STATEFUL"
      configuration = "drop tcp any any -> any 23"
    }
  }
  templates = {
    baseline = {
      firewall_type = "NetworkFirewall"
      rule_keys     = ["block-telnet"]
    }
  }
  policies = {
    baseline = {
      firewall_type = "NetworkFirewall"
      priority      = 1
      template_key  = "baseline"
    }
  }
  deployments = {
    core = {
      scope    = "core"
      policies = ["baseline"]
    }
  }
}

run "defaults" {
  command = plan

  assert {
    condition     = aws_networksecuritymanager_scope.this["core"].name == "shop-dev-core"
    error_message = "A scope must be named <application>-<environment>-<key>."
  }

  assert {
    condition     = aws_networksecuritymanager_deployment.this["core"].configuration[0].enable_cross_account_visibility == false
    error_message = "Cross-account visibility must default to off."
  }

  assert {
    condition     = aws_networksecuritymanager_policy.this["baseline"].configuration[0].remediation_enabled == false
    error_message = "Remediation must default to off."
  }

  assert {
    condition     = aws_networksecuritymanager_rule.this["block-telnet"].tags.ManagedBy == "Terraform"
    error_message = "Rules must carry the governance tags."
  }
}

run "rejects_non_vpc_arn" {
  command = plan

  variables {
    scopes = {
      core = {
        vpc_arns = ["arn:aws:ec2:us-east-1:111122223333:subnet/subnet-1"]
      }
    }
  }

  expect_failures = [var.scopes]
}

run "rejects_policy_with_two_targets" {
  command = plan

  variables {
    policies = {
      baseline = {
        firewall_type = "NetworkFirewall"
        priority      = 1
        template_key  = "baseline"
        rule_key      = "block-telnet"
      }
    }
  }

  expect_failures = [var.policies]
}

run "rejects_zero_priority" {
  command = plan

  variables {
    policies = {
      baseline = {
        firewall_type = "NetworkFirewall"
        priority      = 0
        template_key  = "baseline"
      }
    }
  }

  expect_failures = [var.policies]
}
