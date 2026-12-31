resource "aws_cloudwatch_log_index_policy" "this" {
  count = var.index_policy.create ? 1 : 0

  log_group_name  = aws_cloudwatch_log_group.this.name
  policy_document = local.index_policy_json
}
