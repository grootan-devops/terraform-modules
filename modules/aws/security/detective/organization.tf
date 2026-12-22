resource "aws_detective_organization_admin_account" "this" {
  count = var.delegated_admin_account_id != null ? 1 : 0

  account_id = var.delegated_admin_account_id
}

resource "aws_detective_organization_configuration" "this" {
  count = var.auto_enable_new_accounts != null ? 1 : 0

  graph_arn   = aws_detective_graph.this[0].graph_arn
  auto_enable = var.auto_enable_new_accounts
}
