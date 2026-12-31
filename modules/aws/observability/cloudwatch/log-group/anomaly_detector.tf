resource "terraform_data" "detector_name" {
  count = var.anomaly_detector.create ? 1 : 0

  input = local.detector_name
}

resource "aws_cloudwatch_log_anomaly_detector" "this" {
  count = var.anomaly_detector.create ? 1 : 0

  detector_name           = local.detector_name
  log_group_arn_list      = [aws_cloudwatch_log_group.this.arn]
  enabled                 = var.anomaly_detector.enabled
  anomaly_visibility_time = var.anomaly_detector.visibility_days
  evaluation_frequency    = var.anomaly_detector.evaluation_frequency
  filter_pattern          = var.anomaly_detector.filter_pattern
  kms_key_id              = one(data.aws_kms_key.this[*].arn)
  tags                    = merge(local.tags, { Name = local.detector_name })

  lifecycle {
    replace_triggered_by = [terraform_data.detector_name[0]]
  }
}
