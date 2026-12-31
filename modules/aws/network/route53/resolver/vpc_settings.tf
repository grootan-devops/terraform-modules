resource "aws_route53_resolver_dnssec_config" "this" {
  for_each = { for key, settings in var.vpc_settings : key => settings if settings.dnssec_validation }

  resource_id = each.value.vpc_id
}

resource "aws_route53_resolver_config" "this" {
  for_each = { for key, settings in var.vpc_settings : key => settings if settings.reverse_dns != null }

  resource_id              = each.value.vpc_id
  autodefined_reverse_flag = each.value.reverse_dns ? "ENABLE" : "DISABLE"
}
