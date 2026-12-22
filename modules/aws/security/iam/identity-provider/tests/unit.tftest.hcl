mock_provider "aws" {
  mock_resource "aws_iam_openid_connect_provider" {
    defaults = {
      arn = "arn:aws:iam::111122223333:oidc-provider/token.actions.githubusercontent.com"
      url = "https://token.actions.githubusercontent.com"
    }
  }

  mock_resource "aws_iam_saml_provider" {
    defaults = {
      arn = "arn:aws:iam::111122223333:saml-provider/platform-prod-workforce"
    }
  }
}

variables {
  application = "platform"
  environment = "prod"
  name        = "ci"
}

# ---------------------------------------------------------------------------
# Creation
# ---------------------------------------------------------------------------

run "oidc_only" {
  command = apply

  variables {
    oidc = {
      create     = true
      url        = "https://token.actions.githubusercontent.com"
      client_ids = ["sts.amazonaws.com"]
    }
  }

  assert {
    condition     = length(aws_iam_openid_connect_provider.this) == 1 && length(aws_iam_saml_provider.this) == 0
    error_message = "Only the OIDC provider must be created."
  }

  assert {
    condition     = aws_iam_openid_connect_provider.this["this"].tags.Name == "platform-prod-ci" && aws_iam_openid_connect_provider.this["this"].tags.ManagedBy == "Terraform"
    error_message = "The OIDC provider must carry the rendered Name and ManagedBy tags."
  }

  assert {
    condition     = output.saml_provider_arn == null && output.oidc_provider_arn != null
    error_message = "Outputs must be null for the provider that is not created."
  }
}

run "saml_only" {
  command = apply

  variables {
    saml = {
      create            = true
      metadata_document = "<md:EntityDescriptor xmlns:md=\"urn:oasis:names:tc:SAML:2.0:metadata\" entityID=\"https://idp.example.com/saml\"/>"
    }
  }

  assert {
    condition     = aws_iam_saml_provider.this["this"].name == "platform-prod-ci"
    error_message = "The SAML provider name must be the rendered name."
  }

  assert {
    condition     = output.oidc_provider_arn == null && output.saml_provider_arn != null
    error_message = "Only the SAML provider output must be set."
  }
}

# ---------------------------------------------------------------------------
# Negative tests: plan-time validation (standard 8.9)
# ---------------------------------------------------------------------------

run "reject_http_url" {
  command = plan

  variables {
    oidc = {
      create     = true
      url        = "http://token.example.com"
      client_ids = ["sts.amazonaws.com"]
    }
  }

  expect_failures = [var.oidc]
}

run "reject_url_with_query" {
  command = plan

  variables {
    oidc = {
      create     = true
      url        = "https://token.example.com/path?x=1"
      client_ids = ["sts.amazonaws.com"]
    }
  }

  expect_failures = [var.oidc]
}

run "reject_no_client_ids" {
  command = plan

  variables {
    oidc = {
      create     = true
      url        = "https://token.example.com"
      client_ids = []
    }
  }

  expect_failures = [var.oidc]
}

run "reject_bad_thumbprint" {
  command = plan

  variables {
    oidc = {
      create      = true
      url         = "https://token.example.com"
      client_ids  = ["sts.amazonaws.com"]
      thumbprints = ["9E99A48A9960B14926BB7F3B02E22DA2B0AB7280"]
    }
  }

  expect_failures = [var.oidc]
}

run "reject_too_many_thumbprints" {
  command = plan

  variables {
    oidc = {
      create      = true
      url         = "https://token.example.com"
      client_ids  = ["sts.amazonaws.com"]
      thumbprints = [for i in range(6) : "9e99a48a9960b14926bb7f3b02e22da2b0ab7280"]
    }
  }

  expect_failures = [var.oidc]
}

run "reject_saml_without_entity_descriptor" {
  command = plan

  variables {
    saml = {
      create            = true
      metadata_document = "<html/>"
    }
  }

  expect_failures = [var.saml]
}

run "reject_nothing_enabled" {
  command = plan

  expect_failures = [var.saml]
}
