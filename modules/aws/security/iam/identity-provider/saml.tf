resource "aws_iam_saml_provider" "this" {
  for_each = local.saml_set

  name                   = local.rendered_name
  saml_metadata_document = var.saml.metadata_document
  tags                   = local.tags
}
