resource "aws_eks_access_entry" "this" {
  for_each = var.access.entries

  cluster_name      = aws_eks_cluster.this.name
  principal_arn     = each.value.principal_arn
  type              = each.value.type
  user_name         = each.value.user_name
  kubernetes_groups = each.value.type == "STANDARD" ? each.value.kubernetes_groups : null

  tags = merge(var.tags, each.value.tags, local.governance_tags, { Name = "${local.rendered_name}-${each.key}" })

  lifecycle {
    precondition {
      condition     = each.value.type == "STANDARD" || split(":", each.value.principal_arn)[4] == data.aws_caller_identity.current.account_id
      error_message = "access.entries[\"${each.key}\"] has type ${each.value.type}, so principal_arn ${each.value.principal_arn} must be in the cluster's account ${data.aws_caller_identity.current.account_id}; only STANDARD entries may name another account."
    }

    precondition {
      condition     = split(":", each.value.principal_arn)[1] == data.aws_partition.current.partition
      error_message = "access.entries[\"${each.key}\"].principal_arn ${each.value.principal_arn} must be in the current partition ${data.aws_partition.current.partition}."
    }
  }
}

resource "aws_eks_access_policy_association" "this" {
  for_each = local.access_policy_associations

  cluster_name  = aws_eks_access_entry.this[each.value.entry_key].cluster_name
  principal_arn = aws_eks_access_entry.this[each.value.entry_key].principal_arn
  policy_arn    = each.value.policy_arn

  access_scope {
    type       = each.value.scope_type
    namespaces = each.value.scope_type == "namespace" ? each.value.namespaces : null
  }

  lifecycle {
    precondition {
      condition     = contains([for policy in data.aws_eks_access_policies.this.access_policies : policy.arn], each.value.policy_arn)
      error_message = "access.entries policy ${each.key} names ${each.value.policy_arn}, which is not an EKS access policy in this partition. Available: ${join(", ", [for policy in data.aws_eks_access_policies.this.access_policies : policy.name])}."
    }
  }
}
