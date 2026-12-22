# The 4xx and 5xx request metrics exist only for a bucket with a metrics configuration. It is
# created while either request alarm is active and is billed as CloudWatch custom metrics.
resource "aws_s3_bucket_metric" "this" {
  for_each = local.request_metrics_enabled ? toset(["this"]) : toset([])

  bucket = aws_s3_bucket.this.id
  name   = local.request_metrics_filter_id

  depends_on = [aws_s3_bucket_notification.this]
}
