resource "aws_backup_vault_notifications" "this" {
  # Keyed like the vault; a variable validation allows notifications only with vault.create = true.
  for_each = var.notifications.create ? aws_backup_vault.this : {}

  backup_vault_name   = each.value.name
  sns_topic_arn       = var.notifications.topic_arn
  backup_vault_events = var.notifications.events

  lifecycle {
    precondition {
      condition     = split(":", var.notifications.topic_arn)[4] == data.aws_caller_identity.current.account_id
      error_message = "notifications.topic_arn ${var.notifications.topic_arn} is in account ${split(":", var.notifications.topic_arn)[4]}. Allowed: a topic in the caller's account ${data.aws_caller_identity.current.account_id}."
    }
    precondition {
      condition     = split(":", var.notifications.topic_arn)[3] == data.aws_region.current.region
      error_message = "notifications.topic_arn ${var.notifications.topic_arn} is in Region ${split(":", var.notifications.topic_arn)[3]}. Allowed: a topic in the vault's Region ${data.aws_region.current.region}."
    }
  }
}
