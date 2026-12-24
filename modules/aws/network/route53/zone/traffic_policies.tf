resource "aws_route53_traffic_policy" "this" {
  for_each = var.traffic_policies

  name     = "${local.rendered_name}-${each.key}"
  comment  = each.value.comment
  document = each.value.document
}

resource "aws_route53_traffic_policy_instance" "this" {
  for_each = local.policy_records

  hosted_zone_id         = local.zone_id
  name                   = each.value.fqdn
  ttl                    = each.value.ttl
  traffic_policy_id      = aws_route53_traffic_policy.this[each.value.policy].id
  traffic_policy_version = aws_route53_traffic_policy.this[each.value.policy].version
}
