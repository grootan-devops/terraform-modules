resource "aws_lb_trust_store" "this" {
  for_each = var.trust_stores

  name                                     = local.trust_store_names[each.key]
  ca_certificates_bundle_s3_bucket         = each.value.bucket
  ca_certificates_bundle_s3_key            = each.value.key
  ca_certificates_bundle_s3_object_version = each.value.version
  tags                                     = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })

  # The listener lets it go first. AWS does not delete a trust store that is in use.
  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_lb_trust_store_revocation" "this" {
  for_each = local.revocations

  trust_store_arn               = aws_lb_trust_store.this[each.value.trust_store].arn
  revocations_s3_bucket         = each.value.bucket
  revocations_s3_key            = each.value.key
  revocations_s3_object_version = each.value.version
}
