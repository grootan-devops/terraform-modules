resource "aws_lakeformation_lf_tag" "this" {
  for_each = var.data_tags

  key    = each.key
  values = each.value
}

resource "aws_lakeformation_resource_lf_tags" "this" {
  for_each = var.tagged

  dynamic "database" {
    for_each = each.value.table == null ? [each.value] : []

    content {
      catalog_id = local.catalog_ids["tagged/${each.key}"]
      name       = database.value.database
    }
  }

  dynamic "table" {
    for_each = each.value.table != null && each.value.columns == null ? [each.value] : []

    content {
      catalog_id    = local.catalog_ids["tagged/${each.key}"]
      database_name = table.value.database
      name          = table.value.table
    }
  }

  dynamic "table_with_columns" {
    for_each = each.value.columns == null ? [] : [each.value]

    content {
      catalog_id    = local.catalog_ids["tagged/${each.key}"]
      database_name = table_with_columns.value.database
      name          = table_with_columns.value.table
      column_names  = table_with_columns.value.columns
    }
  }

  dynamic "lf_tag" {
    for_each = each.value.tags

    content {
      catalog_id = local.account_id
      key        = lf_tag.key
      value      = lf_tag.value
    }
  }

  depends_on = [aws_lakeformation_lf_tag.this]
}
