mock_provider "aws" {
  mock_resource "aws_organizations_policy" {
    defaults = {
      id  = "p-abcdefgh02"
      arn = "arn:aws:organizations::111122223333:policy/o-exampleorg/resource_control_policy/p-abcdefgh02"
    }
  }
}

variables {
  application = "shop"
  environment = "dev"
  name        = "tls-only"
  targets = {
    workloads = "ou-abcd-11111111"
  }
  statements = {
    DenyS3InsecureTransport = {
      actions   = ["s3:*"]
      resources = ["*"]
      conditions = {
        Bool = { "aws:SecureTransport" = "false" }
      }
    }
  }
}

run "defaults" {
  command = plan

  assert {
    condition     = aws_organizations_policy.this.type == "RESOURCE_CONTROL_POLICY"
    error_message = "The policy type must be RESOURCE_CONTROL_POLICY."
  }

  assert {
    condition     = jsondecode(aws_organizations_policy.this.content).Statement[0].Principal == "*"
    error_message = "Principal must render as \"*\"."
  }

  assert {
    condition     = aws_organizations_policy_attachment.this["workloads"].target_id == "ou-abcd-11111111"
    error_message = "The attachment must be keyed by target name."
  }
}

run "allow_with_org_condition_accepted" {
  command = plan

  variables {
    statements = {
      AllowOrgRead = {
        effect    = "Allow"
        actions   = ["s3:GetObject"]
        resources = ["arn:aws:s3:::shop-prod-data/*"]
        conditions = {
          StringEquals = { "aws:PrincipalOrgID" = "o-exampleorgid" }
        }
      }
    }
  }
}

run "refuses_allow_without_principal_condition" {
  command = plan

  variables {
    statements = {
      AllowAllPrincipals = {
        effect    = "Allow"
        actions   = ["s3:GetObject"]
        resources = ["arn:aws:s3:::shop-prod-data/*"]
      }
    }
  }

  expect_failures = [var.statements]
}

run "refuses_allow_star_star" {
  command = plan

  variables {
    statements = {
      AllowEverything = {
        effect    = "Allow"
        actions   = ["*"]
        resources = ["*"]
        conditions = {
          StringEquals = { "aws:PrincipalOrgID" = "o-exampleorgid" }
        }
      }
    }
  }

  expect_failures = [var.statements]
}

run "refuses_empty_resources" {
  command = plan

  variables {
    statements = {
      NoResources = {
        actions   = ["s3:*"]
        resources = []
      }
    }
  }

  expect_failures = [var.statements]
}
