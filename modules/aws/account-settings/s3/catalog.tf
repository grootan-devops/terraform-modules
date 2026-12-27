resource "aws_glue_catalog" "s3_tables" {
  count = var.s3_tables_catalog.create ? 1 : 0

  name                                  = "s3tablescatalog"
  description                           = "S3 table buckets of this account and Region for analytics services."
  allow_full_table_external_data_access = var.s3_tables_catalog.external_engine_access ? "True" : "False"
  tags                                  = local.tags

  federated_catalog {
    identifier      = local.s3_tables_arn
    connection_name = "aws:s3tables"
  }

  dynamic "create_database_default_permissions" {
    for_each = local.lake_formation ? [] : ["IAM_ALLOWED_PRINCIPALS"]

    content {
      permissions = ["ALL"]

      principal {
        data_lake_principal_identifier = create_database_default_permissions.value
      }
    }
  }

  dynamic "create_table_default_permissions" {
    for_each = local.lake_formation ? [] : ["IAM_ALLOWED_PRINCIPALS"]

    content {
      permissions = ["ALL"]

      principal {
        data_lake_principal_identifier = create_table_default_permissions.value
      }
    }
  }

  lifecycle {
    ignore_changes = [description]

    precondition {
      condition     = local.lake_formation || contains(local.s3_tables_iam_access_regions, data.aws_region.current.region)
      error_message = "${local.rendered_name}: in ${data.aws_region.current.region} the S3 Tables catalog also needs Lake Formation. Set s3_tables_catalog.lake_formation.create = true."
    }
  }

  depends_on = [aws_lakeformation_resource.s3_tables]
}
