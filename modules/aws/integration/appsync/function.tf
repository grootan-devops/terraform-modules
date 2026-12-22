resource "aws_appsync_function" "this" {
  for_each = var.functions

  api_id                    = aws_appsync_graphql_api.this.id
  name                      = each.key
  description               = each.value.description
  data_source               = aws_appsync_datasource.this[each.value.data_source].name
  code                      = each.value.code
  request_mapping_template  = each.value.request_template
  response_mapping_template = each.value.response_template
  function_version          = each.value.code == null ? "2018-05-29" : null
  max_batch_size            = each.value.max_batch_size

  dynamic "runtime" {
    for_each = each.value.code == null ? [] : ["APPSYNC_JS"]

    content {
      name            = runtime.value
      runtime_version = "1.0.0"
    }
  }
}
