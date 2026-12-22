resource "aws_macie2_account" "this" {
  finding_publishing_frequency = var.finding_publishing_frequency
  status                       = "ENABLED"
}

resource "aws_macie2_classification_export_configuration" "this" {
  s3_destination {
    bucket_name = local.findings_bucket_name
    key_prefix  = var.findings_key_prefix
    kms_key_arn = data.aws_kms_key.this.arn
  }

  depends_on = [aws_macie2_account.this]
}
