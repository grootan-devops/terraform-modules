provider "aws" {}

variables {
  application = "iamidp-sbx"
  environment = "dev"
  name        = "ci"
}

run "oidc" {
  variables {
    oidc = {
      url = "https://gitlab.com"
    }
  }

  assert {
    condition     = endswith(output.arn, ":oidc-provider/gitlab.com")
    error_message = "IAM must return the ARN of the OIDC provider."
  }
}

run "role_trusts_provider" {
  state_key = "role"

  module {
    source = "../role"
  }

  variables {
    trusted_oidc = {
      gitlab = {
        provider_arn = run.oidc.arn
        subjects     = ["project_path:my-group/my-project:ref_type:branch:ref:main"]
      }
    }
  }

  assert {
    condition     = output.arn != ""
    error_message = "A role must be able to trust the provider."
  }
}
