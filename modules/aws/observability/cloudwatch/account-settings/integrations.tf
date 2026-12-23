resource "aws_observabilityadmin_s3_table_integration" "this" {
  count = var.s3_tables.create ? 1 : 0

  role_arn = var.s3_tables.role != null ? var.s3_tables.role.arn : module.role["s3-tables"].arn
  tags     = local.tags

  encryption {
    sse_algorithm = var.encryption == "customer_key" ? "aws:kms" : "AES256"
    kms_key_arn   = one(data.aws_kms_key.this[*].arn)
  }

  depends_on = [module.role]
}

resource "aws_cloudwatch_log_s3_table_integration_source" "this" {
  for_each = { for source in var.s3_tables.sources : "${source.name}/${source.type}" => source if var.s3_tables.create }

  integration_arn = aws_observabilityadmin_s3_table_integration.this[0].arn

  data_source {
    name = each.value.name
    type = each.value.type
  }
}
