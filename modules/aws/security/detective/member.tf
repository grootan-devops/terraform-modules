resource "aws_detective_member" "this" {
  for_each = var.members

  graph_arn                  = local.graph_arn
  account_id                 = each.key
  email_address              = each.value.email_address
  message                    = each.value.message
  disable_email_notification = each.value.disable_email_notification
}
