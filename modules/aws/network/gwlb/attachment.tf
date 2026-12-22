resource "aws_lb_target_group_attachment" "this" {
  for_each = var.attachments

  target_group_arn  = aws_lb_target_group.this[each.value.target_group].arn
  target_id         = each.value.target_id
  availability_zone = each.value.availability_zone
}
