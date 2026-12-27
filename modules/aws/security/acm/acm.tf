resource "aws_acm_certificate" "this" {
  count = var.domain_name == null ? 0 : 1

  domain_name               = var.domain_name
  subject_alternative_names = var.other_names
  validation_method         = var.private_ca != null ? null : var.validation == "email" ? "EMAIL" : "DNS"
  key_algorithm             = var.key_algorithm
  certificate_authority_arn = try(var.private_ca.arn, null)
  early_renewal_duration    = try(var.private_ca.renew_days_before, null) == null ? null : "P${var.private_ca.renew_days_before}D"
  tags                      = local.tags

  options {
    certificate_transparency_logging_preference = var.transparency_log ? "ENABLED" : "DISABLED"
    export                                      = var.private_ca != null ? null : var.exportable ? "ENABLED" : "DISABLED"
  }

  dynamic "validation_option" {
    for_each = var.email_domain == null ? [] : local.names

    content {
      domain_name       = validation_option.value
      validation_domain = var.email_domain
    }
  }

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_route53_record" "validation" {
  for_each = local.record_names

  zone_id         = lookup(var.other_zone_ids, each.key, var.zone_id)
  name            = local.validation_records[each.key].name
  type            = local.validation_records[each.key].type
  ttl             = local.validation_records[each.key].ttl
  records         = local.validation_records[each.key].values
  allow_overwrite = true
}

resource "aws_acm_certificate_validation" "this" {
  count = local.waits ? 1 : 0

  certificate_arn         = aws_acm_certificate.this[0].arn
  validation_record_fqdns = var.validation == "dns" ? [for record in aws_route53_record.validation : record.fqdn] : null

  timeouts {
    create = "${var.wait_minutes}m"
  }
}
