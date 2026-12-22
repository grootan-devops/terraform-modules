resource "aws_opensearch_domain_saml_options" "this" {
  count = var.saml == null ? 0 : 1

  domain_name = aws_opensearch_domain.this.domain_name

  saml_options {
    enabled                 = true
    master_backend_role     = var.saml.master_backend_role
    master_user_name        = var.saml.master_user_name
    roles_key               = var.saml.roles_key
    subject_key             = var.saml.subject_key
    session_timeout_minutes = var.saml.session_timeout_minutes

    idp {
      entity_id        = var.saml.idp_entity_id
      metadata_content = var.saml.idp_metadata_content
    }
  }
}
