resource "aws_verifiedaccess_group" "this" {
  for_each = var.groups

  verifiedaccess_instance_id = aws_verifiedaccess_instance.this.id
  description                = coalesce(each.value.description, "${local.rendered_name}-${each.key}")
  policy_document            = each.value.policy_document

  sse_specification {
    customer_managed_key_enabled = local.sse.customer_managed_key_enabled
    kms_key_arn                  = local.sse.kms_key_arn
  }

  depends_on = [aws_verifiedaccess_instance_trust_provider_attachment.this]

  tags = merge(local.tags, each.value.tags, { Name = "${local.rendered_name}-${each.key}" })
}
