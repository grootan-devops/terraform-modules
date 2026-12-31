resource "aws_appsync_function" "this" {
  for_each = var.functions

  api_id         = aws_appsync_graphql_api.this.id
  name           = each.key
  description    = each.value.description
  data_source    = aws_appsync_datasource.this[each.value.data_source].name
  code           = each.value.code
  max_batch_size = each.value.max_batch_size

  dynamic "runtime" {
    for_each = each.value.code == null ? [] : ["1.0.0"]

    content {
      name            = "APPSYNC_JS"
      runtime_version = runtime.value
    }
  }

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_appsync_resolver" "this" {
  for_each = var.resolvers

  api_id         = aws_appsync_graphql_api.this.id
  type           = split(".", each.key)[0]
  field          = split(".", each.key)[1]
  kind           = each.value.data_source == null ? "PIPELINE" : "UNIT"
  data_source    = each.value.data_source == null ? null : aws_appsync_datasource.this[each.value.data_source].name
  code           = local.resolver_code[each.key]
  max_batch_size = each.value.max_batch_size

  dynamic "runtime" {
    for_each = local.resolver_code[each.key] == null ? [] : ["1.0.0"]

    content {
      name            = "APPSYNC_JS"
      runtime_version = runtime.value
    }
  }

  dynamic "pipeline_config" {
    for_each = each.value.data_source == null ? [each.value.functions] : []

    content {
      functions = [for name in pipeline_config.value : aws_appsync_function.this[name].function_id]
    }
  }

  dynamic "caching_config" {
    for_each = each.value.cache == null ? [] : [each.value.cache]

    content {
      ttl          = caching_config.value.ttl_seconds
      caching_keys = caching_config.value.keys
    }
  }

  depends_on = [aws_appsync_api_cache.this]
}

resource "aws_appsync_api_cache" "this" {
  count = var.cache == null ? 0 : 1

  api_id                     = aws_appsync_graphql_api.this.id
  type                       = var.cache.type
  api_caching_behavior       = var.cache.behavior
  ttl                        = var.cache.ttl_seconds
  at_rest_encryption_enabled = true
  transit_encryption_enabled = true

  lifecycle {
    replace_triggered_by = [aws_appsync_graphql_api.this.id]
  }
}
