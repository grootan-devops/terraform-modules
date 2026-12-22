resource "aws_guardduty_publishing_destination" "this" {
  detector_id      = aws_guardduty_detector.this.id
  destination_arn  = var.findings_bucket_arn
  destination_type = "S3"
  kms_key_arn      = data.aws_kms_key.this.arn
}
