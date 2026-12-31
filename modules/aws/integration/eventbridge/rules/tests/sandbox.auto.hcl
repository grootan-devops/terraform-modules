run "setup_other_bus" {
  override_resource {
    target = aws_cloudwatch_event_bus.this
    values = { arn = "arn:aws:events:us-west-2:111122223333:event-bus/ebr-sbx-dev-main" }
  }
}
