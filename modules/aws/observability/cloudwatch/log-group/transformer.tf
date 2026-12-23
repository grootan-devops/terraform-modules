resource "aws_cloudwatch_log_transformer" "this" {
  count = length(var.transformer) > 0 ? 1 : 0

  log_group_arn = aws_cloudwatch_log_group.this.arn

  dynamic "transformer_config" {
    for_each = var.transformer

    content {
      dynamic "parse_cloudfront" {
        for_each = transformer_config.value.parse_aws == "cloudfront" ? [true] : []

        content {
          source = "@message"
        }
      }

      dynamic "parse_postgres" {
        for_each = transformer_config.value.parse_aws == "postgres" ? [true] : []

        content {
          source = "@message"
        }
      }

      dynamic "parse_route53" {
        for_each = transformer_config.value.parse_aws == "route53" ? [true] : []

        content {
          source = "@message"
        }
      }

      dynamic "parse_vpc" {
        for_each = transformer_config.value.parse_aws == "vpc" ? [true] : []

        content {
          source = "@message"
        }
      }

      dynamic "parse_waf" {
        for_each = transformer_config.value.parse_aws == "waf" ? [true] : []

        content {
          source = "@message"
        }
      }

      dynamic "parse_to_ocsf" {
        for_each = transformer_config.value.parse_ocsf == null ? [] : [transformer_config.value.parse_ocsf]

        content {
          event_source = parse_to_ocsf.value
          ocsf_version = "V1.1"
        }
      }

      dynamic "parse_json" {
        for_each = transformer_config.value.parse_json == null ? [] : [transformer_config.value.parse_json]

        content {
          source      = parse_json.value.source
          destination = parse_json.value.destination
        }
      }

      dynamic "parse_key_value" {
        for_each = transformer_config.value.parse_key_value == null ? [] : [transformer_config.value.parse_key_value]

        content {
          source              = parse_key_value.value.source
          destination         = parse_key_value.value.destination
          field_delimiter     = parse_key_value.value.field_delimiter
          key_value_delimiter = parse_key_value.value.key_value_delimiter
          key_prefix          = parse_key_value.value.key_prefix
          non_match_value     = parse_key_value.value.non_match_value
          overwrite_if_exists = parse_key_value.value.overwrite
        }
      }

      dynamic "csv" {
        for_each = transformer_config.value.csv == null ? [] : [transformer_config.value.csv]

        content {
          source          = csv.value.source
          columns         = csv.value.columns
          delimiter       = csv.value.delimiter
          quote_character = csv.value.quote_character
        }
      }

      dynamic "grok" {
        for_each = transformer_config.value.grok == null ? [] : [transformer_config.value.grok]

        content {
          match  = grok.value.match
          source = grok.value.source
        }
      }

      dynamic "add_keys" {
        for_each = transformer_config.value.add_keys == null ? [] : [transformer_config.value.add_keys]

        content {
          dynamic "entry" {
            for_each = add_keys.value

            content {
              key                 = entry.value.key
              value               = entry.value.value
              overwrite_if_exists = entry.value.overwrite
            }
          }
        }
      }

      dynamic "copy_value" {
        for_each = transformer_config.value.copy_value == null ? [] : [transformer_config.value.copy_value]

        content {
          dynamic "entry" {
            for_each = copy_value.value

            content {
              source              = entry.value.source
              target              = entry.value.target
              overwrite_if_exists = entry.value.overwrite
            }
          }
        }
      }

      dynamic "move_keys" {
        for_each = transformer_config.value.move_keys == null ? [] : [transformer_config.value.move_keys]

        content {
          dynamic "entry" {
            for_each = move_keys.value

            content {
              source              = entry.value.source
              target              = entry.value.target
              overwrite_if_exists = entry.value.overwrite
            }
          }
        }
      }

      dynamic "rename_keys" {
        for_each = transformer_config.value.rename_keys == null ? [] : [transformer_config.value.rename_keys]

        content {
          dynamic "entry" {
            for_each = rename_keys.value

            content {
              key                 = entry.value.key
              rename_to           = entry.value.rename_to
              overwrite_if_exists = entry.value.overwrite
            }
          }
        }
      }

      dynamic "split_string" {
        for_each = transformer_config.value.split_string == null ? [] : [transformer_config.value.split_string]

        content {
          dynamic "entry" {
            for_each = split_string.value

            content {
              source    = entry.value.source
              delimiter = entry.value.delimiter
            }
          }
        }
      }

      dynamic "substitute_string" {
        for_each = transformer_config.value.substitute_string == null ? [] : [transformer_config.value.substitute_string]

        content {
          dynamic "entry" {
            for_each = substitute_string.value

            content {
              source = entry.value.source
              from   = entry.value.from
              to     = entry.value.to
            }
          }
        }
      }

      dynamic "type_converter" {
        for_each = transformer_config.value.type_converter == null ? [] : [transformer_config.value.type_converter]

        content {
          dynamic "entry" {
            for_each = type_converter.value

            content {
              key  = entry.value.key
              type = entry.value.type
            }
          }
        }
      }

      dynamic "delete_keys" {
        for_each = transformer_config.value.delete_keys == null ? [] : [transformer_config.value.delete_keys]

        content {
          with_keys = delete_keys.value
        }
      }

      dynamic "trim_string" {
        for_each = transformer_config.value.trim_string == null ? [] : [transformer_config.value.trim_string]

        content {
          with_keys = trim_string.value
        }
      }

      dynamic "lower_case_string" {
        for_each = transformer_config.value.lower_case_string == null ? [] : [transformer_config.value.lower_case_string]

        content {
          with_keys = lower_case_string.value
        }
      }

      dynamic "upper_case_string" {
        for_each = transformer_config.value.upper_case_string == null ? [] : [transformer_config.value.upper_case_string]

        content {
          with_keys = upper_case_string.value
        }
      }

      dynamic "date_time_converter" {
        for_each = transformer_config.value.date_time_converter == null ? [] : [transformer_config.value.date_time_converter]

        content {
          source          = date_time_converter.value.source
          target          = date_time_converter.value.target
          match_patterns  = date_time_converter.value.match_patterns
          source_timezone = date_time_converter.value.source_timezone
          target_timezone = date_time_converter.value.target_timezone
          target_format   = date_time_converter.value.target_format
          locale          = date_time_converter.value.locale
        }
      }

      dynamic "list_to_map" {
        for_each = transformer_config.value.list_to_map == null ? [] : [transformer_config.value.list_to_map]

        content {
          source            = list_to_map.value.source
          key               = list_to_map.value.key
          value_key         = list_to_map.value.value_key
          target            = list_to_map.value.target
          flatten           = list_to_map.value.flatten
          flattened_element = list_to_map.value.flattened_element
        }
      }
    }
  }
}
