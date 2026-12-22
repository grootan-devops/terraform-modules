resource "aws_detective_organization_admin_account" "this" {
  count = var.organization.admin_account_id != null ? 1 : 0

  account_id = var.organization.admin_account_id
}

resource "aws_detective_organization_configuration" "this" {
  # The provider's delete is a no-op: removing this resource leaves the AWS setting as it was.
  # auto_enable = false turns the setting off.
  count = var.organization.auto_enable != null ? 1 : 0

  graph_arn   = local.graph_arn
  auto_enable = var.organization.auto_enable
}
