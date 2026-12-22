# Composition test, plan only. Mock providers: no credentials, no AWS calls. Account 111122223333.
# override_during = plan gives computed attributes (key ARNs, VPC and zone IDs) mock values at plan.

mock_provider "aws" {
  override_during = plan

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
      region      = "us-east-1"
      name        = "us-east-1"
      description = "US East (N. Virginia)"
      endpoint    = "ec2.us-east-1.amazonaws.com"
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

  mock_data "aws_availability_zones" {
    defaults = {
      names    = ["us-east-1a", "us-east-1b", "us-east-1c", "us-east-1d"]
      zone_ids = ["use1-az1", "use1-az2", "use1-az3", "use1-az4"]
    }
  }

  mock_data "aws_vpc" {
    defaults = {
      arn                  = "arn:aws:ec2:us-east-1:111122223333:vpc/vpc-0123456789abcdef0"
      owner_id             = "111122223333"
      enable_dns_support   = true
      enable_dns_hostnames = true
    }
  }

  mock_resource "aws_vpc" {
    defaults = {
      id                        = "vpc-0123456789abcdef0"
      arn                       = "arn:aws:ec2:us-east-1:111122223333:vpc/vpc-0123456789abcdef0"
      default_security_group_id = "sg-0123456789abcdef0"
      default_network_acl_id    = "acl-0123456789abcdef0"
      default_route_table_id    = "rtb-0123456789abcdef0"
      main_route_table_id       = "rtb-0123456789abcdef0"
    }
  }

  mock_resource "aws_route53_zone" {
    defaults = {
      zone_id      = "Z0123456789ABCDEFGHIJ"
      arn          = "arn:aws:route53:::hostedzone/Z0123456789ABCDEFGHIJ"
      name_servers = ["ns-1.awsdns-01.org", "ns-2.awsdns-02.co.uk", "ns-3.awsdns-03.com", "ns-4.awsdns-04.net"]
    }
  }

  # security/acm reads the public zone back by ID (its public-zone and names-in-zone checks).
  mock_data "aws_route53_zone" {
    defaults = {
      zone_id = "Z0123456789ABCDEFGHIJ"
      name    = "example.com"
      arn     = "arn:aws:route53:::hostedzone/Z0123456789ABCDEFGHIJ"
    }
  }

  mock_resource "aws_acm_certificate" {
    defaults = {
      arn = "arn:aws:acm:us-east-1:111122223333:certificate/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      domain_validation_options = [
        {
          domain_name           = "example.com"
          resource_record_name  = "_a1.example.com."
          resource_record_type  = "CNAME"
          resource_record_value = "_b1.acm-validations.aws."
        },
        {
          domain_name           = "*.example.com"
          resource_record_name  = "_a1.example.com."
          resource_record_type  = "CNAME"
          resource_record_value = "_b1.acm-validations.aws."
        },
      ]
    }
  }

  mock_resource "aws_route53_record" {
    defaults = {
      fqdn = "_a1.example.com"
    }
  }
}

mock_provider "aws" {
  alias           = "us_east_1"
  override_during = plan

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
      region      = "us-east-1"
      name        = "us-east-1"
      description = "US East (N. Virginia)"
      endpoint    = "ec2.us-east-1.amazonaws.com"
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

  mock_resource "aws_kms_key" {
    defaults = {
      arn    = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      key_id = "0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
    }
  }

  mock_resource "aws_kms_alias" {
    defaults = {
      arn = "arn:aws:kms:us-east-1:111122223333:alias/orders-dev-dns-query-log"
    }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = {
      arn = "arn:aws:logs:us-east-1:111122223333:log-group:/aws/route53/example.com"
    }
  }

  mock_resource "aws_route53_key_signing_key" {
    defaults = {
      ds_record     = "12345 13 2 0123456789ABCDEF0123456789ABCDEF0123456789ABCDEF0123456789ABCDEF"
      dnskey_record = "257 3 13 bW9ja19wdWJsaWNfa2V5"
    }
  }
}

# The signing key gets its own ARN, and the zone reads it back as an ECC_NIST_P256 SIGN_VERIFY key.
override_resource {
  target          = module.dnssec_key.aws_kms_key.this
  override_during = plan
  values = {
    arn    = "arn:aws:kms:us-east-1:111122223333:key/1a2b3c4d-5e6f-4a7b-8c9d-0e1f2a3b4c5d"
    key_id = "1a2b3c4d-5e6f-4a7b-8c9d-0e1f2a3b4c5d"
  }
}

override_data {
  target          = module.public_zone.data.aws_kms_key.signing
  override_during = plan
  values = {
    arn            = "arn:aws:kms:us-east-1:111122223333:key/1a2b3c4d-5e6f-4a7b-8c9d-0e1f2a3b4c5d"
    key_state      = "Enabled"
    enabled        = true
    key_manager    = "CUSTOMER"
    key_spec       = "ECC_NIST_P256"
    key_usage      = "SIGN_VERIFY"
    aws_account_id = "111122223333"
  }
}

run "keys_vpc_and_zones_wire_up" {
  command = plan

  # The zones read the key back in a data source that depends on the key created in this plan, so
  # Terraform defers that read (and the kms_key_arn output) to apply. The unit tests cover the
  # read-back; here the wiring is checked through the plan-known outputs.
  assert {
    condition     = output.keys.dnssec != output.keys.query_log
    error_message = "The DNSSEC signing key is a separate key from the log key."
  }

  assert {
    condition     = output.public_zone.query_log_group_arn == output.query_log_group_arn_in_key_policy && output.public_zone.query_log_group_name == "/aws/route53/example.com"
    error_message = "The log key's encryption context (K1) names the query log group the public zone creates."
  }

  assert {
    condition     = output.public_zone.dnssec == "SIGNING" && keys(output.public_zone.ds_records) == ["ksk_2026"]
    error_message = "The public zone signs with one KSK and exposes its DS record."
  }

  assert {
    condition     = output.private_zone.query_log_group_arn == null
    error_message = "The private zone has no query log."
  }

  assert {
    condition     = output.vpc_id == "vpc-0123456789abcdef0"
    error_message = "network/vpc's id is the VPC the private zone associates."
  }

  assert {
    condition     = output.certificate.domain_name == output.public_zone.name
    error_message = "The certificate's domain is the public zone's name."
  }

  assert {
    condition     = output.certificate.validation_record_fqdns == ["_a1.example.com"] && keys(output.certificate.domain_validation_options) == ["*.example.com", "example.com"]
    error_message = "security/acm writes one validation record into the public zone (the wildcard shares the apex record)."
  }

  assert {
    condition     = output.delegation.name_servers == output.public_zone.name_servers && length(output.delegation.name_servers) == 4
    error_message = "The public zone's name_servers are exported for delegation in the parent zone, so ACM's DNS validation resolves."
  }
}
