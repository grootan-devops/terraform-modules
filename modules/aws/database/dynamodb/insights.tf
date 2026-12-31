resource "terraform_data" "insights_mode" {
  input = var.contributor_insights.mode
}

resource "aws_dynamodb_contributor_insights" "this" {
  for_each = local.insights

  table_name = aws_dynamodb_table.this.name
  index_name = each.value
  mode       = var.contributor_insights.mode

  lifecycle {
    replace_triggered_by = [terraform_data.insights_mode]
  }
}
