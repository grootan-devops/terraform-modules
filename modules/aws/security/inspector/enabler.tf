resource "aws_inspector2_enabler" "this" {
  count = var.enabler.create ? 1 : 0

  account_ids    = var.enabler.account_ids
  resource_types = var.enabler.resource_types

  # A member account is associated before scanning is enabled for it, and scanning is disabled
  # before the association is removed.
  depends_on = [aws_inspector2_member_association.this]

  lifecycle {
    # Provider docs: account_ids holds either the calling (administrator) account alone, or member
    # accounts only. The provider cannot disable the administrator while members stay associated.
    precondition {
      condition     = length(var.enabler.account_ids) == 1 || !contains(var.enabler.account_ids, data.aws_caller_identity.current.account_id)
      error_message = "enabler.account_ids is ${jsonencode(var.enabler.account_ids)} and includes the calling account ${data.aws_caller_identity.current.account_id} with other accounts. Enable the calling account alone in one instance and member accounts in another instance."
    }
  }
}
