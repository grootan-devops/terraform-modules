mock_provider "aws" {
  mock_resource "aws_appconfig_application" {
    defaults = {
      id  = "abc123"
      arn = "arn:aws:appconfig:us-east-1:111122223333:application/abc123"
    }
  }

  mock_resource "aws_appconfig_environment" {
    defaults = {
      environment_id = "env123"
    }
  }

  mock_resource "aws_appconfig_configuration_profile" {
    defaults = {
      configuration_profile_id = "prof123"
    }
  }

  mock_resource "aws_appconfig_hosted_configuration_version" {
    defaults = {
      version_number = 3
    }
  }

  mock_resource "aws_appconfig_deployment_strategy" {
    defaults = {
      id = "strat123"
    }
  }

  mock_data "aws_caller_identity" {
    defaults = {
      account_id = "111122223333"
    }
  }

  mock_data "aws_kms_key" {
    defaults = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }
}

variables {
  application = "shop"
  environment = "dev"
  name        = "checkout"
  kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
  environments = {
    dev = {}
  }
  profiles = {
    flags = {
      type   = "AWS.AppConfig.FeatureFlags"
      hosted = { content = "{\"version\":\"1\"}" }
    }
  }
  deployments = {
    flags-dev = {
      environment = "dev"
      profile     = "flags"
      strategy    = "AppConfig.AllAtOnce"
    }
  }
}

run "hosted_defaults" {
  command = plan

  assert {
    condition     = aws_appconfig_application.this.name == "shop-dev-checkout"
    error_message = "The application name must be <application>-<environment>-<name>."
  }

  assert {
    condition     = aws_appconfig_configuration_profile.this["flags"].location_uri == "hosted"
    error_message = "A hosted profile must use location_uri hosted."
  }

  assert {
    condition     = aws_appconfig_configuration_profile.this["flags"].kms_key_identifier == "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
    error_message = "The profile must be encrypted with kms_key_arn."
  }

  assert {
    condition     = aws_appconfig_deployment.this["flags-dev"].configuration_version == "3"
    error_message = "A hosted deployment must deploy the version the module created."
  }

  assert {
    condition     = aws_appconfig_deployment.this["flags-dev"].deployment_strategy_id == "AppConfig.AllAtOnce"
    error_message = "A predefined AppConfig.* strategy must be passed by ID."
  }
}

run "ssm_profile" {
  command = plan

  variables {
    profiles = {
      limits = {
        ssm_parameter_name = "/shop/dev/checkout/limits"
        retrieval_role_arn = "arn:aws:iam::111122223333:role/shop-dev-appconfig-retrieval"
      }
    }
    deployments = {
      limits-dev = {
        environment           = "dev"
        profile               = "limits"
        strategy              = "AppConfig.AllAtOnce"
        configuration_version = "2"
      }
    }
  }

  assert {
    condition     = aws_appconfig_configuration_profile.this["limits"].location_uri == "ssm-parameter:///shop/dev/checkout/limits" || aws_appconfig_configuration_profile.this["limits"].location_uri == "ssm-parameter://shop/dev/checkout/limits"
    error_message = "An SSM profile must use the ssm-parameter:// location."
  }
}

run "rejects_two_sources" {
  command = plan

  variables {
    profiles = {
      both = {
        hosted             = { content = "{}" }
        ssm_parameter_name = "/shop/dev/x"
        retrieval_role_arn = "arn:aws:iam::111122223333:role/x"
      }
    }
    deployments = {}
  }

  expect_failures = [var.profiles]
}

run "rejects_ssm_deploy_without_version" {
  command = plan

  variables {
    profiles = {
      limits = {
        ssm_parameter_name = "/shop/dev/checkout/limits"
        retrieval_role_arn = "arn:aws:iam::111122223333:role/shop-dev-appconfig-retrieval"
      }
    }
    deployments = {
      limits-dev = {
        environment = "dev"
        profile     = "limits"
        strategy    = "AppConfig.AllAtOnce"
      }
    }
  }

  expect_failures = [aws_appconfig_deployment.this]
}

run "rejects_bad_growth_factor" {
  command = plan

  variables {
    strategies = {
      slow = {
        deployment_duration_in_minutes = 20
        growth_factor                  = 0
      }
    }
  }

  expect_failures = [var.strategies]
}
