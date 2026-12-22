# Role OpenSearch assumes to configure the Cognito user and identity pools for Dashboards login.
module "cognito_role" {
  source = "../../../security/iam/role"
  count  = var.cognito == null ? 0 : 1

  application              = var.application
  environment              = var.environment
  name                     = "${var.name}-cognito"
  description              = "Lets OpenSearch domain ${local.domain_name} configure Cognito authentication for Dashboards."
  trusted_services         = ["opensearchservice.amazonaws.com"]
  permissions_boundary_arn = var.permissions_boundary_arn
  tags                     = var.tags

  managed_policy_arns = {
    cognito_access = "arn:${local.partition}:iam::aws:policy/AmazonOpenSearchServiceCognitoAccess"
  }
}
