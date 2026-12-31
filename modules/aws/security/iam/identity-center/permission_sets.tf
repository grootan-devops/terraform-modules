resource "aws_ssoadmin_permission_set" "this" {
  for_each = var.permission_sets

  instance_arn     = local.instance_arn
  name             = each.key
  description      = each.value.description
  session_duration = "PT${each.value.session_hours}H"
  relay_state      = each.value.relay_state
  tags             = merge(var.tags, each.value.tags, local.governance_tags, { Name = "${local.rendered_name}-${each.key}" })
}

resource "aws_ssoadmin_managed_policy_attachment" "this" {
  for_each = local.managed_policies

  instance_arn       = local.instance_arn
  permission_set_arn = aws_ssoadmin_permission_set.this[each.value.set].arn
  managed_policy_arn = each.value.arn

  lifecycle {
    precondition {
      condition     = split(":", each.value.arn)[1] == data.aws_partition.current.partition
      error_message = "permission_sets[\"${each.value.set}\"] has ${each.value.arn}. It must be in the current partition ${data.aws_partition.current.partition}."
    }
  }
}

resource "aws_ssoadmin_customer_managed_policy_attachment" "this" {
  for_each = local.customer_managed_policies

  instance_arn       = local.instance_arn
  permission_set_arn = aws_ssoadmin_permission_set.this[each.value.set].arn

  customer_managed_policy_reference {
    name = each.value.name
    path = each.value.path
  }
}

resource "aws_ssoadmin_permission_set_inline_policy" "this" {
  for_each = local.inline_policies

  instance_arn       = local.instance_arn
  permission_set_arn = aws_ssoadmin_permission_set.this[each.key].arn
  inline_policy      = each.value

  lifecycle {
    precondition {
      condition     = length(replace(each.value, "/\\s/", "")) <= 10240 && length(each.value) <= 32768
      error_message = "The inline policy of permission_sets[\"${each.key}\"] has ${length(replace(each.value, "/\\s/", ""))} characters without white space and ${length(each.value)} with it. Allowed: 10,240 and 32,768. Move some to customer_managed_policies."
    }
  }
}

resource "aws_ssoadmin_permissions_boundary_attachment" "this" {
  for_each = { for name, set in var.permission_sets : name => set.permissions_boundary if set.permissions_boundary != null }

  instance_arn       = local.instance_arn
  permission_set_arn = aws_ssoadmin_permission_set.this[each.key].arn

  permissions_boundary {
    managed_policy_arn = each.value.managed_policy_arn

    dynamic "customer_managed_policy_reference" {
      for_each = each.value.customer_managed_policy != null ? [each.value.customer_managed_policy] : []

      content {
        name = customer_managed_policy_reference.value.name
        path = customer_managed_policy_reference.value.path
      }
    }
  }
}

resource "aws_ssoadmin_account_assignment" "this" {
  for_each = local.account_assignments

  instance_arn       = local.instance_arn
  permission_set_arn = local.permission_set_arns[each.value.set]
  principal_type     = each.value.type
  principal_id       = local.principal_ids[each.value.type][each.value.name]
  target_type        = "AWS_ACCOUNT"
  target_id          = lookup(var.accounts, each.value.account, each.value.account)

  depends_on = [
    aws_ssoadmin_managed_policy_attachment.this,
    aws_ssoadmin_customer_managed_policy_attachment.this,
    aws_ssoadmin_permission_set_inline_policy.this,
    aws_ssoadmin_permissions_boundary_attachment.this,
  ]
}
