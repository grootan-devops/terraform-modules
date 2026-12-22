# Classic invitation members, for accounts outside an AWS Organization. The member account must
# accept the invitation; acceptance is outside this module.
resource "aws_securityhub_member" "this" {
  for_each = var.members

  account_id = each.key
  email      = each.value.email
  invite     = each.value.invite

  depends_on = [aws_securityhub_account.this]
}
