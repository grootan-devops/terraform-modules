resource "aws_s3vectors_vector_bucket" "this" {
  vector_bucket_name = local.rendered_name
  force_destroy      = var.vector_bucket.force_destroy
  tags               = local.tags

  encryption_configuration = [
    {
      sse_type    = "aws:kms"
      kms_key_arn = data.aws_kms_key.this.arn
    },
  ]
}
