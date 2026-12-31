resource "terraform_data" "activity_encryption" {
  count = length(var.activities) > 0 ? 1 : 0

  input = {
    type                              = local.encryption_type
    kms_key_arn                       = var.kms_key_arn
    kms_data_key_reuse_period_seconds = local.kms_data_key_reuse_period_seconds
  }
}

resource "aws_sfn_activity" "this" {
  for_each = var.activities

  name = "${local.rendered_name}-${each.key}"
  tags = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })

  encryption_configuration {
    type                              = local.encryption_type
    kms_key_id                        = var.kms_key_arn
    kms_data_key_reuse_period_seconds = local.kms_data_key_reuse_period_seconds
  }

  lifecycle {
    replace_triggered_by = [terraform_data.activity_encryption]
  }

  depends_on = [data.aws_kms_key.this]
}
