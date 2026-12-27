resource "aws_s3control_storage_lens_configuration" "this" {
  for_each = var.storage_lens

  config_id = "${local.rendered_name}-${each.key}"
  tags      = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })

  storage_lens_configuration {
    enabled          = each.value.enabled
    prefix_delimiter = each.value.all_prefixes_export == null ? null : coalesce(each.value.all_prefixes_export.delimiter, try(each.value.prefix_metrics.delimiter, null), "/")

    account_level {
      dynamic "activity_metrics" {
        for_each = contains(each.value.advanced_metrics, "activity") ? [true] : []

        content {
          enabled = activity_metrics.value
        }
      }

      dynamic "advanced_cost_optimization_metrics" {
        for_each = contains(each.value.advanced_metrics, "cost_optimization") ? [true] : []

        content {
          enabled = advanced_cost_optimization_metrics.value
        }
      }

      dynamic "advanced_data_protection_metrics" {
        for_each = contains(each.value.advanced_metrics, "data_protection") ? [true] : []

        content {
          enabled = advanced_data_protection_metrics.value
        }
      }

      dynamic "advanced_performance_metrics" {
        for_each = contains(each.value.advanced_metrics, "performance") ? [true] : []

        content {
          enabled = advanced_performance_metrics.value
        }
      }

      dynamic "detailed_status_code_metrics" {
        for_each = contains(each.value.advanced_metrics, "status_code") ? [true] : []

        content {
          enabled = detailed_status_code_metrics.value
        }
      }

      bucket_level {
        dynamic "activity_metrics" {
          for_each = contains(each.value.advanced_metrics, "activity") ? [true] : []

          content {
            enabled = activity_metrics.value
          }
        }

        dynamic "advanced_cost_optimization_metrics" {
          for_each = contains(each.value.advanced_metrics, "cost_optimization") ? [true] : []

          content {
            enabled = advanced_cost_optimization_metrics.value
          }
        }

        dynamic "advanced_data_protection_metrics" {
          for_each = contains(each.value.advanced_metrics, "data_protection") ? [true] : []

          content {
            enabled = advanced_data_protection_metrics.value
          }
        }

        dynamic "advanced_performance_metrics" {
          for_each = contains(each.value.advanced_metrics, "performance") ? [true] : []

          content {
            enabled = advanced_performance_metrics.value
          }
        }

        dynamic "detailed_status_code_metrics" {
          for_each = contains(each.value.advanced_metrics, "status_code") ? [true] : []

          content {
            enabled = detailed_status_code_metrics.value
          }
        }

        dynamic "prefix_level" {
          for_each = each.value.prefix_metrics != null ? [each.value.prefix_metrics] : []

          content {
            storage_metrics {
              enabled = true

              selection_criteria {
                delimiter                    = prefix_level.value.delimiter
                max_depth                    = prefix_level.value.max_depth
                min_storage_bytes_percentage = prefix_level.value.min_storage_bytes_percentage
              }
            }
          }
        }
      }
    }

    dynamic "aws_org" {
      for_each = each.value.organization != null ? [each.value.organization] : []

      content {
        arn = aws_org.value.arn
      }
    }

    dynamic "include" {
      for_each = each.value.include != null ? [each.value.include] : []

      content {
        buckets = length(include.value.bucket_arns) > 0 ? include.value.bucket_arns : null
        regions = length(include.value.regions) > 0 ? include.value.regions : null
      }
    }

    dynamic "exclude" {
      for_each = each.value.exclude != null ? [each.value.exclude] : []

      content {
        buckets = length(exclude.value.bucket_arns) > 0 ? exclude.value.bucket_arns : null
        regions = length(exclude.value.regions) > 0 ? exclude.value.regions : null
      }
    }

    dynamic "data_export" {
      for_each = each.value.export != null ? [each.value.export] : []

      content {
        dynamic "cloud_watch_metrics" {
          for_each = data_export.value.cloudwatch ? [true] : []

          content {
            enabled = cloud_watch_metrics.value
          }
        }

        dynamic "s3_bucket_destination" {
          for_each = data_export.value.bucket != null ? [data_export.value.bucket] : []

          content {
            account_id            = coalesce(s3_bucket_destination.value.account_id, data.aws_caller_identity.current.account_id)
            arn                   = s3_bucket_destination.value.arn
            format                = s3_bucket_destination.value.format
            output_schema_version = "V_1"
            prefix                = s3_bucket_destination.value.prefix

            encryption {
              dynamic "sse_kms" {
                for_each = var.encryption == "customer_key" ? [var.kms_key_arn] : []

                content {
                  key_id = sse_kms.value
                }
              }

              dynamic "sse_s3" {
                for_each = var.encryption == "aws_key" ? [true] : []

                content {}
              }
            }
          }
        }

        dynamic "storage_lens_table_destination" {
          for_each = data_export.value.table ? [true] : []

          content {
            enabled = storage_lens_table_destination.value

            encryption {
              dynamic "sse_kms" {
                for_each = var.encryption == "customer_key" ? [var.kms_key_arn] : []

                content {
                  key_id = sse_kms.value
                }
              }

              dynamic "sse_s3" {
                for_each = var.encryption == "aws_key" ? [true] : []

                content {}
              }
            }
          }
        }
      }
    }

    dynamic "expanded_prefixes_data_export" {
      for_each = each.value.all_prefixes_export != null ? [each.value.all_prefixes_export] : []

      content {
        dynamic "s3_bucket_destination" {
          for_each = expanded_prefixes_data_export.value.bucket != null ? [expanded_prefixes_data_export.value.bucket] : []

          content {
            account_id            = coalesce(s3_bucket_destination.value.account_id, data.aws_caller_identity.current.account_id)
            arn                   = s3_bucket_destination.value.arn
            format                = s3_bucket_destination.value.format
            output_schema_version = "V_1"
            prefix                = s3_bucket_destination.value.prefix

            encryption {
              dynamic "sse_kms" {
                for_each = var.encryption == "customer_key" ? [var.kms_key_arn] : []

                content {
                  key_id = sse_kms.value
                }
              }

              dynamic "sse_s3" {
                for_each = var.encryption == "aws_key" ? [true] : []

                content {}
              }
            }
          }
        }

        dynamic "storage_lens_table_destination" {
          for_each = expanded_prefixes_data_export.value.table ? [true] : []

          content {
            enabled = storage_lens_table_destination.value

            encryption {
              dynamic "sse_kms" {
                for_each = var.encryption == "customer_key" ? [var.kms_key_arn] : []

                content {
                  key_id = sse_kms.value
                }
              }

              dynamic "sse_s3" {
                for_each = var.encryption == "aws_key" ? [true] : []

                content {}
              }
            }
          }
        }
      }
    }
  }

  lifecycle {
    precondition {
      condition     = contains(local.storage_lens_home_regions, data.aws_region.current.region)
      error_message = "${local.rendered_name}: AWS stores Storage Lens dashboards only in ${join(", ", local.storage_lens_home_regions)}. The provider is in ${data.aws_region.current.region}."
    }
  }

  depends_on = [data.aws_kms_key.this]
}
