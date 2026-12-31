resource "terraform_data" "default_access" {
  input = try(var.lake_formation.default_access, null)
}

resource "aws_lakeformation_data_lake_settings" "this" {
  count = var.lake_formation == null ? 0 : 1

  admins                                = var.lake_formation.admins
  read_only_admins                      = var.lake_formation.read_only_admins
  trusted_resource_owners               = sort(var.lake_formation.trusted_account_ids)
  allow_full_table_external_data_access = var.lake_formation.full_table_access_engines
  allow_external_data_filtering         = var.lake_formation.data_filtering != null
  external_data_filtering_allow_list    = var.lake_formation.data_filtering == null ? [] : var.lake_formation.data_filtering.account_ids
  authorized_session_tag_value_list     = var.lake_formation.data_filtering == null ? [] : var.lake_formation.data_filtering.session_tag_values

  parameters = merge(
    { CROSS_ACCOUNT_VERSION = tostring(var.lake_formation.cross_account_version) },
    { for name in ["SET_SOURCE_IDENTITY"] : name => "TRUE" if var.lake_formation.log_query_roles },
  )

  dynamic "create_database_default_permissions" {
    for_each = local.iam_default

    content {
      permissions = ["ALL"]
      principal   = create_database_default_permissions.value
    }
  }

  dynamic "create_table_default_permissions" {
    for_each = local.iam_default

    content {
      permissions = ["ALL"]
      principal   = create_table_default_permissions.value
    }
  }

  lifecycle {
    replace_triggered_by = [terraform_data.default_access]

    postcondition {
      condition     = var.lake_formation.default_access == "iam" || length(self.create_database_default_permissions) + length(self.create_table_default_permissions) == 0
      error_message = "Somebody turned on \"Use only IAM access control\" for new databases or tables outside of Terraform, and the provider does not repair this by itself. Run terraform apply -replace='<module>.aws_lakeformation_data_lake_settings.this[0]'."
    }
  }
}

resource "aws_lakeformation_identity_center_configuration" "this" {
  count = var.identity_center == null ? 0 : 1

  instance_arn = var.identity_center.instance_arn

  depends_on = [aws_lakeformation_data_lake_settings.this]
}
