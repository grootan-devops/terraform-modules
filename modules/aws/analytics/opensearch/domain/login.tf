resource "aws_opensearch_domain_saml_options" "this" {
  count = var.saml == null ? 0 : 1

  domain_name = aws_opensearch_domain.this.domain_name

  saml_options {
    enabled                 = true
    master_backend_role     = var.saml.admin_group
    roles_key               = var.saml.group_attribute
    subject_key             = var.saml.user_attribute
    session_timeout_minutes = var.saml.session_minutes

    idp {
      entity_id        = var.saml.entity_id
      metadata_content = var.saml.metadata_xml
    }
  }
}

module "cognito_role" {
  source = "../../../security/iam/role"
  count  = var.cognito != null && try(var.cognito.role, null) == null ? 1 : 0

  application              = var.application
  environment              = var.environment
  name                     = "${var.name}-opensearch-cognito-${terraform_data.region.output}"
  description              = "Lets OpenSearch connect the dashboards of ${local.domain_name} with Cognito."
  tags                     = var.tags
  trusted_services         = ["opensearchservice.amazonaws.com"]
  managed_policy_arns      = concat(["arn:${local.partition}:iam::aws:policy/AmazonOpenSearchServiceCognitoAccess"], var.cognito.managed_policy_arns)
  permissions_boundary_arn = var.cognito.permissions_boundary_arn
}

resource "terraform_data" "region" {
  input = data.aws_region.current.region

  lifecycle {
    ignore_changes = [input]
  }
}
