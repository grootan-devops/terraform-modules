resource "aws_cloudfront_key_value_store" "this" {
  for_each = var.key_value_stores

  name    = "${local.rendered_name}-${each.key}"
  comment = each.value.comment
}

resource "aws_cloudfrontkeyvaluestore_keys_exclusive" "this" {
  for_each = { for label, store in var.key_value_stores : label => store.values if store.values != null }

  key_value_store_arn = aws_cloudfront_key_value_store.this[each.key].arn

  dynamic "resource_key_value_pair" {
    for_each = each.value

    content {
      key   = resource_key_value_pair.key
      value = resource_key_value_pair.value
    }
  }
}

resource "aws_cloudfront_function" "this" {
  for_each = var.functions

  name                         = "${local.rendered_name}-${each.key}"
  comment                      = each.value.comment
  runtime                      = "cloudfront-js-2.0"
  publish                      = true
  code                         = each.value.code
  key_value_store_associations = each.value.key_value_store == null ? null : [aws_cloudfront_key_value_store.this[each.value.key_value_store].arn]

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_cloudfront_connection_function" "this" {
  count = var.connection_function == null ? 0 : 1

  name                     = "${local.rendered_name}-connection"
  connection_function_code = var.connection_function.code
  publish                  = true
  tags                     = local.tags

  connection_function_config {
    runtime = "cloudfront-js-2.0"
    comment = var.connection_function.comment == null ? "Checks connections of ${local.rendered_name}" : var.connection_function.comment

    dynamic "key_value_store_association" {
      for_each = var.connection_function.key_value_store[*]

      content {
        key_value_store_arn = aws_cloudfront_key_value_store.this[key_value_store_association.value].arn
      }
    }
  }

  # The site stops using it first. AWS refuses to delete what a site still uses.
  lifecycle {
    create_before_destroy = true
  }
}
