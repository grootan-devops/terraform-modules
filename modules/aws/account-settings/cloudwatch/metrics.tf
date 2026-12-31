resource "aws_observabilityadmin_telemetry_enrichment" "this" {
  count = var.telemetry_enrichment ? 1 : 0
}

resource "aws_cloudwatch_otel_enrichment" "this" {
  count = var.otel_enrichment.create ? 1 : 0

  dynamic "include_filter" {
    for_each = var.otel_enrichment.include

    content {
      namespace    = include_filter.key
      metric_names = length(include_filter.value) > 0 ? include_filter.value : null
    }
  }

  dynamic "exclude_filter" {
    for_each = var.otel_enrichment.exclude

    content {
      namespace    = exclude_filter.key
      metric_names = length(exclude_filter.value) > 0 ? exclude_filter.value : null
    }
  }

  depends_on = [aws_observabilityadmin_telemetry_enrichment.this]
}

resource "aws_cloudwatch_resource_metrics_configuration" "this" {
  for_each = var.resource_metrics

  resource_arn = each.value.resource_arn

  dynamic "metric_selection" {
    for_each = length(each.value.metrics) > 0 ? [each.value.metrics] : []

    content {
      include_metrics = metric_selection.value
    }
  }
}
