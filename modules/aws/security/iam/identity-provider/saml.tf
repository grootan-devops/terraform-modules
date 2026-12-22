resource "aws_iam_saml_provider" "this" {
  for_each = var.saml_providers

  name                   = local.saml_names[each.key]
  saml_metadata_document = each.value.metadata_document
  tags                   = local.tags[each.key]
}
