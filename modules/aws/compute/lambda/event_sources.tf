resource "aws_lambda_event_source_mapping" "this" {
  for_each = local.event_sources

  function_name                      = local.target
  event_source_arn                   = each.value.arn
  enabled                            = each.value.enabled
  batch_size                         = each.value.batch_size
  maximum_batching_window_in_seconds = each.value.window_seconds
  function_response_types            = each.value.partial_failures ? ["ReportBatchItemFailures"] : null
  kms_key_arn                        = length(each.value.filters) == 0 ? null : local.kms_key_arn
  starting_position                  = each.value.start
  starting_position_timestamp        = each.value.start_time
  bisect_batch_on_function_error     = each.value.split_on_error
  maximum_retry_attempts             = each.value.retries
  maximum_record_age_in_seconds      = each.value.max_age_seconds
  parallelization_factor             = each.value.parallel
  tumbling_window_in_seconds         = each.value.tumbling_window_seconds
  topics                             = each.value.topic[*]
  queues                             = each.value.queue[*]
  tags                               = merge(local.tags, { Name = "${local.name}-${each.key}" })

  dynamic "filter_criteria" {
    for_each = length(each.value.filters) == 0 ? [] : [each.value.filters]

    content {
      dynamic "filter" {
        for_each = filter_criteria.value

        content {
          pattern = filter.value
        }
      }
    }
  }

  dynamic "scaling_config" {
    for_each = each.value.max_concurrency[*]

    content {
      maximum_concurrency = scaling_config.value
    }
  }

  dynamic "provisioned_poller_config" {
    for_each = each.value.pollers[*]

    content {
      minimum_pollers   = provisioned_poller_config.value.min
      maximum_pollers   = provisioned_poller_config.value.max
      poller_group_name = provisioned_poller_config.value.group
    }
  }

  dynamic "metrics_config" {
    for_each = length(each.value.metrics) == 0 ? [] : [each.value.metrics]

    content {
      metrics = metrics_config.value
    }
  }

  dynamic "destination_config" {
    for_each = each.value.on_failure[*]

    content {
      on_failure {
        destination_arn = destination_config.value.arn
      }
    }
  }

  dynamic "self_managed_event_source" {
    for_each = each.value.type == "kafka" ? [each.value.brokers] : []

    content {
      endpoints = { KAFKA_BOOTSTRAP_SERVERS = join(",", self_managed_event_source.value) }
    }
  }

  dynamic "amazon_managed_kafka_event_source_config" {
    for_each = each.value.type == "msk" && (each.value.consumer_group_id != null || each.value.schema_registry != null) ? [each.value] : []

    content {
      consumer_group_id = amazon_managed_kafka_event_source_config.value.consumer_group_id

      dynamic "schema_registry_config" {
        for_each = amazon_managed_kafka_event_source_config.value.schema_registry[*]

        content {
          schema_registry_uri = schema_registry_config.value.uri
          event_record_format = schema_registry_config.value.format

          dynamic "schema_validation_config" {
            for_each = schema_registry_config.value.validate

            content {
              attribute = schema_validation_config.value
            }
          }

          dynamic "access_config" {
            for_each = local.registry_access[each.key]

            content {
              type = access_config.value.type
              uri  = access_config.value.uri
            }
          }
        }
      }
    }
  }

  dynamic "self_managed_kafka_event_source_config" {
    for_each = each.value.type == "kafka" && (each.value.consumer_group_id != null || each.value.schema_registry != null) ? [each.value] : []

    content {
      consumer_group_id = self_managed_kafka_event_source_config.value.consumer_group_id

      dynamic "schema_registry_config" {
        for_each = self_managed_kafka_event_source_config.value.schema_registry[*]

        content {
          schema_registry_uri = schema_registry_config.value.uri
          event_record_format = schema_registry_config.value.format

          dynamic "schema_validation_config" {
            for_each = schema_registry_config.value.validate

            content {
              attribute = schema_validation_config.value
            }
          }

          dynamic "access_config" {
            for_each = local.registry_access[each.key]

            content {
              type = access_config.value.type
              uri  = access_config.value.uri
            }
          }
        }
      }
    }
  }

  dynamic "document_db_event_source_config" {
    for_each = each.value.type == "documentdb" ? [each.value] : []

    content {
      database_name   = document_db_event_source_config.value.database
      collection_name = document_db_event_source_config.value.collection
      full_document   = document_db_event_source_config.value.full_document ? "UpdateLookup" : "Default"
    }
  }

  dynamic "source_access_configuration" {
    for_each = local.source_access[each.key]

    content {
      type = source_access_configuration.value.type
      uri  = source_access_configuration.value.uri
    }
  }

  depends_on = [module.role]
}

resource "aws_lambda_function_event_invoke_config" "this" {
  for_each = var.async == null ? toset([]) : local.managed ? toset(["function"]) : toset(["function", "alias"])

  function_name                = local.function.function_name
  qualifier                    = each.key == "alias" ? local.qualifier : null
  maximum_event_age_in_seconds = var.async.max_age_seconds
  maximum_retry_attempts       = var.async.retries

  dynamic "destination_config" {
    for_each = var.durable != null || (var.async.on_failure == null && var.async.on_success == null) ? [] : [var.async]

    content {
      dynamic "on_failure" {
        for_each = destination_config.value.on_failure[*]

        content {
          destination = on_failure.value.arn
        }
      }

      dynamic "on_success" {
        for_each = destination_config.value.on_success[*]

        content {
          destination = on_success.value.arn
        }
      }
    }
  }

  depends_on = [module.role]
}
