resource "aws_lambda_event_source_mapping" "this" {
  for_each = local.event_sources

  function_name                      = var.alias.create ? one(aws_lambda_alias.this[*].arn) : aws_lambda_function.this.arn
  event_source_arn                   = each.value.arn
  enabled                            = each.value.enabled
  batch_size                         = each.value.batch_size
  maximum_batching_window_in_seconds = each.value.maximum_batching_window_in_seconds
  function_response_types            = each.value.report_batch_item_failures ? ["ReportBatchItemFailures"] : null
  kms_key_arn                        = local.kms_key_arn

  starting_position              = each.value.starting_position
  starting_position_timestamp    = each.value.starting_position_timestamp
  bisect_batch_on_function_error = each.value.bisect_batch_on_function_error
  maximum_retry_attempts         = each.value.maximum_retry_attempts
  maximum_record_age_in_seconds  = each.value.maximum_record_age_in_seconds
  parallelization_factor         = each.value.parallelization_factor
  tumbling_window_in_seconds     = each.value.tumbling_window_in_seconds

  tags = local.tags

  dynamic "scaling_config" {
    for_each = each.value.maximum_concurrency == null ? [] : [each.value.maximum_concurrency]

    content {
      maximum_concurrency = scaling_config.value
    }
  }

  dynamic "filter_criteria" {
    for_each = length(each.value.filter_patterns) == 0 ? [] : [each.value.filter_patterns]

    content {
      dynamic "filter" {
        for_each = filter_criteria.value

        content {
          pattern = filter.value
        }
      }
    }
  }

  dynamic "metrics_config" {
    for_each = length(each.value.metrics) == 0 ? [] : [each.value.metrics]

    content {
      metrics = metrics_config.value
    }
  }

  dynamic "destination_config" {
    for_each = each.value.on_failure_destination_arn == null ? [] : [each.value.on_failure_destination_arn]

    content {
      on_failure {
        destination_arn = destination_config.value
      }
    }
  }

  # Lambda checks the execution role's source and destination permissions when it creates the
  # mapping, so the role's inline policies must exist first.
  depends_on = [module.role]

  lifecycle {
    precondition {
      condition     = each.value.type != "sqs" || try(split(":", each.value.arn)[3], "") == local.region
      error_message = "event_sources.${each.key} queue ${each.value.arn} is in Region ${try(split(":", each.value.arn)[3], "unknown")}. Allowed: an SQS queue in the function's Region ${local.region}."
    }
  }
}
