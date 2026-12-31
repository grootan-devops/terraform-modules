resource "aws_eks_addon" "first" {
  for_each = { for key, addon in local.addon_settings : key => addon if local.addons[key].stage == "first" }

  cluster_name                = aws_eks_cluster.this.name
  addon_name                  = each.value.name
  addon_version               = each.value.version
  configuration_values        = each.value.values
  preserve                    = each.value.preserve ? true : null
  resolve_conflicts_on_create = "OVERWRITE"
  resolve_conflicts_on_update = "OVERWRITE"
  tags                        = local.tags

  dynamic "namespace_config" {
    for_each = each.value.namespace[*]

    content {
      namespace = namespace_config.value
    }
  }

  dynamic "pod_identity_association" {
    for_each = each.value.service_accounts

    content {
      service_account = pod_identity_association.value
      role_arn        = module.addon_role[each.key].arn
    }
  }

  depends_on = [module.addon_role]
}

resource "aws_eks_addon" "main" {
  for_each = { for key, addon in local.addon_settings : key => addon if local.addons[key].stage == "main" }

  cluster_name                = aws_eks_cluster.this.name
  addon_name                  = each.value.name
  addon_version               = each.value.version
  configuration_values        = each.value.values
  preserve                    = each.value.preserve ? true : null
  resolve_conflicts_on_create = "OVERWRITE"
  resolve_conflicts_on_update = "OVERWRITE"
  tags                        = local.tags

  dynamic "namespace_config" {
    for_each = each.value.namespace[*]

    content {
      namespace = namespace_config.value
    }
  }

  dynamic "pod_identity_association" {
    for_each = each.value.service_accounts

    content {
      service_account = pod_identity_association.value
      role_arn        = module.addon_role[each.key].arn
    }
  }

  depends_on = [module.addon_role, aws_eks_node_group.this]
}

resource "aws_eks_addon" "last" {
  for_each = { for key, addon in local.addon_settings : key => addon if local.addons[key].stage == "last" }

  cluster_name                = aws_eks_cluster.this.name
  addon_name                  = each.value.name
  addon_version               = each.value.version
  configuration_values        = each.value.values
  preserve                    = each.value.preserve ? true : null
  resolve_conflicts_on_create = "OVERWRITE"
  resolve_conflicts_on_update = "OVERWRITE"
  tags                        = local.tags

  dynamic "namespace_config" {
    for_each = each.value.namespace[*]

    content {
      namespace = namespace_config.value
    }
  }

  dynamic "pod_identity_association" {
    for_each = each.value.service_accounts

    content {
      service_account = pod_identity_association.value
      role_arn        = module.addon_role[each.key].arn
    }
  }

  depends_on = [module.addon_role, aws_eks_addon.main]
}
