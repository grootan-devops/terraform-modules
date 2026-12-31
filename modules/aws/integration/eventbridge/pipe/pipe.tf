resource "aws_pipes_pipe" "this" {
  name               = local.rendered_name
  description        = var.description
  desired_state      = var.paused ? "STOPPED" : "RUNNING"
  role_arn           = local.role_arn
  kms_key_identifier = one(data.aws_kms_key.this[*].arn)
  source             = var.event_source.arn == null ? "smk://${var.event_source.kafka.bootstrap_servers[0]}" : var.event_source.arn
  enrichment         = try(var.enrichment.arn, null)
  target             = var.target.arn
  tags               = local.tags

  source_parameters {
    dynamic "filter_criteria" {
      for_each = length(var.event_source.filters) > 0 ? [var.event_source.filters] : []

      content {
        dynamic "filter" {
          for_each = filter_criteria.value

          content {
            pattern = filter.value
          }
        }
      }
    }

    dynamic "sqs_queue_parameters" {
      for_each = local.source_type == "sqs" ? [1] : []

      content {
        batch_size                         = local.batch_size
        maximum_batching_window_in_seconds = var.event_source.batch_window_seconds
      }
    }

    dynamic "kinesis_stream_parameters" {
      for_each = local.source_type == "kinesis" ? [var.event_source.stream] : []

      content {
        batch_size                         = local.batch_size
        maximum_batching_window_in_seconds = var.event_source.batch_window_seconds
        starting_position                  = kinesis_stream_parameters.value.starting_position
        starting_position_timestamp        = kinesis_stream_parameters.value.starting_timestamp
        maximum_retry_attempts             = kinesis_stream_parameters.value.retry.max_attempts
        maximum_record_age_in_seconds      = kinesis_stream_parameters.value.retry.max_age_seconds
        on_partial_batch_item_failure      = kinesis_stream_parameters.value.split_failed_batches ? "AUTOMATIC_BISECT" : null
        parallelization_factor             = kinesis_stream_parameters.value.parallel_batches

        dynamic "dead_letter_config" {
          for_each = kinesis_stream_parameters.value.dead_letter_queue == null ? [] : [kinesis_stream_parameters.value.dead_letter_queue.arn]

          content {
            arn = dead_letter_config.value
          }
        }
      }
    }

    dynamic "dynamodb_stream_parameters" {
      for_each = local.source_type == "dynamodb" ? [var.event_source.stream] : []

      content {
        batch_size                         = local.batch_size
        maximum_batching_window_in_seconds = var.event_source.batch_window_seconds
        starting_position                  = dynamodb_stream_parameters.value.starting_position
        maximum_retry_attempts             = dynamodb_stream_parameters.value.retry.max_attempts
        maximum_record_age_in_seconds      = dynamodb_stream_parameters.value.retry.max_age_seconds
        on_partial_batch_item_failure      = dynamodb_stream_parameters.value.split_failed_batches ? "AUTOMATIC_BISECT" : null
        parallelization_factor             = dynamodb_stream_parameters.value.parallel_batches

        dynamic "dead_letter_config" {
          for_each = dynamodb_stream_parameters.value.dead_letter_queue == null ? [] : [dynamodb_stream_parameters.value.dead_letter_queue.arn]

          content {
            arn = dead_letter_config.value
          }
        }
      }
    }

    dynamic "managed_streaming_kafka_parameters" {
      for_each = local.source_type == "kafka" ? [var.event_source.kafka] : []

      content {
        batch_size                         = local.batch_size
        maximum_batching_window_in_seconds = var.event_source.batch_window_seconds
        topic_name                         = managed_streaming_kafka_parameters.value.topic
        starting_position                  = managed_streaming_kafka_parameters.value.starting_position
        consumer_group_id                  = managed_streaming_kafka_parameters.value.consumer_group_id

        dynamic "credentials" {
          for_each = var.event_source.login == null ? [] : [var.event_source.login]

          content {
            client_certificate_tls_auth = credentials.value.type == "mtls" ? credentials.value.secret_arn : null
            sasl_scram_512_auth         = credentials.value.type == "scram_512" ? credentials.value.secret_arn : null
          }
        }
      }
    }

    dynamic "self_managed_kafka_parameters" {
      for_each = local.source_type == "self_managed_kafka" ? [var.event_source.kafka] : []

      content {
        batch_size                         = local.batch_size
        maximum_batching_window_in_seconds = var.event_source.batch_window_seconds
        topic_name                         = self_managed_kafka_parameters.value.topic
        starting_position                  = self_managed_kafka_parameters.value.starting_position
        consumer_group_id                  = self_managed_kafka_parameters.value.consumer_group_id
        additional_bootstrap_servers       = slice(self_managed_kafka_parameters.value.bootstrap_servers, 1, length(self_managed_kafka_parameters.value.bootstrap_servers))
        server_root_ca_certificate         = self_managed_kafka_parameters.value.ca_secret_arn

        dynamic "credentials" {
          for_each = var.event_source.login == null ? [] : [var.event_source.login]

          content {
            basic_auth                  = credentials.value.type == "basic" ? credentials.value.secret_arn : null
            client_certificate_tls_auth = credentials.value.type == "mtls" ? credentials.value.secret_arn : null
            sasl_scram_256_auth         = credentials.value.type == "scram_256" ? credentials.value.secret_arn : null
            sasl_scram_512_auth         = credentials.value.type == "scram_512" ? credentials.value.secret_arn : null
          }
        }

        dynamic "vpc" {
          for_each = length(self_managed_kafka_parameters.value.subnet_ids) > 0 ? [self_managed_kafka_parameters.value] : []

          content {
            subnets         = vpc.value.subnet_ids
            security_groups = vpc.value.security_group_ids
          }
        }
      }
    }

    dynamic "activemq_broker_parameters" {
      for_each = try(var.event_source.broker.engine, null) == "activemq" ? [var.event_source.broker] : []

      content {
        batch_size                         = local.batch_size
        maximum_batching_window_in_seconds = var.event_source.batch_window_seconds
        queue_name                         = activemq_broker_parameters.value.queue

        credentials {
          basic_auth = var.event_source.login.secret_arn
        }
      }
    }

    dynamic "rabbitmq_broker_parameters" {
      for_each = try(var.event_source.broker.engine, null) == "rabbitmq" ? [var.event_source.broker] : []

      content {
        batch_size                         = local.batch_size
        maximum_batching_window_in_seconds = var.event_source.batch_window_seconds
        queue_name                         = rabbitmq_broker_parameters.value.queue
        virtual_host                       = rabbitmq_broker_parameters.value.virtual_host

        credentials {
          basic_auth = var.event_source.login.secret_arn
        }
      }
    }
  }

  dynamic "enrichment_parameters" {
    for_each = try(var.enrichment.template, null) != null || try(var.enrichment.http, null) != null ? [var.enrichment] : []

    content {
      input_template = enrichment_parameters.value.template

      dynamic "http_parameters" {
        for_each = enrichment_parameters.value.http == null ? [] : [enrichment_parameters.value.http]

        content {
          header_parameters       = http_parameters.value.headers
          path_parameter_values   = http_parameters.value.path_value == null ? null : [http_parameters.value.path_value]
          query_string_parameters = http_parameters.value.query
        }
      }
    }
  }

  dynamic "target_parameters" {
    for_each = local.target_has_parameters ? [var.target] : []

    content {
      input_template = target_parameters.value.template

      dynamic "sqs_queue_parameters" {
        for_each = target_parameters.value.message_group_id == null ? [] : [target_parameters.value]

        content {
          message_group_id         = sqs_queue_parameters.value.message_group_id
          message_deduplication_id = sqs_queue_parameters.value.message_deduplication_id
        }
      }

      dynamic "kinesis_stream_parameters" {
        for_each = target_parameters.value.partition_key == null ? [] : [target_parameters.value.partition_key]

        content {
          partition_key = kinesis_stream_parameters.value
        }
      }

      dynamic "lambda_function_parameters" {
        for_each = local.target_type == "lambda" ? [local.invocation_type] : []

        content {
          invocation_type = lambda_function_parameters.value
        }
      }

      dynamic "step_function_state_machine_parameters" {
        for_each = local.target_type == "states" ? [local.invocation_type] : []

        content {
          invocation_type = step_function_state_machine_parameters.value
        }
      }

      dynamic "eventbridge_event_bus_parameters" {
        for_each = target_parameters.value.event == null ? [] : [target_parameters.value.event]

        content {
          source      = eventbridge_event_bus_parameters.value.source
          detail_type = eventbridge_event_bus_parameters.value.detail_type
          resources   = eventbridge_event_bus_parameters.value.resources
          time        = eventbridge_event_bus_parameters.value.time
        }
      }

      dynamic "cloudwatch_logs_parameters" {
        for_each = target_parameters.value.log == null ? [] : [target_parameters.value.log]

        content {
          log_stream_name = cloudwatch_logs_parameters.value.stream_name
          timestamp       = cloudwatch_logs_parameters.value.timestamp
        }
      }

      dynamic "http_parameters" {
        for_each = target_parameters.value.http == null ? [] : [target_parameters.value.http]

        content {
          header_parameters       = http_parameters.value.headers
          path_parameter_values   = http_parameters.value.path_value == null ? null : [http_parameters.value.path_value]
          query_string_parameters = http_parameters.value.query
        }
      }

      dynamic "ecs_task_parameters" {
        for_each = target_parameters.value.task == null ? [] : [target_parameters.value.task]

        content {
          task_definition_arn    = ecs_task_parameters.value.task_definition_arn
          task_count             = ecs_task_parameters.value.count
          launch_type            = length(ecs_task_parameters.value.capacity_providers) > 0 ? null : ecs_task_parameters.value.launch_type
          platform_version       = ecs_task_parameters.value.platform_version
          group                  = ecs_task_parameters.value.group
          enable_execute_command = ecs_task_parameters.value.execute_command

          propagate_tags          = ecs_task_parameters.value.propagate_tags ? "TASK_DEFINITION" : null
          enable_ecs_managed_tags = ecs_task_parameters.value.managed_tags

          dynamic "capacity_provider_strategy" {
            for_each = ecs_task_parameters.value.capacity_providers

            content {
              capacity_provider = capacity_provider_strategy.key
              weight            = capacity_provider_strategy.value.weight
              base              = capacity_provider_strategy.value.base
            }
          }

          dynamic "network_configuration" {
            for_each = length(ecs_task_parameters.value.subnet_ids) > 0 ? [ecs_task_parameters.value] : []

            content {
              aws_vpc_configuration {
                subnets          = network_configuration.value.subnet_ids
                security_groups  = network_configuration.value.security_group_ids
                assign_public_ip = network_configuration.value.public_ip ? "ENABLED" : "DISABLED"
              }
            }
          }

          dynamic "overrides" {
            for_each = length(ecs_task_parameters.value.containers) > 0 || ecs_task_parameters.value.cpu != null || ecs_task_parameters.value.memory != null ? [ecs_task_parameters.value] : []

            content {
              cpu    = overrides.value.cpu
              memory = overrides.value.memory

              dynamic "container_override" {
                for_each = overrides.value.containers

                content {
                  name    = container_override.key
                  command = container_override.value.command

                  dynamic "environment" {
                    for_each = container_override.value.environment

                    content {
                      name  = environment.key
                      value = environment.value
                    }
                  }
                }
              }
            }
          }
        }
      }

      dynamic "batch_job_parameters" {
        for_each = target_parameters.value.job == null ? [] : [target_parameters.value.job]

        content {
          job_definition = batch_job_parameters.value.job_definition_arn
          job_name       = batch_job_parameters.value.name
          parameters     = batch_job_parameters.value.parameters

          dynamic "array_properties" {
            for_each = batch_job_parameters.value.array_size == null ? [] : [batch_job_parameters.value.array_size]

            content {
              size = array_properties.value
            }
          }

          dynamic "retry_strategy" {
            for_each = batch_job_parameters.value.attempts == null ? [] : [batch_job_parameters.value.attempts]

            content {
              attempts = retry_strategy.value
            }
          }

          dynamic "container_overrides" {
            for_each = length(batch_job_parameters.value.command) + length(batch_job_parameters.value.environment) + length(batch_job_parameters.value.resources) > 0 ? [batch_job_parameters.value] : []

            content {
              command = container_overrides.value.command

              dynamic "environment" {
                for_each = container_overrides.value.environment

                content {
                  name  = environment.key
                  value = environment.value
                }
              }

              dynamic "resource_requirement" {
                for_each = container_overrides.value.resources

                content {
                  type  = resource_requirement.key
                  value = resource_requirement.value
                }
              }
            }
          }
        }
      }

      dynamic "redshift_data_parameters" {
        for_each = target_parameters.value.sql == null ? [] : [target_parameters.value.sql]

        content {
          database           = redshift_data_parameters.value.database
          secret_manager_arn = redshift_data_parameters.value.secret_arn
          sqls               = redshift_data_parameters.value.statements
          statement_name     = redshift_data_parameters.value.name
          with_event         = redshift_data_parameters.value.with_event
        }
      }

      dynamic "sagemaker_pipeline_parameters" {
        for_each = length(target_parameters.value.pipeline_parameters) > 0 ? [target_parameters.value.pipeline_parameters] : []

        content {
          dynamic "pipeline_parameter" {
            for_each = sagemaker_pipeline_parameters.value

            content {
              name  = pipeline_parameter.key
              value = pipeline_parameter.value
            }
          }
        }
      }
    }
  }

  log_configuration {
    level                  = var.pipe_logs.create ? var.pipe_logs.level : "OFF"
    include_execution_data = var.pipe_logs.create && var.pipe_logs.include_execution_data ? ["ALL"] : null

    dynamic "cloudwatch_logs_log_destination" {
      for_each = var.pipe_logs.create ? [module.log_group[0].arn] : []

      content {
        log_group_arn = cloudwatch_logs_log_destination.value
      }
    }
  }

  depends_on = [module.pipe_role]

  lifecycle {
    precondition {
      condition     = local.batch_size <= local.max_batch_size
      error_message = "event_source.batch_size is ${local.batch_size}. The enrichment and the target of this pipe take at most ${local.max_batch_size}."
    }
    precondition {
      condition     = local.target_type != "event-bus" || slice(split(":", var.target.arn), 3, 5) == tolist([data.aws_region.current.region, data.aws_caller_identity.current.account_id])
      error_message = "target.arn is an event bus of another account or Region. A pipe takes only a bus in ${data.aws_caller_identity.current.account_id} and ${data.aws_region.current.region}."
    }
  }
}
