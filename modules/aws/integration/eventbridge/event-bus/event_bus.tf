resource "aws_eventbridgev2_event_bus" "this" {
  count = var.existing_bus == null ? 1 : 0

  name                     = local.rendered_name
  description              = var.description
  encryption_configuration = var.encryption == "customer_key" ? { kms_key_identifier = data.aws_kms_key.this[0].arn } : null
  storage_configuration    = { retention_period_in_days = local.retention_in_days }
  tags                     = local.tags
}

resource "terraform_data" "bus" {
  input = local.bus_arn
}
