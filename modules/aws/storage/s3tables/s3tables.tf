resource "aws_s3tables_table_bucket" "this" {
  name          = local.rendered_name
  force_destroy = var.table_bucket.force_destroy

  # Both settings are Optional and Computed in the provider. The module always sets them, so a
  # change made outside Terraform is reverted on the next apply. A key change applies only to
  # tables created afterwards.
  encryption_configuration = {
    sse_algorithm = "aws:kms"
    kms_key_arn   = data.aws_kms_key.this.arn
  }

  maintenance_configuration = {
    iceberg_unreferenced_file_removal = {
      status = var.table_bucket.maintenance.unreferenced_file_removal.status
      settings = {
        unreferenced_days = var.table_bucket.maintenance.unreferenced_file_removal.unreferenced_days
        non_current_days  = var.table_bucket.maintenance.unreferenced_file_removal.non_current_days
      }
    }
  }

  tags = local.tags
}
