resource "aws_macie2_account" "this" {
  status                       = var.enabled ? "ENABLED" : "PAUSED"
  finding_publishing_frequency = { "15" = "FIFTEEN_MINUTES", "60" = "ONE_HOUR", "360" = "SIX_HOURS" }[tostring(var.update_minutes)]
}

resource "aws_macie2_classification_export_configuration" "this" {
  count = var.results_export == null ? 0 : 1

  s3_destination {
    bucket_name = var.results_export.bucket_name
    key_prefix  = var.results_export.prefix
    kms_key_arn = var.results_export.kms_key_arn
  }

  depends_on = [aws_macie2_account.this]
}

resource "aws_macie2_custom_data_identifier" "this" {
  for_each = var.data_identifiers

  name                   = "${local.rendered_name}-${each.key}"
  description            = each.value.description
  regex                  = each.value.regex
  keywords               = length(each.value.keywords) > 0 ? each.value.keywords : null
  maximum_match_distance = length(each.value.keywords) > 0 ? each.value.max_distance : null
  ignore_words           = length(each.value.ignore_words) > 0 ? each.value.ignore_words : null
  tags                   = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })

  depends_on = [aws_macie2_account.this]
}

resource "aws_macie2_classification_job" "this" {
  for_each = var.jobs

  name                       = "${local.rendered_name}-${each.key}"
  description                = each.value.description
  job_type                   = each.value.every == "once" ? "ONE_TIME" : "SCHEDULED"
  job_status                 = each.value.paused ? "USER_PAUSED" : "RUNNING"
  initial_run                = each.value.every == "once" ? null : each.value.scan_existing
  sampling_percentage        = each.value.sample_percent
  custom_data_identifier_ids = length(each.value.identifiers) > 0 ? [for label in sort(each.value.identifiers) : aws_macie2_custom_data_identifier.this[label].id] : null
  tags                       = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })

  dynamic "schedule_frequency" {
    for_each = each.value.every == "once" ? [] : [each.value]

    content {
      daily_schedule   = schedule_frequency.value.every == "day" ? true : null
      weekly_schedule  = schedule_frequency.value.every == "week" ? schedule_frequency.value.on_weekday : null
      monthly_schedule = schedule_frequency.value.every == "month" ? schedule_frequency.value.on_day : null
    }
  }

  s3_job_definition {
    dynamic "bucket_definitions" {
      for_each = local.job_buckets[each.key]

      content {
        account_id = bucket_definitions.key
        buckets    = bucket_definitions.value
      }
    }

    dynamic "bucket_criteria" {
      for_each = length(local.job_bucket_rules[each.key]) > 0 ? [local.job_bucket_rules[each.key]] : []

      content {
        includes {
          dynamic "and" {
            for_each = bucket_criteria.value

            content {
              dynamic "tag_criterion" {
                for_each = and.value.tag[*]

                content {
                  comparator = "EQ"

                  tag_values {
                    key   = tag_criterion.value.key
                    value = tag_criterion.value.value
                  }
                }
              }

              dynamic "simple_criterion" {
                for_each = and.value.property[*]

                content {
                  comparator = "EQ"
                  key        = simple_criterion.value.key
                  values     = simple_criterion.value.values
                }
              }
            }
          }
        }

        dynamic "excludes" {
          for_each = length(each.value.skip_buckets) > 0 ? [sort(each.value.skip_buckets)] : []

          content {
            and {
              simple_criterion {
                comparator = "EQ"
                key        = "S3_BUCKET_NAME"
                values     = excludes.value
              }
            }
          }
        }
      }
    }

    dynamic "scoping" {
      for_each = length(local.job_includes[each.key]) + length(local.job_excludes[each.key]) + length(each.value.object_tags) + length(each.value.skip_object_tags) > 0 ? [true] : []

      content {
        dynamic "includes" {
          for_each = length(local.job_includes[each.key]) + length(each.value.object_tags) > 0 ? [local.job_includes[each.key]] : []

          content {
            dynamic "and" {
              for_each = includes.value

              content {
                simple_scope_term {
                  key        = and.value.key
                  comparator = and.value.comparator
                  values     = and.value.values
                }
              }
            }

            dynamic "and" {
              for_each = each.value.object_tags

              content {
                tag_scope_term {
                  comparator = "EQ"
                  key        = "TAG"
                  target     = "S3_OBJECT"

                  tag_values {
                    key   = and.key
                    value = and.value
                  }
                }
              }
            }
          }
        }

        dynamic "excludes" {
          for_each = length(local.job_excludes[each.key]) + length(each.value.skip_object_tags) > 0 ? [local.job_excludes[each.key]] : []

          content {
            dynamic "and" {
              for_each = excludes.value

              content {
                simple_scope_term {
                  key        = and.value.key
                  comparator = and.value.comparator
                  values     = and.value.values
                }
              }
            }

            dynamic "and" {
              for_each = each.value.skip_object_tags

              content {
                tag_scope_term {
                  comparator = "EQ"
                  key        = "TAG"
                  target     = "S3_OBJECT"

                  tag_values {
                    key   = and.key
                    value = and.value
                  }
                }
              }
            }
          }
        }
      }
    }
  }

  depends_on = [aws_macie2_account.this, aws_macie2_classification_export_configuration.this]
}

resource "aws_macie2_findings_filter" "this" {
  for_each = var.filters

  name        = "${local.rendered_name}-${each.key}"
  description = each.value.description
  action      = each.value.archive ? "ARCHIVE" : "NOOP"
  position    = each.value.position == null ? index(keys(var.filters), each.key) + 1 : each.value.position
  tags        = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })

  finding_criteria {
    dynamic "criterion" {
      for_each = each.value.criteria

      content {
        field          = criterion.key
        eq             = criterion.value.eq
        neq            = criterion.value.neq
        eq_exact_match = criterion.value.eq_exact_match
        gt             = criterion.value.gt
        gte            = criterion.value.gte
        lt             = criterion.value.lt
        lte            = criterion.value.lte
      }
    }
  }

  depends_on = [aws_macie2_account.this]
}
