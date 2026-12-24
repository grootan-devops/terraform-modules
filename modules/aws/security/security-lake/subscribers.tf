resource "aws_securitylake_subscriber" "this" {
  for_each = var.subscribers

  region                 = local.subscriber_regions[each.key]
  subscriber_name        = "${local.rendered_name}-${each.key}"
  subscriber_description = each.value.description
  access_type            = each.value.access == "query" ? "LAKEFORMATION" : "S3"
  tags                   = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })

  dynamic "source" {
    for_each = each.value.sources

    content {
      aws_log_source_resource {
        source_name    = source.value
        source_version = var.sources[source.value].version
      }
    }
  }

  dynamic "source" {
    for_each = each.value.custom_sources

    content {
      custom_log_source_resource {
        source_name    = source.value
        source_version = var.custom_sources[source.value].version
      }
    }
  }

  subscriber_identity {
    principal   = each.value.principal
    external_id = each.value.external_id
  }

  lifecycle {
    precondition {
      condition = alltrue(concat(
        [for name in each.value.sources : contains(local.source_regions[name], local.subscriber_regions[each.key])],
        [for name in each.value.custom_sources : contains(keys(local.custom_sources), "${name}-${local.subscriber_regions[each.key]}")],
      ))
      error_message = "subscribers[\"${each.key}\"] reads in ${local.subscriber_regions[each.key]}, but not every one of its sources is collected there. Add the Region to the source, or change region of the subscriber."
    }
  }

  depends_on = [aws_securitylake_aws_log_source.this, aws_securitylake_custom_log_source.this]
}

resource "aws_securitylake_subscriber_notification" "this" {
  for_each = local.notifications

  region        = local.subscriber_regions[each.key]
  subscriber_id = aws_securitylake_subscriber.this[each.key].id

  configuration {
    dynamic "sqs_notification_configuration" {
      for_each = each.value.endpoint == null ? [each.key] : []

      content {}
    }

    dynamic "https_notification_configuration" {
      for_each = each.value.endpoint == null ? [] : [each.value]

      content {
        endpoint        = https_notification_configuration.value.endpoint
        http_method     = https_notification_configuration.value.method
        target_role_arn = local.role_arns.notification
      }
    }
  }

  depends_on = [module.notification_role]
}
