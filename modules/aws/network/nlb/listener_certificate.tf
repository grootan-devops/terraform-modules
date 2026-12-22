resource "aws_lb_listener_certificate" "this" {
  for_each = local.listener_certificates

  listener_arn    = aws_lb_listener.this[each.value.listener].arn
  certificate_arn = each.value.certificate_arn
}
