resource "aws_vpc_ipam_organization_admin_account" "this" {
  count = var.delegated_admin_account_id != null ? 1 : 0

  delegated_admin_account_id = var.delegated_admin_account_id

  lifecycle {
    precondition {
      condition     = var.delegated_admin_account_id != data.aws_caller_identity.current.account_id
      error_message = "delegated_admin_account_id is ${coalesce(var.delegated_admin_account_id, "null")}, the account of this call. Run the call in the management account and name a member account: AWS does not allow the management account itself."
    }
  }
}

resource "aws_vpc_ipam" "this" {
  count = var.enabled ? 1 : 0

  description        = var.description
  tier               = var.tier
  metered_account    = var.metered_account
  enable_private_gua = var.allow_private_ipv6_gua
  tags               = local.tags

  dynamic "operating_regions" {
    for_each = local.operating_regions

    content {
      region_name = operating_regions.value
    }
  }

  lifecycle {
    precondition {
      condition     = length(local.plan_errors) == 0
      error_message = "The address plan has errors: ${join(" ", local.plan_errors)}"
    }

    precondition {
      condition     = contains(local.operating_regions, data.aws_region.current.region)
      error_message = "operating_regions must contain ${data.aws_region.current.region}, the Region of the provider, which is the home Region of the IPAM. Got: ${join(", ", local.operating_regions)}."
    }

    precondition {
      condition     = alltrue([for pool in values(local.pool_settings) : pool.locale == null || contains(local.operating_regions, coalesce(pool.locale, "none"))])
      error_message = "pools[*].locale must be one of operating_regions: ${join(", ", local.operating_regions)}. Invalid keys: ${join(", ", [for key, pool in local.pool_settings : key if !(pool.locale == null || contains(local.operating_regions, coalesce(pool.locale, "none")))])}."
    }

    precondition {
      condition     = var.tier == "advanced" || alltrue([for pool in values(local.pool_settings) : pool.locale == null || coalesce(pool.locale, "none") == data.aws_region.current.region])
      error_message = "pools[*].locale in another Region than ${data.aws_region.current.region} needs tier = \"advanced\", which is paid. Invalid keys: ${join(", ", [for key, pool in local.pool_settings : key if !(pool.locale == null || coalesce(pool.locale, "none") == data.aws_region.current.region)])}."
    }
  }
}

resource "aws_vpc_ipam_scope" "this" {
  for_each = var.enabled ? var.scopes : {}

  ipam_id     = aws_vpc_ipam.this[0].id
  description = each.value.description
  tags        = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })
}
