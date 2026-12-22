resource "aws_iam_organizations_features" "this" {
  count = length(var.organization_features) > 0 ? 1 : 0

  enabled_features = var.organization_features

  lifecycle {
    precondition {
      condition     = data.aws_organizations_organization.current[0].master_account_id == data.aws_caller_identity.current[0].account_id
      error_message = "organization_features works only in the management account ${data.aws_organizations_organization.current[0].master_account_id}. This is account ${data.aws_caller_identity.current[0].account_id}."
    }

    precondition {
      condition     = data.aws_organizations_organization.current[0].master_account_id != data.aws_caller_identity.current[0].account_id || contains(coalesce(data.aws_organizations_organization.current[0].aws_service_access_principals, []), "iam.amazonaws.com")
      error_message = "organization_features needs trusted access for IAM. Add iam.amazonaws.com to aws_service_access_principals of the organization first."
    }
  }
}
