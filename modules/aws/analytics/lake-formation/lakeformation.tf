resource "aws_lakeformation_data_lake_settings" "this" {
  admins = var.data_lake_admins

  # Empty blocks clear the IAM_ALLOWED_PRINCIPALS default, so new databases and tables are
  # governed by Lake Formation grants and not by IAM alone.
  create_database_default_permissions {}
  create_table_default_permissions {}
}

resource "aws_lakeformation_resource" "this" {
  for_each = var.locations

  arn                     = each.value.s3_arn
  role_arn                = each.value.role_arn
  use_service_linked_role = each.value.use_service_linked_role

  depends_on = [aws_lakeformation_data_lake_settings.this]
}
