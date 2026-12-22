resource "aws_s3tables_namespace" "this" {
  for_each = var.namespaces

  namespace        = each.value
  table_bucket_arn = aws_s3tables_table_bucket.this.arn
}
