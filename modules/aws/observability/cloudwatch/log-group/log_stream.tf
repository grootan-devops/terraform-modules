resource "aws_cloudwatch_log_stream" "this" {
  for_each = var.log_streams

  name           = each.key
  log_group_name = aws_cloudwatch_log_group.this.name
}
