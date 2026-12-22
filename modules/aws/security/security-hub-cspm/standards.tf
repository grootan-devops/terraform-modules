resource "aws_securityhub_standards_subscription" "this" {
  for_each = var.standards

  standards_arn = each.key

  depends_on = [aws_securityhub_account.this]
}

# The provider adopts an existing control; it does not create one. Removing an override leaves the
# control in its last state, so restore a control by setting ENABLED before removing its key.
resource "aws_securityhub_standards_control" "this" {
  for_each = var.control_overrides

  standards_control_arn = each.key
  control_status        = each.value.control_status
  disabled_reason       = each.value.disabled_reason

  depends_on = [aws_securityhub_standards_subscription.this]
}
