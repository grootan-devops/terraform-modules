resource "aws_acm_certificate_validation" "this" {
  certificate_arn         = aws_acm_certificate.this.arn
  validation_record_fqdns = var.validation.create_dns_records ? [for record in aws_route53_record.validation : record.fqdn] : null

  timeouts {
    create = var.validation.timeout
  }
}
