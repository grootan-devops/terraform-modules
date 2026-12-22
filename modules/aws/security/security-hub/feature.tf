resource "aws_securityhub_feature_v2" "this" {
  for_each = var.features

  feature_name   = each.key
  feature_status = each.value.feature_status

  depends_on = [aws_securityhub_account_v2.this]
}
