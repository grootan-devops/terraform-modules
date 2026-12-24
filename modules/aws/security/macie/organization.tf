resource "aws_macie2_organization_admin_account" "this" {
  count = var.delegated_admin_account_id == null ? 0 : 1

  admin_account_id = var.delegated_admin_account_id

  depends_on = [aws_macie2_account.this]
}

resource "aws_macie2_organization_configuration" "this" {
  count = var.organization == null ? 0 : 1

  auto_enable = var.organization.auto_enable

  depends_on = [aws_macie2_account.this]
}

resource "aws_macie2_member" "this" {
  for_each = var.members

  account_id                            = each.value.account_id
  email                                 = each.value.email
  invite                                = each.value.invite ? true : null
  invitation_message                    = each.value.message
  invitation_disable_email_notification = each.value.invite ? false : null
  status                                = each.value.enabled ? "ENABLED" : "PAUSED"
  tags                                  = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })

  depends_on = [aws_macie2_account.this]
}

resource "aws_macie2_invitation_accepter" "this" {
  count = var.accept_invitation_from == null ? 0 : 1

  administrator_account_id = var.accept_invitation_from

  depends_on = [aws_macie2_account.this]
}
