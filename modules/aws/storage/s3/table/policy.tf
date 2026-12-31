resource "aws_s3tables_table_bucket_policy" "this" {
  count = local.create_bucket && length(var.replication_sources) + length(var.policy_statements) > 0 ? 1 : 0

  table_bucket_arn = local.bucket_arn
  resource_policy  = local.bucket_policy
}

resource "aws_s3tables_table_policy" "this" {
  for_each = local.table_policy_statements

  name             = aws_s3tables_table.this[each.key].name
  namespace        = aws_s3tables_table.this[each.key].namespace
  table_bucket_arn = local.bucket_arn

  resource_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      for sid, statement in each.value : merge(
        {
          Sid       = sid
          Effect    = "Allow"
          Principal = { AWS = statement.principals }
          Action    = statement.actions
          Resource  = aws_s3tables_table.this[each.key].arn
        },
        length(statement.conditions) == 0 ? {} : {
          Condition = {
            for test in distinct([for condition in statement.conditions : condition.test]) : test => {
              for variable, values in { for condition in statement.conditions : condition.variable => condition.values... if condition.test == test } :
              variable => distinct(flatten(values))
            }
          }
        },
      )
    ]
  })
}
