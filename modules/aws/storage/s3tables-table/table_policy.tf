resource "aws_s3tables_table_policy" "this" {
  for_each = var.table_policy.create ? {
    this = local.table_policy
  } : {}

  name             = aws_s3tables_table.this.name
  namespace        = aws_s3tables_table.this.namespace
  table_bucket_arn = aws_s3tables_table.this.table_bucket_arn
  resource_policy  = each.value

  lifecycle {
    # Known at plan time: the size comes from the policy rendered with a placeholder table ID.
    precondition {
      condition     = local.table_policy_plan_size <= 20480
      error_message = "The rendered table policy is ${local.table_policy_plan_size} bytes. Allowed: at most 20480 (20 KB, the S3 Tables policy limit). Reduce readers, writers or statements."
    }
  }
}
