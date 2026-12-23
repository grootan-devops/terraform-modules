resource "aws_amplify_domain_association" "this" {
  for_each = var.domains

  app_id                = aws_amplify_app.this.id
  domain_name           = each.key
  wait_for_verification = each.value.wait_for_verification

  certificate_settings {
    type                   = each.value.certificate_arn == null ? "AMPLIFY_MANAGED" : "CUSTOM"
    custom_certificate_arn = each.value.certificate_arn
  }

  dynamic "sub_domain" {
    for_each = each.value.subdomains

    content {
      prefix      = sub_domain.key
      branch_name = aws_amplify_branch.this[sub_domain.value].branch_name
    }
  }
}
