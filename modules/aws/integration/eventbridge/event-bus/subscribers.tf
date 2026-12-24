resource "terraform_data" "subscriber" {
  for_each = var.subscribers

  input = {
    bus_arn    = local.bus_arn
    target_arn = each.value.target_arn
    fifo       = each.value.fifo
    replay     = each.value.replay
  }
}

resource "aws_cloudcontrolapi_resource" "subscriber" {
  for_each = var.subscribers

  type_name     = "AWS::EventsV2::Subscriber"
  desired_state = jsonencode(local.subscribers[each.key])

  depends_on = [module.delivery_role]

  lifecycle {
    replace_triggered_by = [terraform_data.subscriber[each.key]]

    precondition {
      condition     = split(":", local.bus_arn)[3] == data.aws_region.current.region
      error_message = "existing_bus.arn is in ${split(":", local.bus_arn)[3]} and the provider in ${data.aws_region.current.region}. A subscriber must be in the Region of the bus."
    }
    precondition {
      condition     = contains(["", data.aws_caller_identity.current.account_id], split(":", each.value.target_arn)[4])
      error_message = "subscribers[\"${each.key}\"].target_arn is in the account ${split(":", each.value.target_arn)[4]}. AWS takes only targets of the own account (${data.aws_caller_identity.current.account_id}): share the bus, and create the subscriber there with existing_bus."
    }
    precondition {
      condition     = coalesce(each.value.batch_size, 1) <= local.max_batch_sizes[local.target_types[each.key]]
      error_message = "subscribers[\"${each.key}\"].batch_size is ${coalesce(each.value.batch_size, 1)}. This target takes at most ${local.max_batch_sizes[local.target_types[each.key]]}."
    }
  }
}
