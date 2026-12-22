resource "aws_appsync_resolver" "this" {
  for_each = var.resolvers

  api_id            = aws_appsync_graphql_api.this.id
  type              = split(".", each.key)[0]
  field             = split(".", each.key)[1]
  kind              = each.value.kind
  data_source       = each.value.kind == "UNIT" ? aws_appsync_datasource.this[each.value.data_source].name : null
  code              = each.value.code
  request_template  = each.value.request_template
  response_template = each.value.response_template
  max_batch_size    = each.value.max_batch_size

  dynamic "runtime" {
    for_each = each.value.code == null ? [] : ["APPSYNC_JS"]

    content {
      name            = runtime.value
      runtime_version = "1.0.0"
    }
  }

  dynamic "pipeline_config" {
    for_each = each.value.kind == "PIPELINE" ? [each.value.functions] : []

    content {
      functions = [for function in pipeline_config.value : aws_appsync_function.this[function].function_id]
    }
  }

  dynamic "caching_config" {
    for_each = each.value.caching == null ? [] : [each.value.caching]

    content {
      ttl          = caching_config.value.ttl
      caching_keys = caching_config.value.keys
    }
  }

  depends_on = [aws_appsync_api_cache.this]
}
