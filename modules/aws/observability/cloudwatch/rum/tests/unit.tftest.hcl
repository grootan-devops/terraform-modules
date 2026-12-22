mock_provider "aws" {
  mock_resource "aws_rum_app_monitor" {
    defaults = {
      arn = "arn:aws:rum:us-east-1:111122223333:appmonitor/shop-dev-web"
      id  = "shop-dev-web"
    }
  }
}

variables {
  application       = "shop"
  environment       = "dev"
  name              = "web"
  domain            = "dev.shop.example.com"
  identity_pool_arn = "arn:aws:cognito-identity:us-east-1:111122223333:identitypool/us-east-1:1a2b3c4d-1111-2222-3333-444455556666"
}

run "defaults" {
  command = plan

  assert {
    condition     = aws_rum_app_monitor.this.name == "shop-dev-web"
    error_message = "The app monitor name must be <application>-<environment>-<name>."
  }

  assert {
    condition     = aws_rum_app_monitor.this.app_monitor_configuration[0].identity_pool_id == "us-east-1:1a2b3c4d-1111-2222-3333-444455556666"
    error_message = "The identity pool ID must be derived from the pool ARN."
  }

  assert {
    condition     = aws_rum_app_monitor.this.app_monitor_configuration[0].session_sample_rate == 0.1
    error_message = "session_sample_rate must default to 0.1."
  }

  assert {
    condition     = aws_rum_app_monitor.this.app_monitor_configuration[0].enable_xray == false
    error_message = "X-Ray must be off by default."
  }
}

run "invalid_domain_rejected" {
  command = plan

  variables {
    domain = "https://shop.example.com/"
  }

  expect_failures = [var.domain]
}

run "invalid_identity_pool_rejected" {
  command = plan

  variables {
    identity_pool_arn = "us-east-1:1a2b3c4d-1111-2222-3333-444455556666"
  }

  expect_failures = [var.identity_pool_arn]
}

run "sample_rate_above_one_rejected" {
  command = plan

  variables {
    session_sample_rate = 1.5
  }

  expect_failures = [var.session_sample_rate]
}

run "unknown_telemetry_rejected" {
  command = plan

  variables {
    telemetries = ["errors", "logs"]
  }

  expect_failures = [var.telemetries]
}
