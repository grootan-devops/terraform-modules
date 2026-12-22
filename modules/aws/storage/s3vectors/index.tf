resource "aws_s3vectors_index" "this" {
  for_each = var.indexes

  index_name         = each.key
  vector_bucket_name = aws_s3vectors_vector_bucket.this.vector_bucket_name
  data_type          = each.value.data_type
  dimension          = each.value.dimension
  distance_metric    = each.value.distance_metric
  tags               = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })

  # Set on every index, not inherited: the provider defaults an unset index sse_type to AES256.
  encryption_configuration = [
    {
      sse_type    = "aws:kms"
      kms_key_arn = data.aws_kms_key.this.arn
    },
  ]

  # The block needs at least one key, so an empty set omits it.
  dynamic "metadata_configuration" {
    for_each = length(each.value.non_filterable_metadata_keys) > 0 ? [each.value.non_filterable_metadata_keys] : []

    content {
      non_filterable_metadata_keys = metadata_configuration.value
    }
  }
}
