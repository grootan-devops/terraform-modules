resource "aws_cloudcontrolapi_resource" "event_source" {
  for_each = var.event_sources

  type_name = "AWS::EventsV2::EventSource"

  desired_state = jsonencode(merge(
    {
      Name        = "${local.rendered_name}-${each.key}"
      EventBusArn = local.bus_arn
      Tags        = [for key, value in merge(local.tags, { Name = "${local.rendered_name}-${each.key}" }) : { Key = key, Value = value }]

      Configuration = {
        AwsServiceEventsConfiguration = merge(
          {
            AwsService             = each.value.service
            OnFailureConfiguration = { for key, arn in { Arn = try(each.value.dead_letter_queue.arn, null) } : key => arn if arn != null }
          },
          { for key, pattern in { Pattern = each.value.pattern } : key => pattern if pattern != null },
        )
      }
    },
    { for key, text in { Description = each.value.description } : key => text if text != null },
  ))

  lifecycle {
    replace_triggered_by = [terraform_data.bus]

    precondition {
      condition     = split(":", local.bus_arn)[3] == data.aws_region.current.region
      error_message = "existing_bus.arn is in ${split(":", local.bus_arn)[3]} and the provider in ${data.aws_region.current.region}. An event source must be in the Region of the bus."
    }
    precondition {
      condition     = each.value.dead_letter_queue == null ? true : slice(split(":", each.value.dead_letter_queue.arn), 3, 5) == tolist([data.aws_region.current.region, data.aws_caller_identity.current.account_id])
      error_message = "event_sources[\"${each.key}\"].dead_letter_queue.arn must be a queue in this account and Region (${data.aws_caller_identity.current.account_id}, ${data.aws_region.current.region})."
    }
  }
}
