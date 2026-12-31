resource "aws_vpc_ipam_resource_discovery" "this" {
  count = var.resource_discovery != null ? 1 : 0

  description = var.description
  tags        = local.tags

  dynamic "operating_regions" {
    for_each = local.operating_regions

    content {
      region_name = operating_regions.value
    }
  }

  dynamic "organizational_unit_exclusion" {
    for_each = var.resource_discovery.excluded_organizational_units

    content {
      organizations_entity_path = organizational_unit_exclusion.value
    }
  }

  lifecycle {
    precondition {
      condition     = contains(local.operating_regions, data.aws_region.current.region)
      error_message = "operating_regions must contain ${data.aws_region.current.region}, the Region of the provider. Got: ${join(", ", local.operating_regions)}."
    }
  }
}

resource "aws_vpc_ipam_resource_discovery_association" "this" {
  for_each = var.enabled ? var.resource_discovery_ids : {}

  ipam_id                    = aws_vpc_ipam.this[0].id
  ipam_resource_discovery_id = each.value
  tags                       = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })
}
