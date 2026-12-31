resource "aws_s3vectors_index" "this" {
  for_each = local.indexes

  vector_bucket_name = aws_s3vectors_vector_bucket.this.vector_bucket_name
  index_name         = each.key
  dimension          = each.value.dimension
  distance_metric    = each.value.distance_metric
  data_type          = each.value.data_type
  tags               = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })

  encryption_configuration {
    sse_type    = local.sse_types[each.value.encryption]
    kms_key_arn = each.value.kms_key_arn
  }

  dynamic "metadata_configuration" {
    for_each = length(each.value.non_filterable_keys) > 0 ? [each.value.non_filterable_keys] : []

    content {
      non_filterable_metadata_keys = metadata_configuration.value
    }
  }

  depends_on = [data.aws_kms_key.this]
}
