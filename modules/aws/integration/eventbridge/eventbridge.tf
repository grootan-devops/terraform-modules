resource "aws_cloudwatch_event_bus" "this" {
  count = var.create_bus ? 1 : 0

  name               = local.target_bus_name
  kms_key_identifier = var.kms_key_arn
  tags               = merge(local.tags, var.bus_tags)
}
