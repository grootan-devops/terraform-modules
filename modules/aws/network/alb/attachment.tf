resource "aws_lb_target_group_attachment" "this" {
  for_each = local.targets

  target_group_arn  = aws_lb_target_group.this[each.value.target_group_key].arn
  target_id         = each.value.target_id
  port              = each.value.port
  availability_zone = each.value.availability_zone

  # Registering a Lambda target fails until the load balancer may invoke the function.
  depends_on = [aws_lambda_permission.this]
}
