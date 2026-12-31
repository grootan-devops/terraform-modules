module "log_group" {
  source = "../../observability/cloudwatch/log-group"
  count  = var.logs.create && var.logs.destination == null ? 1 : 0

  application       = var.application
  environment       = var.environment
  name              = "${var.name}-waf-logs"
  tags              = var.tags
  log_group_name    = "aws-waf-logs-${local.rendered_name}"
  retention_in_days = var.logs.retention_in_days
  encryption        = var.encryption
  kms_key_arn       = var.encryption == "customer_key" ? data.aws_kms_key.this[0].arn : null

  producers = {
    waf = {
      service         = "delivery.logs.amazonaws.com"
      source_accounts = [data.aws_caller_identity.current.account_id]
    }
  }
}

resource "aws_wafv2_web_acl_logging_configuration" "this" {
  count = var.logs.create ? 1 : 0

  resource_arn            = aws_wafv2_web_acl.this.arn
  log_destination_configs = [var.logs.destination == null ? module.log_group[0].arn : var.logs.destination.arn]

  dynamic "redacted_fields" {
    for_each = var.logs.hidden_headers

    content {
      single_header {
        name = lower(redacted_fields.value)
      }
    }
  }

  dynamic "redacted_fields" {
    for_each = var.logs.hide_query ? [true] : []

    content {
      query_string {}
    }
  }

  dynamic "redacted_fields" {
    for_each = var.logs.hide_path ? [true] : []

    content {
      uri_path {}
    }
  }

  dynamic "logging_filter" {
    for_each = length(var.logs.actions) + length(var.logs.labels) == 0 ? [] : [var.logs]

    content {
      default_behavior = "DROP"

      filter {
        behavior    = "KEEP"
        requirement = "MEETS_ANY"

        dynamic "condition" {
          for_each = logging_filter.value.actions

          content {
            action_condition {
              action = condition.value
            }
          }
        }

        dynamic "condition" {
          for_each = logging_filter.value.labels

          content {
            label_name_condition {
              label_name = condition.value
            }
          }
        }
      }
    }
  }
}
