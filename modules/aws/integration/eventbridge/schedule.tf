resource "aws_scheduler_schedule" "this" {
  for_each = var.schedules

  name                         = "${local.rendered_name}-${each.key}"
  group_name                   = "default"
  description                  = each.value.description
  schedule_expression          = each.value.schedule_expression
  schedule_expression_timezone = each.value.schedule_expression_timezone
  state                        = each.value.state
  kms_key_arn                  = data.aws_kms_key.this.arn

  flexible_time_window {
    mode = "OFF"
  }

  target {
    arn      = each.value.target_arn
    role_arn = each.value.role_arn
    input    = each.value.input
  }
}
