resource "aws_verifiedaccess_trust_provider" "this" {
  for_each = var.trust_providers

  trust_provider_type        = each.value.type == "iam-identity-center" ? "user" : "device"
  user_trust_provider_type   = each.value.type == "iam-identity-center" ? "iam-identity-center" : null
  device_trust_provider_type = each.value.type == "iam-identity-center" ? null : each.value.type
  policy_reference_name      = each.value.policy_reference_name
  description                = coalesce(each.value.description, "${local.rendered_name}-${each.key}")

  dynamic "device_options" {
    for_each = each.value.type == "iam-identity-center" ? [] : [each.value]

    content {
      tenant_id              = device_options.value.device_tenant_id
      public_signing_key_url = device_options.value.device_signing_key_url
    }
  }

  sse_specification {
    customer_managed_key_enabled = local.sse.customer_managed_key_enabled
    kms_key_arn                  = local.sse.kms_key_arn
  }

  tags = merge(local.tags, each.value.tags, { Name = "${local.rendered_name}-${each.key}" })
}
