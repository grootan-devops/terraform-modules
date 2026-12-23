resource "aws_vpclattice_resource_configuration" "this" {
  for_each = local.resources

  name                                           = "${local.rendered_name}-${each.key}"
  type                                           = local.resource_types[each.key]
  resource_gateway_identifier                    = aws_vpclattice_resource_gateway.this[each.value.gateway].id
  protocol                                       = each.value.rds == null ? "TCP" : null
  port_ranges                                    = each.value.rds == null ? each.value.port_ranges : null
  allow_association_to_shareable_service_network = each.value.allow_shareable_service_networks
  custom_domain_name                             = try(each.value.custom_domain.name, null)
  domain_verification_id                         = try(each.value.custom_domain.verification, null) != null ? aws_vpclattice_domain_verification.this[each.value.custom_domain.verification].id : try(each.value.custom_domain.verification_id, null)
  tags                                           = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })

  dynamic "resource_configuration_definition" {
    for_each = each.value.members == null ? [each.value] : []

    content {
      dynamic "arn_resource" {
        for_each = each.value.rds == null ? [] : [each.value.rds]

        content {
          arn = arn_resource.value.arn
        }
      }

      dynamic "dns_resource" {
        for_each = each.value.dns == null ? [] : [each.value.dns]

        content {
          domain_name     = dns_resource.value.domain_name
          ip_address_type = dns_resource.value.ip_address_type
        }
      }

      dynamic "ip_resource" {
        for_each = each.value.ip == null ? [] : [each.value.ip]

        content {
          ip_address = ip_resource.value.address
        }
      }
    }
  }

  depends_on = [aws_route53_record.verification]
}

resource "aws_vpclattice_resource_configuration" "member" {
  for_each = local.members

  name                            = each.value.name
  type                            = "CHILD"
  resource_configuration_group_id = aws_vpclattice_resource_configuration.this[each.value.group].id
  port_ranges                     = each.value.port_ranges
  tags                            = merge(local.tags, { Name = each.value.name })

  resource_configuration_definition {
    dynamic "dns_resource" {
      for_each = each.value.dns == null ? [] : [each.value.dns]

      content {
        domain_name     = dns_resource.value.domain_name
        ip_address_type = dns_resource.value.ip_address_type
      }
    }

    dynamic "ip_resource" {
      for_each = each.value.ip == null ? [] : [each.value.ip]

      content {
        ip_address = ip_resource.value.address
      }
    }
  }
}
