resource "aws_organizations_account" "this" {
  for_each = var.accounts

  name                       = coalesce(each.value.name, each.key)
  email                      = each.value.email
  parent_id                  = each.value.ou == null ? local.root_id : local.units[each.value.ou].id
  role_name                  = each.value.role_name
  iam_user_access_to_billing = each.value.billing_access ? "ALLOW" : "DENY"
  close_on_deletion          = each.value.close_on_deletion
  tags                       = merge(var.tags, each.value.tags, local.governance_tags, { Name = coalesce(each.value.name, each.key) })

  lifecycle {
    ignore_changes = [role_name, iam_user_access_to_billing]

    precondition {
      condition     = lower(each.value.email) != lower(coalesce(local.management_email, "unknown"))
      error_message = "accounts[\"${each.key}\"].email ${each.value.email} belongs to the management account. Use another address."
    }
  }
}
