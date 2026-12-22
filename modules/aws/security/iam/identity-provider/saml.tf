resource "aws_iam_saml_provider" "this" {
  count = var.saml != null ? 1 : 0

  name                   = local.provider_name
  saml_metadata_document = var.saml.metadata_document
  tags                   = local.tags
}
