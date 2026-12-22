data "aws_caller_identity" "current" {
  count = length(var.organization_features) > 0 ? 1 : 0
}

data "aws_organizations_organization" "current" {
  count = length(var.organization_features) > 0 ? 1 : 0
}
