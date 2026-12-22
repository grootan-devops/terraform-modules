mock_provider "aws" {}

variables {
  application = "core"
  environment = "prod"
  name        = "frontend"
  branches    = ["main", "preview"]
}

run "verify_naming_and_platform" {
  command = plan

  assert {
    condition     = aws_amplify_app.this.name == "core-prod-frontend"
    error_message = "App name must be <application>-<environment>-<name>."
  }

  assert {
    condition     = aws_amplify_app.this.platform == "WEB"
    error_message = "Platform must be WEB."
  }
}

run "verify_tags" {
  command = plan

  variables {
    tags = { Owner = "team-a", ManagedBy = "manual" }
  }

  assert {
    condition     = aws_amplify_app.this.tags["ManagedBy"] == "Terraform"
    error_message = "ManagedBy is governance and must not be overridden."
  }

  assert {
    condition     = aws_amplify_app.this.tags["Owner"] == "team-a"
    error_message = "Caller tags must be applied."
  }

  assert {
    condition     = aws_amplify_branch.this["main"].tags["Name"] == "core-prod-frontend-main"
    error_message = "Branch Name tag must add the branch suffix."
  }
}

run "verify_branches_auto_build_off" {
  command = plan

  assert {
    condition     = length(aws_amplify_branch.this) == 2 && alltrue([for b in aws_amplify_branch.this : b.enable_auto_build == false])
    error_message = "One branch per name, with auto build off."
  }
}

run "verify_domain_association_and_sub_domains" {
  command = plan

  variables {
    domain_associations = {
      "example.com" = {
        acm_certificate_arn = "arn:aws:acm:us-east-1:123456789012:certificate/abcd-1234"
        sub_domains = {
          www = { branch_name = "main", prefix = "www" }
        }
      }
    }
  }

  assert {
    condition     = aws_amplify_domain_association.this["example.com"].certificate_settings[0].type == "CUSTOM"
    error_message = "A supplied ACM ARN must select CUSTOM certificates."
  }

  assert {
    condition     = aws_amplify_domain_association.this["example.com"].wait_for_verification == true
    error_message = "wait_for_verification defaults to true."
  }
}

run "verify_managed_certificate_default" {
  command = plan

  variables {
    domain_associations = {
      "example.org" = { sub_domains = {} }
    }
  }

  assert {
    condition     = aws_amplify_domain_association.this["example.org"].certificate_settings[0].type == "AMPLIFY_MANAGED"
    error_message = "Null certificate ARN must select AMPLIFY_MANAGED."
  }
}

run "fails_invalid_environment" {
  command = plan

  variables {
    environment = "Prod_1"
  }

  expect_failures = [var.environment]
}

run "fails_empty_branches" {
  command = plan

  variables {
    branches = []
  }

  expect_failures = [var.branches]
}

run "fails_sub_domain_unknown_branch" {
  command = plan

  variables {
    domain_associations = {
      "example.com" = {
        sub_domains = {
          www = { branch_name = "missing", prefix = "www" }
        }
      }
    }
  }

  expect_failures = [var.domain_associations]
}

run "fails_bad_certificate_arn" {
  command = plan

  variables {
    domain_associations = {
      "example.com" = { acm_certificate_arn = "not-an-arn" }
    }
  }

  expect_failures = [var.domain_associations]
}
