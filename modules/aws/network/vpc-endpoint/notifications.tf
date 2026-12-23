resource "aws_vpc_endpoint_connection_notification" "this" {
  for_each = toset(local.notification_endpoints)

  vpc_endpoint_id             = aws_vpc_endpoint.this[each.key].id
  connection_notification_arn = var.notifications.sns_topic_arn
  connection_events           = var.notifications.events
}
