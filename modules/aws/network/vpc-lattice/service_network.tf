resource "aws_vpclattice_service_network" "this" {
  count = var.service_network == null ? 0 : 1

  name      = local.rendered_name
  auth_type = var.service_network.auth_type
  tags      = local.tags
}

resource "aws_vpclattice_auth_policy" "service_network" {
  count = var.service_network == null ? 0 : 1

  resource_identifier = aws_vpclattice_service_network.this[0].arn
  policy              = local.service_network_policy_json

  lifecycle {
    precondition {
      condition     = length(local.service_network_policy_json) <= 10240
      error_message = "The auth policy of the service network has ${length(local.service_network_policy_json)} characters. AWS allows 10 KB. Use access.organization_ids or access.account_ids instead of many roles."
    }
  }
}

resource "aws_vpclattice_service_network_vpc_association" "this" {
  for_each = local.vpcs

  service_network_identifier = aws_vpclattice_service_network.this[0].id
  vpc_identifier             = each.value.vpc_id
  security_group_ids         = each.value.security_group_ids
  private_dns_enabled        = each.value.private_dns.enabled
  tags                       = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })

  dynamic "dns_options" {
    for_each = each.value.private_dns.enabled ? [each.value.private_dns] : []

    content {
      private_dns_preference        = dns_options.value.preference
      private_dns_specified_domains = length(dns_options.value.domains) > 0 ? dns_options.value.domains : null
    }
  }
}
