resource "aws_vpclattice_domain_verification" "this" {
  for_each = var.domain_verifications

  domain_name = each.value.domain_name
  tags        = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })
}

resource "aws_route53_record" "verification" {
  for_each = { for label, verification in var.domain_verifications : label => verification.route53 if verification.route53 != null }

  zone_id = each.value.zone_id
  name    = local.verification_record_names[each.key]
  type    = "TXT"
  ttl     = 300
  records = [aws_vpclattice_domain_verification.this[each.key].txt_record_value]
}
