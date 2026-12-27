resource "terraform_data" "principals" {
  input = length(local.principals)

  lifecycle {
    precondition {
      condition     = length(local.named_admins) == 0
      error_message = "These are admins of Lake Formation, who have all rights already: ${join(", ", local.named_admins)}. A grant for them shows a change in every plan. Remove them here, or from the admins in account-settings/data-catalog."
    }

    precondition {
      condition     = length(local.grant_targets) == length(distinct(local.grant_targets))
      error_message = "grants name the same principal and data twice. AWS joins such grants, and every plan would then show a change. Put them into one entry with the higher access."
    }

    precondition {
      condition     = length(local.other_accounts) == 0 || local.sharing_version >= 3
      error_message = "Sharing with other accounts needs cross_account_version 3 or higher in lake_formation of account-settings/data-catalog. This Region has ${local.sharing_version}. Apply that module first."
    }

    precondition {
      condition     = length(local.creators_outside) == 0
      error_message = "database_creators must be of account ${local.account_id}. These are not: ${join(", ", local.creators_outside)}."
    }

    precondition {
      condition     = length(local.opt_in_from_outside) == 0
      error_message = "opt_in works only for roles and users of account ${local.account_id}. The provider cannot read the opt-in of others again: ${join(", ", local.opt_in_from_outside)}."
    }
  }
}

resource "aws_lakeformation_permissions" "database_creators" {
  for_each = var.database_creators

  principal        = each.value
  permissions      = ["CREATE_DATABASE"]
  catalog_resource = true

  depends_on = [terraform_data.principals]
}

resource "aws_lakeformation_permissions" "database" {
  for_each = local.database_grants

  principal                     = each.value.principal
  permissions                   = each.value.permissions
  permissions_with_grant_option = var.grants[each.value.label].can_grant ? each.value.permissions : []

  database {
    catalog_id = local.grant_catalog_ids[each.value.label]
    name       = var.grants[each.value.label].database
  }

  depends_on = [terraform_data.principals]
}

resource "aws_lakeformation_permissions" "tables" {
  for_each = local.table_grants

  principal                     = each.value.principal
  permissions                   = local.table_permissions[var.grants[each.value.label].access]
  permissions_with_grant_option = var.grants[each.value.label].can_grant ? local.table_permissions[var.grants[each.value.label].access] : []

  table {
    catalog_id    = local.grant_catalog_ids[each.value.label]
    database_name = var.grants[each.value.label].database
    name          = each.value.table
    wildcard      = each.value.table == null ? true : null
  }

  depends_on = [terraform_data.principals]
}

resource "aws_lakeformation_permissions" "columns" {
  for_each = local.column_grants

  principal                     = each.value.principal
  permissions                   = ["SELECT"]
  permissions_with_grant_option = var.grants[each.value.label].can_grant ? ["SELECT"] : []

  table_with_columns {
    catalog_id            = local.grant_catalog_ids[each.value.label]
    database_name         = var.grants[each.value.label].database
    name                  = each.value.table
    column_names          = length(var.grants[each.value.label].columns) > 0 ? var.grants[each.value.label].columns : null
    wildcard              = length(var.grants[each.value.label].without_columns) > 0 ? true : null
    excluded_column_names = length(var.grants[each.value.label].without_columns) > 0 ? var.grants[each.value.label].without_columns : null
  }

  depends_on = [terraform_data.principals]
}

resource "aws_lakeformation_data_cells_filter" "this" {
  for_each = local.row_filters

  table_data {
    table_catalog_id = local.grant_catalog_ids[each.value.label]
    database_name    = var.grants[each.value.label].database
    table_name       = each.value.table
    name             = "${local.rendered_name}-${each.value.label}"
    column_names     = length(var.grants[each.value.label].columns) > 0 ? var.grants[each.value.label].columns : null

    dynamic "column_wildcard" {
      for_each = length(var.grants[each.value.label].columns) > 0 ? [] : [var.grants[each.value.label].without_columns]

      content {
        excluded_column_names = length(column_wildcard.value) > 0 ? column_wildcard.value : null
      }
    }

    row_filter {
      filter_expression = var.grants[each.value.label].rows
    }
  }
}

resource "aws_lakeformation_permissions" "rows" {
  for_each = local.row_grants

  principal                     = each.value.principal
  permissions                   = ["SELECT"]
  permissions_with_grant_option = var.grants[each.value.label].can_grant ? ["SELECT"] : []

  data_cells_filter {
    table_catalog_id = aws_lakeformation_data_cells_filter.this[each.value.filter].table_data[0].table_catalog_id
    database_name    = aws_lakeformation_data_cells_filter.this[each.value.filter].table_data[0].database_name
    table_name       = aws_lakeformation_data_cells_filter.this[each.value.filter].table_data[0].table_name
    name             = aws_lakeformation_data_cells_filter.this[each.value.filter].table_data[0].name
  }

  depends_on = [terraform_data.principals]
}

resource "aws_lakeformation_permissions" "data_tags" {
  for_each = local.tag_grants

  principal                     = each.value.principal
  permissions                   = each.value.permissions
  permissions_with_grant_option = var.grants[each.value.label].can_grant ? each.value.permissions : []

  lf_tag_policy {
    catalog_id    = local.account_id
    resource_type = each.value.type

    dynamic "expression" {
      for_each = var.grants[each.value.label].data_tags

      content {
        key    = expression.key
        values = expression.value
      }
    }
  }

  depends_on = [terraform_data.principals, aws_lakeformation_lf_tag.this]
}

resource "aws_lakeformation_opt_in" "this" {
  for_each = local.opt_ins

  principal {
    data_lake_principal_identifier = each.value.principal
  }

  resource_data {
    dynamic "database" {
      for_each = local.grant_kinds[each.value.label] == "database" ? [var.grants[each.value.label].database] : []

      content {
        catalog_id = local.grant_catalog_ids[each.value.label]
        name       = database.value
      }
    }

    dynamic "table" {
      for_each = local.grant_kinds[each.value.label] == "database" ? [] : [var.grants[each.value.label].database]

      content {
        catalog_id    = local.grant_catalog_ids[each.value.label]
        database_name = table.value
        name          = each.value.table
        wildcard      = each.value.table == null ? true : null
      }
    }
  }

  depends_on = [
    aws_lakeformation_permissions.database, aws_lakeformation_permissions.tables, aws_lakeformation_permissions.columns,
    aws_lakeformation_permissions.rows, aws_lakeformation_resource.this,
  ]
}
