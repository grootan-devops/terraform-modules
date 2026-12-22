# Plan only, mock providers only: no AWS calls. The certificate and record mocks apply during plan
# (override_during = plan) so ARNs and validation options are known; the zone mock does not, so its
# ID stays unknown until a run overrides it.

mock_provider "aws" {
  mock_data "aws_region" {
    defaults = {
      region      = "eu-west-1"
      name        = "eu-west-1"
      description = "Europe (Ireland)"
      endpoint    = "ec2.eu-west-1.amazonaws.com"
    }
  }

  mock_data "aws_route53_zone" {
    defaults = {
      zone_id = "Z0123456789ABCDEFGHIJ"
      name    = "example.com"
      arn     = "arn:aws:route53:::hostedzone/Z0123456789ABCDEFGHIJ"
    }
  }

  mock_resource "aws_acm_certificate" {
    override_during = plan
    defaults = {
      arn = "arn:aws:acm:eu-west-1:111122223333:certificate/1a2b3c4d-1111-4b2c-9d3e-5f6a7b8c9d0e"
      domain_validation_options = [
        {
          domain_name           = "example.com"
          resource_record_name  = "_a1.example.com."
          resource_record_type  = "CNAME"
          resource_record_value = "_b1.acm-validations.aws."
        },
        {
          domain_name           = "www.example.com"
          resource_record_name  = "_a2.www.example.com."
          resource_record_type  = "CNAME"
          resource_record_value = "_b2.acm-validations.aws."
        },
      ]
    }
  }

  mock_resource "aws_route53_record" {
    override_during = plan
    defaults = {
      fqdn = "_a1.example.com"
    }
  }
}

mock_provider "aws" {
  alias = "us_east_1"

  mock_data "aws_region" {
    defaults = {
      region      = "us-east-1"
      name        = "us-east-1"
      description = "US East (N. Virginia)"
      endpoint    = "ec2.us-east-1.amazonaws.com"
    }
  }

  # ACM gives the same validation CNAME for a name in every Region of an account.
  mock_resource "aws_acm_certificate" {
    override_during = plan
    defaults = {
      arn = "arn:aws:acm:us-east-1:111122223333:certificate/2b3c4d5e-2222-4b2c-9d3e-5f6a7b8c9d0e"
      domain_validation_options = [
        {
          domain_name           = "example.com"
          resource_record_name  = "_a1.example.com."
          resource_record_type  = "CNAME"
          resource_record_value = "_b1.acm-validations.aws."
        },
        {
          domain_name           = "www.example.com"
          resource_record_name  = "_a2.www.example.com."
          resource_record_type  = "CNAME"
          resource_record_value = "_b2.acm-validations.aws."
        },
      ]
    }
  }
}

# The zone is created in the same apply, so its ID is unknown at plan. The plan still succeeds
# because the record keys come from the input names, not from the zone or the certificate.
run "zone_unknown_at_plan" {
  command = plan

  assert {
    condition     = output.regional.name == "orders-dev-web" && output.cloudfront.name == "orders-dev-cdn"
    error_message = "Both instances plan with the zone ID unknown."
  }

  assert {
    condition     = output.cloudfront.validation_record_fqdns == []
    error_message = "The us-east-1 instance writes no records."
  }
}

run "regional_owns_records_us_east_1_shares_them" {
  command = plan

  override_resource {
    target          = aws_route53_zone.public
    override_during = plan
    values = {
      zone_id = "Z0123456789ABCDEFGHIJ"
    }
  }

  assert {
    condition     = length(output.regional.validation_record_fqdns) == 2
    error_message = "The regional instance writes one record per name."
  }

  assert {
    condition     = output.cloudfront.validation_record_fqdns == []
    error_message = "The us-east-1 instance writes no records."
  }

  assert {
    condition     = output.cloudfront.domain_validation_options == output.regional.domain_validation_options && length(output.regional.domain_validation_options) == 2
    error_message = "Both certificates validate with the same CNAMEs, which the regional instance owns."
  }

  assert {
    condition     = startswith(output.regional.arn, "arn:aws:acm:eu-west-1:111122223333:certificate/")
    error_message = "The regional certificate is in the default provider's Region."
  }

  assert {
    condition     = startswith(output.cloudfront.arn, "arn:aws:acm:us-east-1:111122223333:certificate/")
    error_message = "The CloudFront certificate is in us-east-1 through the provider mapping."
  }
}
