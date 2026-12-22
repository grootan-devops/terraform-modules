resource "aws_securitylake_subscriber" "this" {
  for_each = var.subscribers

  subscriber_name        = each.key
  subscriber_description = each.value.description
  access_type            = each.value.access_type
  tags                   = local.tags

  lifecycle {
    precondition {
      condition     = alltrue([for source in each.value.sources : contains(keys(var.log_sources), source)])
      error_message = "Subscriber ${each.key} lists sources ${jsonencode(tolist(each.value.sources))}, but log_sources has ${jsonencode(keys(var.log_sources))}. Every subscriber source must be a key of log_sources."
    }
  }

  dynamic "source" {
    for_each = each.value.sources

    content {
      aws_log_source_resource {
        source_name    = source.value
        source_version = var.log_sources[source.value].source_version
      }
    }
  }

  subscriber_identity {
    principal   = each.value.account_id
    external_id = each.value.external_id
  }

  depends_on = [aws_securitylake_data_lake.this]
}
