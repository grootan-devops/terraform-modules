resource "aws_route53_resolver_rule" "this" {
  for_each = var.rules

  name                 = "${local.rendered_name}-${each.key}"
  domain_name          = each.value.domain_name
  rule_type            = each.value.type
  resolver_endpoint_id = each.value.type == "FORWARD" ? aws_route53_resolver_endpoint.this["outbound"].id : null

  dynamic "target_ip" {
    for_each = each.value.target_ips

    content {
      ip       = target_ip.value.ip
      ipv6     = target_ip.value.ipv6
      port     = target_ip.value.port
      protocol = target_ip.value.protocol
    }
  }

  tags = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })
}

# Module rules and shared rules, keyed <rule key>/<vpc key>. A rule with "." or a wrong target breaks
# DNS for every VPC it is associated with, so associations are only those the caller lists.
resource "aws_route53_resolver_rule_association" "this" {
  for_each = local.rule_associations

  name             = "${local.rendered_name}-${each.value.rule_key}"
  resolver_rule_id = each.value.shared ? data.aws_route53_resolver_rule.shared[each.value.rule_key].id : aws_route53_resolver_rule.this[each.value.rule_key].id
  vpc_id           = each.value.vpc_id
}

# Warning only: AWS warns that a forwarding rule associated with the VPC that hosts an inbound endpoint
# can loop, and whether it does depends on DNS servers outside AWS.
check "forwarding_loop" {
  assert {
    # The length guard keeps the result known at plan when network.vpc_id is not yet known.
    condition     = !var.inbound.create || !anytrue([for rule in values(var.rules) : rule.type == "FORWARD" && (length(rule.vpc_ids) == 0 ? false : contains(values(rule.vpc_ids), var.network.vpc_id))])
    error_message = "FORWARD rules ${jsonencode([for key, rule in var.rules : key if rule.type == "FORWARD" && (length(rule.vpc_ids) == 0 ? false : contains(values(rule.vpc_ids), var.network.vpc_id))])} are associated with ${var.network.vpc_id}, which hosts the inbound endpoint. If a target DNS server forwards one of these domains back to the inbound endpoint, queries loop until they time out. Confirm the targets do not forward these domains back, or associate the rules with other VPCs only."
  }
}
