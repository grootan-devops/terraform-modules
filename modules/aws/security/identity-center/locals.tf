locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  # Per-set tags: caller tags, the set's tags, then governance tags; Name gets the set key appended.
  permission_set_tags = {
    for set_key, set in var.permission_sets : set_key => merge(var.tags, set.tags, local.governance_tags, { Name = "${local.rendered_name}-${set_key}" })
  }

  # The data source postcondition guarantees exactly one element when the lookup runs.
  instance_arn      = var.instance_arn != null ? var.instance_arn : try(data.aws_ssoadmin_instances.this[0].arns[0], null)
  identity_store_id = var.instance_arn != null ? null : try(data.aws_ssoadmin_instances.this[0].identity_store_ids[0], null)

  managed_policy_attachments = merge([
    for set_key, set in var.permission_sets : {
      for policy_arn in set.managed_policy_arns : "${set_key}/${policy_arn}" => {
        permission_set_key = set_key
        managed_policy_arn = policy_arn
      }
    }
  ]...)

  customer_managed_policy_attachments = merge([
    for set_key, set in var.permission_sets : {
      for policy in set.customer_managed_policies : "${set_key}/${policy.name}" => {
        permission_set_key = set_key
        name               = policy.name
        path               = policy.path
      }
    }
  ]...)

  inline_policies = {
    for set_key, set in var.permission_sets : set_key => set.inline_policy if set.inline_policy != null
  }

  permissions_boundaries = {
    for set_key, set in var.permission_sets : set_key => set.permissions_boundary if set.permissions_boundary != null
  }

  # A key lives in one map only: the existing_permission_set_arns validation rejects overlap.
  permission_set_arns = merge(
    var.existing_permission_set_arns,
    { for set_key, set in aws_ssoadmin_permission_set.this : set_key => set.arn },
  )
}
