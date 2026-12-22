resource "aws_acm_certificate" "this" {
  domain_name               = local.domain_name
  subject_alternative_names = length(local.subject_alternative_names) > 0 ? local.subject_alternative_names : null
  validation_method         = "DNS"
  key_algorithm             = var.certificate.key_algorithm

  tags = local.tags

  lifecycle {
    # domain_name, subject_alternative_names and key_algorithm force replacement. The new certificate
    # exists before the old one is deleted, so consumers in this state can switch to it first.
    create_before_destroy = true

    precondition {
      condition     = !var.certificate.require_us_east_1 || data.aws_region.current.region == "us-east-1"
      error_message = "certificate.require_us_east_1 is true but the provider's Region is ${data.aws_region.current.region}. Allowed: us-east-1. Pass providers = { aws = aws.us_east_1 } to this module instance (CloudFront accepts only us-east-1 certificates)."
    }
  }
}
