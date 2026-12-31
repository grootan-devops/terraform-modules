resource "aws_cloudwatch_log_metric_filter" "this" {
  for_each = var.metric_filters

  name                      = "${local.rendered_name}-${each.key}"
  log_group_name            = aws_cloudwatch_log_group.this.name
  pattern                   = each.value.pattern
  apply_on_transformed_logs = each.value.apply_on_transformed_logs

  metric_transformation {
    name          = each.value.metric_name
    namespace     = coalesce(each.value.metric_namespace, local.rendered_name)
    value         = each.value.metric_value
    default_value = each.value.default_value
    dimensions    = length(each.value.dimensions) > 0 ? each.value.dimensions : null
    unit          = each.value.unit
  }

  depends_on = [aws_cloudwatch_log_transformer.this]
}
