resource "aws_cloudwatch_metric_stream" "this" {
  for_each = var.metric_streams

  name                            = local.stream_names[each.key]
  role_arn                        = each.value.role != null ? each.value.role.arn : module.role[each.key].arn
  firehose_arn                    = each.value.firehose_arn
  output_format                   = each.value.output_format
  include_linked_accounts_metrics = each.value.include_linked_accounts
  tags                            = merge(local.tags, { Name = local.stream_names[each.key] })

  dynamic "include_filter" {
    for_each = each.value.all_metrics ? {} : each.value.include

    content {
      namespace    = include_filter.key
      metric_names = include_filter.value
    }
  }

  dynamic "exclude_filter" {
    for_each = length(each.value.include) > 0 ? {} : each.value.exclude

    content {
      namespace    = exclude_filter.key
      metric_names = exclude_filter.value
    }
  }

  dynamic "statistics_configuration" {
    for_each = each.value.additional_statistics

    content {
      additional_statistics = statistics_configuration.value.statistics

      dynamic "include_metric" {
        for_each = statistics_configuration.value.metric_names

        content {
          namespace   = statistics_configuration.value.namespace
          metric_name = include_metric.value
        }
      }
    }
  }

  lifecycle {
    precondition {
      condition     = split(":", each.value.firehose_arn)[3] == data.aws_region.current.region && split(":", each.value.firehose_arn)[4] == data.aws_caller_identity.current.account_id
      error_message = "metric_streams[\"${each.key}\"].firehose_arn ${each.value.firehose_arn} must be in account ${data.aws_caller_identity.current.account_id} and Region ${data.aws_region.current.region}, where the metric stream is. To send further, let Firehose deliver to another account or Region."
    }
  }

  depends_on = [module.role]
}
