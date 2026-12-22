mock_provider "aws" {
  mock_resource "aws_organizations_account" {
    defaults = {
      id  = "222233334444"
      arn = "arn:aws:organizations::111122223333:account/o-exampleorg/222233334444"
    }
  }

  mock_data "aws_caller_identity" {
    defaults = {
      account_id = "111122223333"
    }
  }

  mock_data "aws_organizations_organization" {
    defaults = {
      id                   = "o-exampleorg"
      master_account_id    = "111122223333"
      master_account_email = "root@example.com"
    }
  }
}

variables {
  application = "shop"
  environment = "dev"
  name        = "orders"
  email       = "shop-dev-orders@example.com"
  parent_id   = "ou-abcd-11112222"
}

# ---------------------------------------------------------------------------
# Defaults and naming
# ---------------------------------------------------------------------------

run "defaults" {
  command = plan

  assert {
    condition     = aws_organizations_account.this.name == "shop-dev-orders"
    error_message = "The account name must be <application>-<environment>-<name>."
  }

  assert {
    condition = aws_organizations_account.this.tags == tomap({
      Application = "shop"
      Environment = "dev"
      Name        = "shop-dev-orders"
      ManagedBy   = "Terraform"
    })
    error_message = "The account must carry exactly the four governance tags."
  }

  assert {
    condition     = aws_organizations_account.this.role_name == "OrganizationAccountAccessRole"
    error_message = "role_name must default to OrganizationAccountAccessRole."
  }

  assert {
    condition     = aws_organizations_account.this.close_on_deletion == false
    error_message = "close_on_deletion must default to false."
  }

  assert {
    condition     = aws_organizations_account.this.parent_id == "ou-abcd-11112222"
    error_message = "The account must be created under the given parent_id."
  }
}

# ---------------------------------------------------------------------------
# Root email reuse is refused at plan
# ---------------------------------------------------------------------------

run "refuses_management_root_email" {
  command = plan

  variables {
    email = "ROOT@example.com"
  }

  expect_failures = [
    aws_organizations_account.this,
  ]
}

run "refuses_reserved_email_case_insensitive" {
  command = plan

  variables {
    reserved_emails = ["Shop-Dev-Orders@Example.com"]
  }

  expect_failures = [
    aws_organizations_account.this,
  ]
}

run "refuses_caller_outside_management_account" {
  command = plan

  override_data {
    target = data.aws_caller_identity.current
    values = {
      account_id = "999988887777"
    }
  }

  expect_failures = [
    aws_organizations_account.this,
  ]
}

# ---------------------------------------------------------------------------
# Input validation
# ---------------------------------------------------------------------------

run "rejects_long_account_name" {
  command = plan

  variables {
    name = "this-name-is-far-too-long-for-an-organizations-account-name-limit"
  }

  expect_failures = [
    var.name,
  ]
}

run "rejects_bad_parent_id" {
  command = plan

  variables {
    parent_id = "not-a-parent"
  }

  expect_failures = [
    var.parent_id,
  ]
}

run "rejects_billing_style_tag_prefix" {
  command = plan

  variables {
    tags = {
      "aws:cloudformation:stack-name" = "x"
    }
  }

  expect_failures = [
    var.tags,
  ]
}
