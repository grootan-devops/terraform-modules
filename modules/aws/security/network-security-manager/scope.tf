resource "aws_networksecuritymanager_scope" "this" {
  for_each = var.scopes

  name        = local.names.scopes[each.key]
  description = each.value.description
  tags        = merge(var.tags, local.governance_tags, { Name = local.names.scopes[each.key] })

  scope_configuration {
    account_filter {
      include_all = length(each.value.account_ids) == 0 && length(each.value.organizational_units) == 0

      dynamic "include" {
        for_each = length(each.value.account_ids) == 0 && length(each.value.organizational_units) == 0 ? [] : [1]

        content {
          account_ids          = each.value.account_ids
          organizational_units = each.value.organizational_units
        }
      }
    }

    resource_scope {
      resource_type = each.value.resource_type

      include {
        explicit_arns = each.value.vpc_arns
      }
    }
  }
}
