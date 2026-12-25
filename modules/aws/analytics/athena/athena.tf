resource "terraform_data" "identity_center" {
  input = var.identity_center == null ? "" : var.identity_center.instance_arn
}

#trivy:ignore:AWS-0006
resource "aws_athena_workgroup" "this" {
  name          = local.rendered_name
  description   = "Queries of ${local.rendered_name}."
  state         = var.enabled ? "ENABLED" : "DISABLED"
  force_destroy = var.force_destroy
  tags          = local.tags

  configuration {
    enforce_workgroup_configuration    = true
    publish_cloudwatch_metrics_enabled = true
    bytes_scanned_cutoff_per_query     = var.max_scan_gb == null ? null : ceil(var.max_scan_gb * 1073741824)
    requester_pays_enabled             = var.requester_pays
    execution_role                     = var.identity_center == null ? null : var.identity_center.role.arn

    engine_version {
      selected_engine_version = var.engine_version
    }

    managed_query_results_configuration {
      enabled = var.results == null

      dynamic "encryption_configuration" {
        for_each = var.results == null && var.encryption == "customer_key" ? data.aws_kms_key.this : []

        content {
          kms_key = encryption_configuration.value.arn
        }
      }
    }

    dynamic "result_configuration" {
      for_each = var.results == null ? [] : [var.results]

      content {
        output_location       = "s3://${local.results_bucket}/${local.results_prefix}"
        expected_bucket_owner = coalesce(result_configuration.value.account_id, local.account_id)

        encryption_configuration {
          encryption_option = var.encryption == "customer_key" ? "SSE_KMS" : "SSE_S3"
          kms_key_arn       = var.encryption == "customer_key" ? data.aws_kms_key.this[0].arn : null
        }
      }
    }

    dynamic "identity_center_configuration" {
      for_each = var.identity_center == null ? [] : [var.identity_center]

      content {
        enable_identity_center       = true
        identity_center_instance_arn = identity_center_configuration.value.instance_arn
      }
    }

    dynamic "query_results_s3_access_grants_configuration" {
      for_each = try(var.identity_center.access_grants, false) ? ["on"] : []

      content {
        authentication_type      = "DIRECTORY_IDENTITY"
        create_user_level_prefix = true
        enable_s3_access_grants  = true
      }
    }
  }

  lifecycle {
    replace_triggered_by = [terraform_data.identity_center]
  }
}

resource "aws_athena_named_query" "this" {
  for_each = var.saved_queries

  name        = each.key
  workgroup   = aws_athena_workgroup.this.name
  database    = each.value.database
  query       = each.value.query
  description = each.value.description
}

resource "aws_athena_prepared_statement" "this" {
  for_each = var.prepared_statements

  name            = each.key
  workgroup       = aws_athena_workgroup.this.name
  query_statement = each.value.query
  description     = each.value.description
}

resource "aws_athena_data_catalog" "this" {
  for_each = var.data_catalogs

  name        = each.key
  description = coalesce(each.value.description, "Made by ${local.rendered_name}.")
  type        = each.value.function_arn == null ? "GLUE" : "LAMBDA"
  parameters  = each.value.function_arn == null ? { "catalog-id" = each.value.glue_catalog_id } : { function = each.value.function_arn }
  tags        = merge(local.tags, { Name = each.key })
}
