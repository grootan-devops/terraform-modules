resource "aws_s3tables_table_bucket_replication" "this" {
  for_each = var.bucket_replication.create ? {
    this = var.bucket_replication.destinations
  } : {}

  table_bucket_arn = var.source_table_bucket_arn
  role             = module.role.arn

  rule {
    dynamic "destination" {
      for_each = sort(tolist(each.value))

      content {
        destination_table_bucket_arn = var.destinations[destination.value].table_bucket_arn
      }
    }
  }
}

resource "aws_s3tables_table_replication" "this" {
  for_each = var.table_replications

  table_arn = each.value.table_arn
  role      = module.role.arn

  rule {
    dynamic "destination" {
      for_each = sort(tolist(each.value.destinations))

      content {
        destination_table_bucket_arn = var.destinations[destination.value].table_bucket_arn
      }
    }
  }
}
