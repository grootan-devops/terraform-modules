resource "aws_appsync_api_cache" "this" {
  for_each = local.cache

  api_id               = aws_appsync_graphql_api.this.id
  type                 = each.value.type
  api_caching_behavior = each.value.caching_behavior
  ttl                  = each.value.ttl

  # AWS always encrypts new caches with an AWS owned key; a customer managed key is not supported.
  at_rest_encryption_enabled = true
  transit_encryption_enabled = true
}
