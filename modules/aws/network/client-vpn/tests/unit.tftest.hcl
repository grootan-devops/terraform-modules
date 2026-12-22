mock_provider "aws" {
  mock_resource "aws_ec2_client_vpn_endpoint" {
    defaults = {
      id       = "cvpn-endpoint-0123456789abcdef0"
      arn      = "arn:aws:ec2:us-east-1:111122223333:client-vpn-endpoint/cvpn-endpoint-0123456789abcdef0"
      dns_name = "cvpn-endpoint-0123456789abcdef0.prod.clientvpn.us-east-1.amazonaws.com"
    }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = {
      arn = "arn:aws:logs:us-east-1:111122223333:log-group:/aws/clientvpn/shop-prod-staff:*"
    }
  }

  mock_data "aws_caller_identity" {
    defaults = {
      account_id = "111122223333"
      arn        = "arn:aws:iam::111122223333:role/terraform"
      user_id    = "AROAEXAMPLEID:terraform"
    }
  }

  mock_data "aws_partition" {
    defaults = {
      partition          = "aws"
      dns_suffix         = "amazonaws.com"
      reverse_dns_prefix = "com.amazonaws"
    }
  }

  mock_data "aws_region" {
    defaults = {
      region = "us-east-1"
      name   = "us-east-1"
    }
  }

  mock_data "aws_kms_key" {
    defaults = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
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
  application            = "shop"
  environment            = "prod"
  name                   = "staff"
  kms_key_arn            = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
  subnet_ids             = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
  security_group_ids     = ["sg-0123456789abcdef0"]
  client_cidr_block      = "172.16.0.0/22"
  server_certificate_arn = "arn:aws:acm:us-east-1:111122223333:certificate/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"

  authentication = {
    type              = "federated"
    saml_provider_arn = "arn:aws:iam::111122223333:saml-provider/staff-idp"
  }

  authorization_rules = {
    vpc = {
      target_cidr = "10.0.0.0/16"
    }
  }

  routes = {
    vpc = {
      destination_cidr = "10.0.0.0/16"
      target_subnet_id = "subnet-0123456789abcdef0"
    }
  }
}

run "split_tunnel_and_session_defaults" {
  command = plan

  assert {
    condition     = aws_ec2_client_vpn_endpoint.this.split_tunnel == true && aws_ec2_client_vpn_endpoint.this.session_timeout_hours == 12
    error_message = "Split tunnel must default to true and the session timeout to 12 hours."
  }
}

run "federated_authentication" {
  command = plan

  assert {
    condition     = aws_ec2_client_vpn_endpoint.this.authentication_options[0].type == "federated-authentication"
    error_message = "A federated configuration must produce federated-authentication."
  }
}

run "mutual_certificate_authentication" {
  command = plan

  variables {
    authentication = {
      type                       = "certificate"
      root_certificate_chain_arn = "arn:aws:acm:us-east-1:111122223333:certificate/1d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0f"
    }
  }

  assert {
    condition     = aws_ec2_client_vpn_endpoint.this.authentication_options[0].type == "certificate-authentication"
    error_message = "A certificate configuration must produce certificate-authentication."
  }
}

run "connection_logs_on_encrypted_group" {
  command = plan

  assert {
    condition     = aws_ec2_client_vpn_endpoint.this.connection_log_options[0].enabled == true && aws_cloudwatch_log_group.this.retention_in_days == 90
    error_message = "Connection logging must be enabled with a 90-day retention by default."
  }
}

run "no_unauthenticated_mode" {
  command = plan

  variables {
    authentication = {
      type = "none"
    }
  }

  expect_failures = [var.authentication]
}

run "federated_with_certificate_fields_fails" {
  command = plan

  variables {
    authentication = {
      type                       = "federated"
      saml_provider_arn          = "arn:aws:iam::111122223333:saml-provider/staff-idp"
      root_certificate_chain_arn = "arn:aws:acm:us-east-1:111122223333:certificate/1d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0f"
    }
  }

  expect_failures = [var.authentication]
}

run "invalid_session_timeout" {
  command = plan

  variables {
    session_timeout_hours = 6
  }

  expect_failures = [var.session_timeout_hours]
}

run "kms_alias_rejected" {
  command = plan

  variables {
    kms_key_arn = "alias/shop-prod-logs"
  }

  expect_failures = [var.kms_key_arn]
}

run "client_cidr_too_large" {
  command = plan

  variables {
    client_cidr_block = "172.16.0.0/8"
  }

  expect_failures = [var.client_cidr_block]
}

run "route_subnet_must_be_associated" {
  command = plan

  variables {
    routes = {
      vpc = {
        destination_cidr = "10.0.0.0/16"
        target_subnet_id = "subnet-0123456789abcdef9"
      }
    }
  }

  expect_failures = [aws_ec2_client_vpn_route.this]
}
