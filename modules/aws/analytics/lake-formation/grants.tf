resource "aws_lakeformation_permissions" "database" {
  for_each = var.database_grants

  principal                     = each.value.principal_arn
  permissions                   = each.value.permissions
  permissions_with_grant_option = each.value.permissions_with_grant_option

  database {
    name = each.value.database_name
  }

  depends_on = [aws_lakeformation_data_lake_settings.this]
}

resource "aws_lakeformation_permissions" "table" {
  for_each = var.table_grants

  principal                     = each.value.principal_arn
  permissions                   = each.value.permissions
  permissions_with_grant_option = each.value.permissions_with_grant_option

  table {
    database_name = each.value.database_name
    name          = each.value.table_name
    wildcard      = each.value.table_name == null
  }

  depends_on = [aws_lakeformation_data_lake_settings.this]
}

resource "aws_lakeformation_permissions" "location" {
  for_each = var.location_grants

  principal                     = each.value.principal_arn
  permissions                   = each.value.permissions
  permissions_with_grant_option = each.value.permissions_with_grant_option

  data_location {
    arn = each.value.location_arn
  }

  # A location grant needs the location registered first.
  depends_on = [aws_lakeformation_resource.this]
}
