resource "aws_s3vectors_vector_bucket" "this" {
  vector_bucket_name = local.rendered_name
  force_destroy      = var.force_destroy
  tags               = local.tags

  encryption_configuration {
    sse_type    = local.sse_types[var.encryption]
    kms_key_arn = var.kms_key_arn
  }

  depends_on = [data.aws_kms_key.this]
}
