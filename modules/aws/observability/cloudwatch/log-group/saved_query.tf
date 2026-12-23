resource "aws_cloudwatch_query_definition" "this" {
  for_each = var.saved_queries

  name            = "${local.rendered_name}/${each.key}"
  query_string    = each.value
  log_group_names = [aws_cloudwatch_log_group.this.name]
}
