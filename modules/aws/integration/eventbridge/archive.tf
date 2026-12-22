resource "aws_cloudwatch_event_archive" "this" {
  for_each = var.archives

  name               = "${local.rendered_name}-${each.key}"
  event_source_arn   = aws_cloudwatch_event_bus.this[0].arn
  description        = each.value.description
  event_pattern      = each.value.event_pattern
  retention_days     = each.value.retention_days
  kms_key_identifier = data.aws_kms_key.this.arn
}
