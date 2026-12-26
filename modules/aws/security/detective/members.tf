resource "aws_detective_member" "this" {
  for_each = var.members

  graph_arn                  = aws_detective_graph.this[0].graph_arn
  account_id                 = each.key
  email_address              = each.value.email
  message                    = each.value.message
  disable_email_notification = !each.value.send_email

  lifecycle {
    precondition {
      condition     = each.key != data.aws_caller_identity.current.account_id
      error_message = "members must not contain this account (${data.aws_caller_identity.current.account_id}): the administrator is not its own member."
    }
  }
}

resource "aws_detective_invitation_accepter" "this" {
  count = var.accept_invitation_from == null ? 0 : 1

  graph_arn = var.accept_invitation_from.graph_arn
}
