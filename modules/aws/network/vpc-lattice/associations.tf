resource "aws_vpclattice_service_network_service_association" "this" {
  for_each = local.joining_services

  service_network_identifier = aws_vpclattice_service_network.this[0].id
  service_identifier         = aws_vpclattice_service.this[each.key].id
  tags                       = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })

  depends_on = [aws_vpclattice_auth_policy.service_network, aws_vpclattice_auth_policy.service]
}

resource "aws_vpclattice_service_network_service_association" "other_network" {
  for_each = local.services_in_other_networks

  service_network_identifier = each.value.service_network_id
  service_identifier         = aws_vpclattice_service.this[each.value.service].id
  tags                       = merge(local.tags, { Name = "${local.rendered_name}-${replace(each.key, "/", "-")}" })

  depends_on = [aws_vpclattice_auth_policy.service]
}

resource "aws_vpclattice_service_network_service_association" "other_service" {
  for_each = local.other_services

  service_network_identifier = aws_vpclattice_service_network.this[0].id
  service_identifier         = each.value
  tags                       = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })

  depends_on = [aws_vpclattice_auth_policy.service_network]
}

resource "aws_vpclattice_service_network_resource_association" "this" {
  for_each = local.joining_resources

  service_network_identifier        = aws_vpclattice_service_network.this[0].id
  resource_configuration_identifier = aws_vpclattice_resource_configuration.this[each.key].id
  private_dns_enabled               = each.value.private_dns_enabled
  tags                              = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })

  depends_on = [aws_vpclattice_resource_configuration.member]
}

resource "aws_vpclattice_service_network_resource_association" "other_network" {
  for_each = local.resources_in_other_networks

  service_network_identifier        = each.value.service_network_id
  resource_configuration_identifier = aws_vpclattice_resource_configuration.this[each.value.resource].id
  private_dns_enabled               = each.value.private_dns_enabled
  tags                              = merge(local.tags, { Name = "${local.rendered_name}-${replace(each.key, "/", "-")}" })

  depends_on = [aws_vpclattice_resource_configuration.member]
}

resource "aws_vpclattice_service_network_resource_association" "other_resource" {
  for_each = local.other_resources

  service_network_identifier        = aws_vpclattice_service_network.this[0].id
  resource_configuration_identifier = each.value.id
  private_dns_enabled               = each.value.private_dns_enabled
  tags                              = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })
}
