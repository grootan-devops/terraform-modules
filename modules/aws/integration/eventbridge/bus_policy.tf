# Only the custom bus this module creates. var.bus_policy validation rejects create_bus = false,
# so the default bus (one per Region, shared by the account) is never written here.
resource "aws_cloudwatch_event_bus_policy" "this" {
  count = var.bus_policy != null ? 1 : 0

  policy         = var.bus_policy
  event_bus_name = aws_cloudwatch_event_bus.this[0].name
}
