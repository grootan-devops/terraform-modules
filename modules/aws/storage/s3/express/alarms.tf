resource "aws_s3_bucket_metric" "this" {
  count = local.request_metrics ? 1 : 0

  bucket = aws_s3_directory_bucket.this.bucket
  name   = "EntireBucket"
}

module "alarms" {
  source = "../../../observability/cloudwatch/alarm"

  application   = var.application
  environment   = var.environment
  name          = "${var.name}-s3-express"
  tags          = var.tags
  sns_topic_arn = var.alarms.sns_topic_arn
  alarms        = local.alarms
}
