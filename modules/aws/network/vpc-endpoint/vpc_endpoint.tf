resource "aws_vpc_endpoint" "this" {
  for_each = var.endpoints

  vpc_id            = var.vpc_id
  vpc_endpoint_type = each.value.type

  service_name               = contains(["Interface", "GatewayLoadBalancer"], each.value.type) ? local.service_names[each.key] : null
  service_region             = each.value.service_region
  resource_configuration_arn = each.value.resource_configuration == null ? null : each.value.resource_configuration.arn
  service_network_arn        = each.value.service_network == null ? null : each.value.service_network.arn

  subnet_ids = each.value.subnet_ids != null ? each.value.subnet_ids : var.subnet_ids
  security_group_ids = each.value.type == "GatewayLoadBalancer" ? null : (
    length(each.value.security_group_ids) > 0 ? values(each.value.security_group_ids) :
    length(var.security_group.ids) > 0 ? values(var.security_group.ids) :
    [module.security_group[0].id]
  )

  policy              = local.policies[each.key]
  private_dns_enabled = local.private_dns_enabled[each.key]
  ip_address_type     = each.value.ip_address_type
  auto_accept         = each.value.auto_accept

  dynamic "dns_options" {
    for_each = [
      for options in [local.dns_options[each.key]] : options
      if anytrue([options.record_ip_type != null, options.inbound_only != null, options.preference != null])
    ]

    content {
      dns_record_ip_type                             = dns_options.value.record_ip_type
      private_dns_only_for_inbound_resolver_endpoint = dns_options.value.inbound_only
      private_dns_preference                         = dns_options.value.preference
      private_dns_specified_domains                  = dns_options.value.domains
    }
  }

  dynamic "subnet_configuration" {
    for_each = each.value.fixed_ips

    content {
      subnet_id = subnet_configuration.value.subnet_id
      ipv4      = subnet_configuration.value.ipv4
      ipv6      = subnet_configuration.value.ipv6
    }
  }

  tags = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })
}
