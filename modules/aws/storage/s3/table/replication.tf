module "replication_role" {
  source = "../../../security/iam/role"
  count  = local.create_replication_role ? 1 : 0

  application              = var.application
  environment              = var.environment
  name                     = "${var.name}-s3tables-replication-${data.aws_region.current.region}"
  description              = "Lets S3 Tables replicate the tables of one table bucket."
  tags                     = var.tags
  trusted_services         = ["replication.s3tables.amazonaws.com"]
  managed_policy_arns      = var.replication.managed_policy_arns
  permissions_boundary_arn = var.replication.permissions_boundary_arn

  inline_policies = {
    replicate-tables = { statements = local.replication_role_statements }
  }
}

resource "aws_s3tables_table_bucket_replication" "this" {
  count = length(local.bucket_destinations) > 0 ? 1 : 0

  table_bucket_arn = local.bucket_arn
  role             = local.replication_role_arn

  rule {
    dynamic "destination" {
      for_each = local.bucket_destinations

      content {
        destination_table_bucket_arn = destination.value.table_bucket_arn
      }
    }
  }

  depends_on = [module.replication_role]
}

resource "aws_s3tables_table_replication" "this" {
  for_each = local.table_destinations

  table_arn = aws_s3tables_table.this[each.key].arn
  role      = local.replication_role_arn

  rule {
    dynamic "destination" {
      for_each = each.value

      content {
        destination_table_bucket_arn = local.destinations[destination.value].table_bucket_arn
      }
    }
  }

  depends_on = [module.replication_role]
}
