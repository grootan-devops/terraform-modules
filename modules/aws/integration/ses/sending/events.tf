resource "aws_sesv2_configuration_set_event_destination" "this" {
  for_each = var.event_destinations

  configuration_set_name = aws_sesv2_configuration_set.this.configuration_set_name
  event_destination_name = each.key

  event_destination {
    enabled              = each.value.enabled
    matching_event_types = each.value.events

    dynamic "sns_destination" {
      for_each = each.value.sns == null ? [] : [each.value.sns]

      content {
        topic_arn = sns_destination.value.topic_arn
      }
    }

    dynamic "kinesis_firehose_destination" {
      for_each = each.value.firehose == null ? [] : [each.value.firehose]

      content {
        delivery_stream_arn = kinesis_firehose_destination.value.stream_arn
        iam_role_arn        = local.own_role ? module.firehose_role[0].arn : var.role.arn
      }
    }

    dynamic "event_bridge_destination" {
      for_each = each.value.event_bridge ? [1] : []

      content {
        event_bus_arn = "arn:${local.partition}:events:${local.region}:${local.account_id}:event-bus/default"
      }
    }

    dynamic "cloud_watch_destination" {
      for_each = length(each.value.cloudwatch) == 0 ? [] : [each.value.cloudwatch]

      content {
        dynamic "dimension_configuration" {
          for_each = cloud_watch_destination.value

          content {
            dimension_name          = dimension_configuration.key
            dimension_value_source  = upper(dimension_configuration.value.source)
            default_dimension_value = dimension_configuration.value.default_value
          }
        }
      }
    }
  }

  lifecycle {
    precondition {
      condition     = each.value.sns == null ? true : split(":", each.value.sns.topic_arn)[3] == local.region
      error_message = "event_destinations[\"${each.key}\"].sns.topic_arn must be a topic in ${local.region}, the Region of this module."
    }

    precondition {
      condition     = each.value.firehose == null ? true : split(":", each.value.firehose.stream_arn)[3] == local.region
      error_message = "event_destinations[\"${each.key}\"].firehose.stream_arn must be a stream in ${local.region}, the Region of this module."
    }
  }
}

module "firehose_role" {
  source = "../../../security/iam/role"
  count  = local.own_role ? 1 : 0

  application              = var.application
  environment              = var.environment
  name                     = "${var.name}-ses-sending-firehose-${terraform_data.region.output}"
  description              = "Lets SES write the events of ${local.rendered_name} to Firehose."
  tags                     = var.tags
  trusted_services         = ["ses.amazonaws.com"]
  managed_policy_arns      = var.managed_policy_arns
  permissions_boundary_arn = var.permissions_boundary_arn

  trust_conditions = {
    "ses.amazonaws.com" = {
      source_accounts = [local.account_id]
      source_arns     = [local.configuration_set_arn]
    }
  }

  inline_policies = {
    write-events = {
      statements = {
        WriteEvents = {
          actions   = ["firehose:PutRecordBatch"]
          resources = distinct(values(local.firehose_streams))
        }
      }
    }
  }
}
