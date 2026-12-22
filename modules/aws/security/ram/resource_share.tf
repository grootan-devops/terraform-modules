resource "aws_ram_resource_share" "this" {
  for_each = var.shares

  name                      = local.share_names[each.key]
  allow_external_principals = each.value.allow_external_principals
  permission_arns           = each.value.permission_arns

  resource_share_configuration {
    retain_sharing_on_account_leave_organization = each.value.retain_sharing_on_account_leave_organization
  }

  tags = local.share_tags[each.key]
}
