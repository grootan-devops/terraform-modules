resource "aws_s3_object" "this" {
  for_each = var.files

  bucket              = aws_s3_bucket.this.id
  key                 = each.key
  source              = each.value.source
  source_hash         = each.value.source == null || each.value.source_hash != null ? each.value.source_hash : filemd5(each.value.source)
  content             = each.value.content
  content_type        = each.value.content_type != null ? each.value.content_type : lookup(local.content_types, lower(reverse(split(".", each.key))[0]), "application/octet-stream")
  cache_control       = each.value.cache_control
  content_base64      = each.value.content_base64
  content_encoding    = each.value.content_encoding
  content_disposition = each.value.content_disposition
  content_language    = each.value.content_language
  metadata            = each.value.metadata

  override_provider {
    default_tags {
      tags = {}
    }
  }

  depends_on = [
    aws_s3_bucket_policy.this, aws_s3_bucket_versioning.this, aws_s3_bucket_server_side_encryption_configuration.this,
    aws_s3_bucket_ownership_controls.this,
  ]
}
