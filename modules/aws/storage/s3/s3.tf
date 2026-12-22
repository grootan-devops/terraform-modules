resource "aws_s3_bucket" "this" {
  bucket           = local.bucket_name
  bucket_namespace = "global"
  force_destroy    = var.bucket.force_destroy
  tags             = local.tags
}
