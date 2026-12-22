resource "aws_lb_listener_certificate" "this" {
  for_each = local.listener_certificates

  listener_arn    = aws_lb_listener.this[each.value.listener_key].arn
  certificate_arn = each.value.certificate_arn

  lifecycle {
    precondition {
      condition     = split(":", each.value.certificate_arn)[3] == data.aws_region.current.region && split(":", each.value.certificate_arn)[4] == data.aws_caller_identity.current.account_id
      error_message = "listeners.${each.value.listener_key}.additional_certificate_arns: ${each.value.certificate_arn} is not in this account and Region (${data.aws_caller_identity.current.account_id}, ${data.aws_region.current.region}). Allowed: ACM certificates in the load balancer's account and Region."
    }
  }
}
