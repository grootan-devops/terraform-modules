resource "aws_apigatewayv2_domain_name" "this" {
  for_each = local.created_custom_domains

  domain_name = each.value.domain_name
  # Routing rules only target REST APIs, so this module routes by API mapping alone.
  routing_mode = "API_MAPPING_ONLY"

  domain_name_configuration {
    certificate_arn                        = each.value.certificate_arn
    endpoint_type                          = "REGIONAL"
    security_policy                        = "TLS_1_2"
    ip_address_type                        = each.value.ip_address_type
    ownership_verification_certificate_arn = each.value.ownership_verification_certificate_arn
  }

  dynamic "mutual_tls_authentication" {
    for_each = each.value.mutual_tls == null ? [] : [each.value.mutual_tls]

    content {
      truststore_uri     = mutual_tls_authentication.value.truststore_uri
      truststore_version = mutual_tls_authentication.value.truststore_version
    }
  }

  tags = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })

  lifecycle {
    # A REGIONAL endpoint needs an ACM certificate in its own Region and, here, in the caller's account.
    # Both are evaluated at apply when the certificate ARN is unknown at plan.
    precondition {
      condition     = split(":", each.value.certificate_arn)[3] == data.aws_region.current.region
      error_message = "custom_domains.${each.key}.certificate_arn is in Region ${split(":", each.value.certificate_arn)[3]}. Allowed: an ACM certificate in ${data.aws_region.current.region}, the Region of this regional API."
    }

    precondition {
      condition     = split(":", each.value.certificate_arn)[4] == data.aws_caller_identity.current.account_id
      error_message = "custom_domains.${each.key}.certificate_arn is in account ${split(":", each.value.certificate_arn)[4]}. Allowed: an ACM certificate in the caller's account ${data.aws_caller_identity.current.account_id}."
    }
  }
}
