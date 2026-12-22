resource "aws_verifiedaccess_instance_trust_provider_attachment" "this" {
  for_each = var.trust_providers

  verifiedaccess_instance_id       = aws_verifiedaccess_instance.this.id
  verifiedaccess_trust_provider_id = aws_verifiedaccess_trust_provider.this[each.key].id
}
