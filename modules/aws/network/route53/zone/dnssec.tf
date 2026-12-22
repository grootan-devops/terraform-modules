# The KSK name is the stable map key, so a rename replaces the KSK. Changing signing_key_arn in place
# is not applied by the provider and leaves a permanent diff: add a new KSK instead.
resource "aws_route53_key_signing_key" "this" {
  for_each = var.dnssec.key_signing_keys
  provider = aws.us_east_1

  hosted_zone_id             = aws_route53_zone.this.zone_id
  key_management_service_arn = data.aws_kms_key.signing[each.key].arn
  name                       = each.key
  status                     = each.value.status
}

# Enabling signing needs an active KSK, so the KSKs are created first and destroyed last.
resource "aws_route53_hosted_zone_dnssec" "this" {
  for_each = var.dnssec.create ? toset(["this"]) : toset([])
  provider = aws.us_east_1

  hosted_zone_id = aws_route53_zone.this.zone_id
  signing_status = var.dnssec.signing_status

  depends_on = [aws_route53_key_signing_key.this]
}
