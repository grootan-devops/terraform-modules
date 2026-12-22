resource "aws_route53_record" "validation" {
  for_each = local.record_domains

  zone_id         = data.aws_route53_zone.this["zone"].zone_id
  name            = local.domain_validation_options[each.key].resource_record_name
  type            = local.domain_validation_options[each.key].resource_record_type
  records         = [local.domain_validation_options[each.key].resource_record_value]
  ttl             = 60
  allow_overwrite = true
}
