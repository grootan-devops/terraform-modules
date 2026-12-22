provider "aws" {}

variables {
  application = "iamaccount-sbx"
  environment = "dev"
  name        = "core"
}

run "password_policy" {
  assert {
    condition     = !aws_iam_account_password_policy.this[0].expire_passwords
    error_message = "Passwords must not expire by default."
  }
}

run "password_expiry" {
  variables {
    password_policy = { max_age_days = 90 }
  }

  assert {
    condition     = aws_iam_account_password_policy.this[0].expire_passwords
    error_message = "IAM must report that passwords expire."
  }
}

run "password_expiry_off_again" {
  assert {
    condition     = !aws_iam_account_password_policy.this[0].expire_passwords
    error_message = "Removing max_age_days must stop passwords from expiring."
  }
}

run "outbound_federation" {
  variables {
    outbound_federation_enabled = true
  }

  assert {
    condition     = startswith(output.outbound_federation_issuer_url, "https://")
    error_message = "AWS must return the issuer URL of the account."
  }
}
