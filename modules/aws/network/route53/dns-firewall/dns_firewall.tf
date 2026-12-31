resource "aws_route53_resolver_firewall_domain_list" "this" {
  for_each = local.domains

  name    = "${local.rendered_name}-${replace(each.key, "/", "-")}"
  domains = each.value
  tags    = merge(local.tags, { Name = "${local.rendered_name}-${replace(each.key, "/", "-")}" })
}

resource "aws_route53_resolver_firewall_rule_group" "this" {
  for_each = var.rule_groups

  name = "${local.rendered_name}-${each.key}"
  tags = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })
}

resource "aws_route53_resolver_firewall_rule" "this" {
  for_each = local.rules

  name                   = "${local.rendered_name}-${replace(each.key, "/", "-")}"
  firewall_rule_group_id = aws_route53_resolver_firewall_rule_group.this[each.value.group].id
  priority               = each.value.priority
  action                 = each.value.action

  firewall_domain_list_id            = each.value.domains != null ? aws_route53_resolver_firewall_domain_list.this[each.key].id : each.value.domain_list_id
  firewall_domain_redirection_action = each.value.threat != null ? null : each.value.trust_redirection ? "TRUST_REDIRECTION_DOMAIN" : "INSPECT_REDIRECTION_DOMAIN"
  q_type                             = each.value.query_type

  dns_threat_protection = each.value.threat
  confidence_threshold  = each.value.confidence

  block_response          = each.value.action == "BLOCK" ? coalesce(each.value.block_response, "NODATA") : null
  block_override_dns_type = each.value.block_override != null ? "CNAME" : null
  block_override_domain   = try(each.value.block_override.domain, null)
  block_override_ttl      = try(each.value.block_override.ttl, null)
}
