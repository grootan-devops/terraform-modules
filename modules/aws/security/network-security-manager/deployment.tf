resource "aws_networksecuritymanager_deployment" "this" {
  for_each = var.deployments

  name        = local.names.deployments[each.key]
  description = each.value.description
  scope_arn   = try(aws_networksecuritymanager_scope.this[each.value.scope].arn, "")
  policy_arns = [for key in sort(tolist(each.value.policies)) : aws_networksecuritymanager_policy.this[key].arn if contains(keys(var.policies), key)]
  tags        = merge(var.tags, local.governance_tags, { Name = local.names.deployments[each.key] })

  configuration {
    enable_cross_account_visibility = each.value.enable_cross_account_visibility
  }

  lifecycle {
    precondition {
      condition     = contains(keys(var.scopes), each.value.scope)
      error_message = "Deployment ${each.key} names scope ${each.value.scope}, which is not a key of scopes."
    }
    precondition {
      condition     = alltrue([for key in each.value.policies : contains(keys(var.policies), key)])
      error_message = "Deployment ${each.key} lists policy keys ${jsonencode(tolist(each.value.policies))}, but policies has ${jsonencode(keys(var.policies))}."
    }
  }
}
