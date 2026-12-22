# Unit tests with a mock provider. Run with: terraform test (from the module root). Creates nothing.

mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = {
      account_id = "111122223333"
    }
  }

  mock_data "aws_partition" {
    defaults = {
      partition = "aws"
    }
  }

  mock_data "aws_region" {
    defaults = {
      region = "us-east-1"
    }
  }

  mock_data "aws_kms_key" {
    defaults = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      aws_account_id = "111122223333"
      enabled        = true
      key_state      = "Enabled"
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
    }
  }

  mock_resource "aws_verifiedaccess_instance" {
    defaults = {
      id = "vai-0123456789abcdef0"
    }
  }
}

variables {
  application = "intranet"
  environment = "dev"
  name        = "access"
  kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
  trust_providers = {
    identity = {
      type                  = "iam-identity-center"
      policy_reference_name = "idc"
    }
  }
  groups = {
    staff = {
      policy_document = "permit(principal, action, resource);"
    }
  }
  logging = {
    cloudwatch_log_group_name = "/aws/verified-access/intranet-dev"
  }
}

run "identity_defaults" {
  command = plan

  assert {
    condition     = aws_verifiedaccess_trust_provider.this["identity"].trust_provider_type == "user"
    error_message = "An identity trust provider must have type user."
  }

  assert {
    condition     = aws_verifiedaccess_trust_provider.this["identity"].user_trust_provider_type == "iam-identity-center"
    error_message = "The identity trust provider must be IAM Identity Center."
  }

  assert {
    condition     = aws_verifiedaccess_instance.this.fips_enabled == false
    error_message = "FIPS must default to off."
  }
}

run "rejects_no_identity_provider" {
  command = plan

  variables {
    trust_providers = {
      device = {
        type                   = "jamf"
        policy_reference_name  = "jamf"
        device_tenant_id       = "example-tenant"
        device_signing_key_url = "https://example.jamfcloud.com/.well-known/jwks.json"
      }
    }
  }

  expect_failures = [var.trust_providers]
}

run "rejects_device_without_key_url" {
  command = plan

  variables {
    trust_providers = {
      identity = {
        type                  = "iam-identity-center"
        policy_reference_name = "idc"
      }
      device = {
        type                  = "jamf"
        policy_reference_name = "jamf"
        device_tenant_id      = "example-tenant"
      }
    }
  }

  expect_failures = [var.trust_providers]
}

run "rejects_empty_group_policy" {
  command = plan

  variables {
    groups = {
      staff = {
        policy_document = ""
      }
    }
  }

  expect_failures = [var.groups]
}

run "rejects_logging_without_destination" {
  command = plan

  variables {
    logging = {}
  }

  expect_failures = [var.logging]
}

run "rejects_key_alias" {
  command = plan

  variables {
    kms_key_arn = "alias/intranet"
  }

  expect_failures = [var.kms_key_arn]
}

run "rejects_endpoint_with_unknown_group" {
  command = plan

  variables {
    endpoints = {
      ssh = {
        group                  = "missing"
        type                   = "network-interface"
        application_domain     = "bastion.example.com"
        endpoint_domain_prefix = "bastion"
        domain_certificate_arn = "arn:aws:acm:us-east-1:111122223333:certificate/1f2e3d4c-5b6a-4978-8a9b-0c1d2e3f4a5b"
        port                   = 22
        protocol               = "tcp"
        network_interface_id   = "eni-0123456789abcdef0"
      }
    }
  }

  expect_failures = [aws_verifiedaccess_endpoint.this]
}
