resource "terraform_data" "source" {
  for_each = var.data_sources

  triggers_replace = {
    type         = local.source_types[each.key]
    access_lists = each.value.access_lists
  }
}

resource "aws_bedrockagent_data_source" "this" {
  for_each = var.data_sources

  knowledge_base_id    = aws_bedrockagent_knowledge_base.this.id
  name                 = each.key
  description          = each.value.description
  data_deletion_policy = each.value.keep_vectors ? "RETAIN" : "DELETE"

  data_source_configuration {
    type = local.managed ? "MANAGED_KNOWLEDGE_BASE_CONNECTOR" : local.source_types[each.key]

    dynamic "s3_configuration" {
      for_each = !local.managed && each.value.s3 != null ? [each.value.s3] : []

      content {
        bucket_arn              = s3_configuration.value.bucket_arn
        bucket_owner_account_id = coalesce(s3_configuration.value.account_id, local.account_id)
        inclusion_prefixes      = length(s3_configuration.value.prefixes) > 0 ? s3_configuration.value.prefixes : null
      }
    }

    dynamic "managed_knowledge_base_connector_configuration" {
      for_each = local.managed ? [each.value] : []

      content {
        connector_parameters = local.connector_parameters[each.key]

        dynamic "deletion_protection_configuration" {
          for_each = each.value.custom == null ? [coalesce(each.value.max_delete_percent, 15)] : []

          content {
            deletion_protection_status    = deletion_protection_configuration.value < 100 ? "ENABLED" : "DISABLED"
            deletion_protection_threshold = deletion_protection_configuration.value < 100 ? deletion_protection_configuration.value : null
          }
        }

        dynamic "media_extraction_configuration" {
          for_each = each.value.custom == null || length(each.value.media) > 0 ? [each.value.media] : []

          content {
            audio_extraction_configuration {
              audio_extraction_status = contains(media_extraction_configuration.value, "audio") ? "ENABLED" : "DISABLED"
            }

            image_extraction_configuration {
              image_extraction_status = contains(media_extraction_configuration.value, "images") ? "ENABLED" : "DISABLED"
            }

            video_extraction_configuration {
              video_extraction_status = contains(media_extraction_configuration.value, "video") ? "ENABLED" : "DISABLED"
            }
          }
        }

        dynamic "sync_schedule" {
          for_each = each.value.sync == null ? [] : [each.value.sync]

          content {
            dynamic "daily" {
              for_each = sync_schedule.value.every == "day" ? [true] : []

              content {}
            }

            dynamic "weekly" {
              for_each = sync_schedule.value.every == "week" ? [sync_schedule.value.day] : []

              content {
                day_of_week = upper(weekly.value)
              }
            }

            dynamic "monthly" {
              for_each = sync_schedule.value.every == "month" ? [sync_schedule.value.day] : []

              content {
                day_of_month {
                  day_number = monthly.value == "last" ? null : tonumber(monthly.value)

                  dynamic "last_day_of_month" {
                    for_each = monthly.value == "last" ? [true] : []

                    content {}
                  }
                }
              }
            }
          }
        }
      }
    }
  }

  dynamic "server_side_encryption_configuration" {
    for_each = !local.managed && var.encryption == "customer_key" ? [var.kms_key_arn] : []

    content {
      kms_key_arn = server_side_encryption_configuration.value
    }
  }

  dynamic "vector_ingestion_configuration" {
    for_each = each.value.chunking != null || each.value.parsing != null || each.value.transformation != null || try(var.store.neptune_analytics, null) != null ? [each.value] : []

    content {
      dynamic "chunking_configuration" {
        for_each = each.value.chunking == null ? [] : [each.value.chunking]

        content {
          chunking_strategy = (
            chunking_configuration.value.fixed != null ? "FIXED_SIZE" :
            chunking_configuration.value.hierarchical != null ? "HIERARCHICAL" :
            chunking_configuration.value.semantic != null ? "SEMANTIC" : "NONE"
          )

          dynamic "fixed_size_chunking_configuration" {
            for_each = chunking_configuration.value.fixed == null ? [] : [chunking_configuration.value.fixed]

            content {
              max_tokens         = fixed_size_chunking_configuration.value.max_tokens
              overlap_percentage = fixed_size_chunking_configuration.value.overlap_percentage
            }
          }

          dynamic "hierarchical_chunking_configuration" {
            for_each = chunking_configuration.value.hierarchical == null ? [] : [chunking_configuration.value.hierarchical]

            content {
              overlap_tokens = hierarchical_chunking_configuration.value.overlap_tokens

              level_configuration {
                max_tokens = hierarchical_chunking_configuration.value.parent_tokens
              }

              level_configuration {
                max_tokens = hierarchical_chunking_configuration.value.child_tokens
              }
            }
          }

          dynamic "semantic_chunking_configuration" {
            for_each = chunking_configuration.value.semantic == null ? [] : [chunking_configuration.value.semantic]

            content {
              max_token                       = semantic_chunking_configuration.value.max_tokens
              buffer_size                     = semantic_chunking_configuration.value.buffer_size
              breakpoint_percentile_threshold = semantic_chunking_configuration.value.breakpoint_percentile
            }
          }
        }
      }

      dynamic "parsing_configuration" {
        for_each = local.managed ? ["SMART_PARSING"] : each.value.parsing == null ? [] : ["BEDROCK_FOUNDATION_MODEL"]

        content {
          parsing_strategy = parsing_configuration.value

          dynamic "bedrock_foundation_model_configuration" {
            for_each = each.value.parsing == null ? [] : [each.value.parsing]

            content {
              model_arn        = bedrock_foundation_model_configuration.value.model_arn
              parsing_modality = bedrock_foundation_model_configuration.value.images ? "MULTIMODAL" : null

              dynamic "parsing_prompt" {
                for_each = bedrock_foundation_model_configuration.value.prompt == null ? [] : [bedrock_foundation_model_configuration.value.prompt]

                content {
                  parsing_prompt_string = parsing_prompt.value
                }
              }
            }
          }
        }
      }

      dynamic "custom_transformation_configuration" {
        for_each = each.value.transformation == null ? [] : [each.value.transformation]

        content {
          intermediate_storage {
            s3_location {
              uri = "s3://${element(split(":::", custom_transformation_configuration.value.bucket_arn), 1)}/${custom_transformation_configuration.value.prefix == null ? "" : "${trimsuffix(custom_transformation_configuration.value.prefix, "/")}/"}"
            }
          }

          transformation {
            step_to_apply = "POST_CHUNKING"

            transformation_function {
              transformation_lambda_configuration {
                lambda_arn = custom_transformation_configuration.value.function_arn
              }
            }
          }
        }
      }

      dynamic "context_enrichment_configuration" {
        for_each = try(var.store.neptune_analytics, null) == null ? [] : [var.store.neptune_analytics]

        content {
          type = "BEDROCK_FOUNDATION_MODEL"

          bedrock_foundation_model_configuration {
            model_arn = context_enrichment_configuration.value.model_arn

            enrichment_strategy_configuration {
              method = "CHUNK_ENTITY_EXTRACTION"
            }
          }
        }
      }
    }
  }

  lifecycle {
    replace_triggered_by = [aws_bedrockagent_knowledge_base.this.id, terraform_data.source[each.key]]

    precondition {
      condition     = each.value.transformation == null ? true : split(":", each.value.transformation.function_arn)[3] == local.region
      error_message = "data_sources[\"${each.key}\"].transformation.function_arn must be a function in ${local.region}, the Region of the knowledge base."
    }
  }
}
