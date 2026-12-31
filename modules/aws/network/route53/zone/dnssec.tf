resource "aws_route53_key_signing_key" "this" {
  for_each = var.dnssec.key_signing_keys

  hosted_zone_id             = local.zone_id
  key_management_service_arn = data.aws_kms_key.signing[each.key].arn
  name                       = each.key
  status                     = each.value.status
}

resource "aws_route53_hosted_zone_dnssec" "this" {
  count = var.dnssec.create ? 1 : 0

  hosted_zone_id = local.zone_id
  signing_status = var.dnssec.signing_status

  depends_on = [aws_route53_key_signing_key.this]
}
