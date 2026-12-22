resource "aws_config_configuration_recorder" "this" {
  name     = local.rendered_name
  role_arn = aws_iam_role.recorder.arn

  recording_group {
    all_supported                 = var.recording.all_supported
    include_global_resource_types = var.recording.include_global_resource_types
    resource_types                = var.recording.all_supported ? null : var.recording.resource_types
  }

  depends_on = [aws_iam_role_policy_attachment.recorder, aws_iam_role_policy.recorder]
}

resource "aws_config_delivery_channel" "this" {
  name           = local.rendered_name
  s3_bucket_name = var.delivery_bucket_name
  s3_key_prefix  = var.delivery_key_prefix
  s3_kms_key_arn = data.aws_kms_key.this.arn
  sns_topic_arn  = var.sns_topic_arn

  snapshot_delivery_properties {
    delivery_frequency = var.delivery_frequency
  }

  depends_on = [aws_config_configuration_recorder.this]
}

resource "aws_config_configuration_recorder_status" "this" {
  name       = aws_config_configuration_recorder.this.name
  is_enabled = true

  depends_on = [aws_config_delivery_channel.this]
}
